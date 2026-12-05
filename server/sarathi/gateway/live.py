"""WebSocket /v1/live: relays app audio and JSON events to a VoiceProvider (HLD §7.2, §8)."""

import asyncio
import itertools
import json
import logging
import time
import uuid
from collections.abc import Callable
from dataclasses import dataclass
from datetime import datetime
from typing import Any, Literal

from fastapi import APIRouter, WebSocket, WebSocketDisconnect
from pydantic import BaseModel, ValidationError

from sarathi.gateway import protocol
from sarathi.gateway.auth import AuthError, TokenVerifier
from sarathi.gateway.strings import text
from sarathi.gateway.tools import IST, AgentName, Card, ToolHost, ToolSession
from sarathi.voice import (
    AudioOut,
    Caption,
    Interrupted,
    ToolCall,
    TurnComplete,
    VoiceConfig,
    VoiceProvider,
    VoiceSession,
)

log = logging.getLogger(__name__)

WS_AUTH_FAILED = 4401  # app-level close code next to the `unauthenticated` error frame
IDLE_SECONDS = 60.0  # HLD §7.2 step 6


@dataclass
class LiveDeps:
    verifier: TokenVerifier
    provider: VoiceProvider | None  # None until a real provider is wired (09b)
    tools: ToolHost | None = None  # the coordinator (ticket 10); None until main wires one
    idle_seconds: float = IDLE_SECONDS
    now: Callable[[], datetime] = lambda: datetime.now(IST)


class _Conn:
    """One socket: stamps server messages with ids and IST timestamps."""

    def __init__(self, ws: WebSocket, deps: LiveDeps):
        self.ws = ws
        self.deps = deps
        self.locale = "hi"
        self._ids = itertools.count(1)

    async def send(self, model: type[BaseModel], **fields: Any) -> None:
        msg = model(
            id=f"s-{next(self._ids):03d}",
            ts=self.deps.now().isoformat(timespec="seconds"),
            **fields,
        )
        await self.ws.send_json(msg.model_dump(mode="json", exclude_none=True))

    async def error(self, code: str, recoverable: bool) -> None:
        await self.send(
            protocol.Error, code=code, message=text(code, self.locale), recoverable=recoverable
        )

    async def close(self, reason: str, code: int = 1000) -> None:
        # The socket may already be gone; closing must never raise.
        try:
            await self.send(protocol.SessionClosed, reason=reason)
            await self.ws.close(code)
        except (WebSocketDisconnect, RuntimeError):
            pass


def _bearer(ws: WebSocket) -> str | None:
    header = ws.headers.get("authorization", "")
    if header.lower().startswith("bearer "):
        return header[7:].strip()
    return None  # never accept ?token=: Cloud Run logs full request URLs


async def _authenticate(conn: _Conn) -> str | None:
    token = _bearer(conn.ws)
    try:
        if not token:
            raise AuthError("missing token")
        return await conn.deps.verifier.verify(token)
    except AuthError:
        await conn.error("unauthenticated", recoverable=False)
        await conn.ws.close(WS_AUTH_FAILED)
        return None


async def _read_start(conn: _Conn) -> protocol.SessionStart | None:
    try:
        frame = await conn.ws.receive()
        if frame["type"] == "websocket.disconnect":
            return None
        if frame.get("text") is not None:
            msg = protocol.parse_client_message(json.loads(frame["text"]))
            if isinstance(msg, protocol.SessionStart):
                return msg
    except (ValidationError, ValueError):
        pass
    await conn.error("bad_message", recoverable=False)
    await conn.ws.close(1003)
    return None


class _Sink:
    """The coordinator's way to the app and the model. A gone socket must not fail a Tool."""

    def __init__(self, conn: _Conn, session: VoiceSession):
        self._conn = conn
        self._session = session

    async def card(self, card: Card) -> None:
        try:
            await self._conn.send(
                protocol.CardMessage,
                card_id=card.card_id or uuid.uuid4().hex,
                card_type=card.card_type,
                payload=card.payload,
                replaces=card.replaces,
            )
        except Exception:
            # The Tool succeeded; a card the app never got is not a Tool failure.
            log.exception("card send failed", extra={"card_type": card.card_type})

    async def navigate(self, screen: str, params: dict[str, Any]) -> None:
        await self._safe(self._conn.send(protocol.Navigate, screen=screen, params=params))

    async def agent_status(self, agent: AgentName, state: Literal["working", "done"]) -> None:
        await self._safe(self._conn.send(protocol.AgentStatus, agent=agent, state=state))

    async def model_text(self, text: str) -> None:
        await self._safe(self._session.send_text(text))

    @staticmethod
    async def _safe(coro: Any) -> None:
        try:
            await coro
        except Exception:
            log.exception("send failed")


async def _pump_events(
    conn: _Conn, session: VoiceSession, host: ToolSession, jobs: set[asyncio.Task]
) -> None:
    """Provider -> app, in the order the provider produced events."""
    async for event in session.events():
        match event:
            case AudioOut(pcm=pcm):
                await conn.ws.send_bytes(pcm)
            case Caption(role=role, text=body, final=final):
                await conn.send(protocol.Caption, role=role, text=body, final=final)
                await host.on_caption(role, body, final)
            case Interrupted():
                await conn.send(protocol.Interrupted)
            case TurnComplete():
                await conn.send(protocol.TurnComplete)
                await host.on_turn_complete()
            case ToolCall(call_id=call_id, name=name, args=args):
                # Concurrent: captions must keep flowing while a Tool waits (confirm race, §9.2).
                _spawn(jobs, _run_tool(conn, session, host, call_id, name, args))


def _spawn(jobs: set[asyncio.Task], coro: Any) -> None:
    task = asyncio.create_task(coro)
    jobs.add(task)
    task.add_done_callback(jobs.discard)


async def _run_tool(
    conn: _Conn,
    session: VoiceSession,
    host: ToolSession,
    call_id: str,
    name: str,
    args: dict[str, Any],
) -> None:
    try:
        for_model = await host.run(name, args)
    except Exception:
        # The host never raises by contract; if it does, the Session still must not end.
        log.exception("tool host failed", extra={"tool": name})
        for_model = {"error": "tool_failed", "speak": text("tool_error", conn.locale)}
    await session.send_tool_result(call_id, name, for_model)


async def _run_ui(conn: _Conn, work: Any) -> None:
    try:
        await work
    except Exception:
        log.exception("ui action failed")
        await conn.error("action_failed", recoverable=True)


async def _pump_client(
    conn: _Conn, session: VoiceSession, host: ToolSession, jobs: set[asyncio.Task]
) -> str:
    """App -> provider. Returns the close reason."""
    deadline = time.monotonic() + conn.deps.idle_seconds
    while True:
        remaining = deadline - time.monotonic()
        try:
            frame = await asyncio.wait_for(conn.ws.receive(), timeout=max(remaining, 0))
        except TimeoutError:
            return "idle_timeout"
        if frame["type"] == "websocket.disconnect":
            return "client_gone"
        if frame.get("bytes") is not None:
            deadline = time.monotonic() + conn.deps.idle_seconds  # idle = no audio, not no frames
            await session.send_audio(frame["bytes"])
            continue
        try:
            msg = protocol.parse_client_message(json.loads(frame["text"]))
        except (ValidationError, ValueError):
            await conn.error("bad_message", recoverable=True)
            continue
        match msg:
            case protocol.SessionEnd():
                return "client_end"
            case protocol.ActivityStart():
                await session.send_activity(True)
            case protocol.ActivityEnd():
                await session.send_activity(False)
            case protocol.UiAction():
                _spawn(jobs, _run_ui(conn, host.on_ui_action(msg)))
            case protocol.UiSpeak():
                _spawn(jobs, _run_ui(conn, host.on_ui_speak(msg.card_id)))
            case protocol.ImageAttached():
                _spawn(jobs, _run_ui(conn, host.on_image_attached(msg)))
            case _:
                # ping is a keepalive
                log.debug("client message ignored", extra={"type": msg.type})


async def _run(ws: WebSocket, deps: LiveDeps) -> None:
    await ws.accept()
    conn = _Conn(ws, deps)
    farmer_id = await _authenticate(conn)
    if farmer_id is None:
        return
    start = await _read_start(conn)
    if start is None:
        return
    conn.locale = start.locale

    try:
        if deps.provider is None or deps.tools is None:
            raise ConnectionError("no voice provider configured")
        session_id = uuid.uuid4().hex
        host = await deps.tools.open_session(
            farmer_id=farmer_id, session_id=session_id, locale=start.locale, mode=start.mode
        )
        config = VoiceConfig(
            session_id=session_id,
            farmer_id=farmer_id,
            mode=start.mode,
            locale=start.locale,
            system_instruction=host.system_instruction,
            tools=host.specs,
        )
        session = await deps.provider.open(config)
    except Exception:
        log.exception("voice provider open failed")
        await conn.error("upstream_unavailable", recoverable=True)
        await ws.close(1011)
        return

    reason = "provider_ended"
    jobs: set[asyncio.Task] = set()
    pump = reader = None
    try:
        await conn.send(protocol.SessionReady, session_id=config.session_id)
        await host.start(_Sink(conn, session))
        pump = asyncio.create_task(_pump_events(conn, session, host, jobs))
        reader = asyncio.create_task(_pump_client(conn, session, host, jobs))
        done, _ = await asyncio.wait({pump, reader}, return_when=asyncio.FIRST_COMPLETED)
        if reader in done:
            reason = reader.result()
        elif pump.exception() is not None:
            log.error("voice pump failed", exc_info=pump.exception())
            await conn.error("upstream_unavailable", recoverable=True)
            reason = "error"
    finally:
        tasks = [t for t in (pump, reader, *jobs) if t is not None]
        for task in tasks:
            task.cancel()
        await asyncio.gather(*tasks, return_exceptions=True)
        await session.close()
    if reason != "client_gone":
        await conn.close(reason)


def build_live_router(deps: LiveDeps) -> APIRouter:
    router = APIRouter()

    @router.websocket("/v1/live")
    async def live(ws: WebSocket) -> None:
        await _run(ws, deps)

    return router
