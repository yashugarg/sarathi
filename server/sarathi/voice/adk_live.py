"""Gemini Live adapter behind the `VoiceProvider` seam (ticket 09b, ADR-0002, NF-15).

Uses the google-genai Live API directly (the layer ADK's `run_live` wraps): our coordinator
runs Tools itself and answers via `send_tool_result`, so ADK's own tool loop would add nothing.
Backend is chosen by settings: Vertex AI (`GOOGLE_GENAI_USE_VERTEXAI=TRUE`) or the Gemini
Developer API (`FALSE` + `GOOGLE_API_KEY`; synthetic data only). Reconnects use the stored
session-resumption handle and stay inside `events()` (HLD §7.2 step 5).
"""

import asyncio
import json
import logging
import uuid
from collections.abc import AsyncIterator, Callable
from contextlib import AsyncExitStack
from typing import Any

from google import genai
from google.genai import types

from sarathi.settings import Settings
from sarathi.voice.provider import (
    AudioOut,
    Caption,
    Interrupted,
    ToolCall,
    TurnComplete,
    VoiceConfig,
    VoiceEvent,
)

log = logging.getLogger(__name__)

INPUT_MIME = "audio/pcm;rate=16000"
MAX_RECONNECTS = 3  # consecutive failures before the session raises
_END = object()


def client_from_settings(settings: Settings) -> genai.Client:
    if settings.google_genai_use_vertexai:
        return genai.Client(
            vertexai=True, project=settings.gcp_project, location=settings.gcp_location
        )
    if settings.google_api_key is None:
        raise RuntimeError("GOOGLE_API_KEY is required when GOOGLE_GENAI_USE_VERTEXAI=FALSE")
    return genai.Client(api_key=settings.google_api_key.get_secret_value())


class GeminiLiveProvider:
    def __init__(
        self,
        client_factory: Callable[[], Any],
        *,
        model: str,
        voice: str,
        hold_to_talk: bool = False,
        backoff: tuple[float, ...] = (0.2, 0.5, 1.0),
    ) -> None:
        self._client_factory = client_factory
        self._model = model
        self._voice = voice
        self._hold_to_talk = hold_to_talk
        self._backoff = backoff

    @classmethod
    def from_settings(cls, settings: Settings) -> "GeminiLiveProvider":
        return cls(
            lambda: client_from_settings(settings),
            model=settings.live_model,
            voice=settings.live_voice,
            hold_to_talk=settings.live_hold_to_talk,
        )

    async def open(self, config: VoiceConfig) -> "GeminiLiveSession":
        session = GeminiLiveSession(
            self._client_factory(),
            self._model,
            self._live_config(config),
            self._backoff,
            self._hold_to_talk,
        )
        await session.start()
        return session

    def _live_config(self, config: VoiceConfig) -> types.LiveConnectConfig:
        declarations = [
            types.FunctionDeclaration(
                name=t.name, description=t.description, parameters_json_schema=t.parameters
            )
            for t in config.tools
        ]
        return types.LiveConnectConfig(
            response_modalities=[types.Modality.AUDIO],
            system_instruction=config.system_instruction or None,
            tools=[types.Tool(function_declarations=declarations)] if declarations else None,
            speech_config=types.SpeechConfig(
                voice_config=types.VoiceConfig(
                    prebuilt_voice_config=types.PrebuiltVoiceConfig(voice_name=self._voice)
                )
            ),
            # Both are needed: the confirm gate counts a spoken yes only after the model's
            # read-back caption (HLD §9.2).
            input_audio_transcription=types.AudioTranscriptionConfig(),
            output_audio_transcription=types.AudioTranscriptionConfig(),
            session_resumption=types.SessionResumptionConfig(),
            context_window_compression=types.ContextWindowCompressionConfig(
                sliding_window=types.SlidingWindow()
            ),
            realtime_input_config=(
                types.RealtimeInputConfig(
                    automatic_activity_detection=types.AutomaticActivityDetection(disabled=True)
                )
                if self._hold_to_talk
                else None
            ),
        )


class GeminiLiveSession:
    def __init__(
        self,
        client: Any,
        model: str,
        config: types.LiveConnectConfig,
        backoff: tuple[float, ...],
        hold_to_talk: bool,
    ) -> None:
        self._client = client
        self._model = model
        self._config = config
        self._backoff = backoff
        self._hold_to_talk = hold_to_talk
        self._handle: str | None = None
        self._live: Any = None
        self._stack: AsyncExitStack | None = None
        self._ready = asyncio.Event()
        self._closing = False
        self._queue: asyncio.Queue[Any] = asyncio.Queue()
        self._open_caption = {"farmer": False, "sarathi": False}
        self._task: asyncio.Task | None = None
        self._dropped = asyncio.Event()  # a send hit a dead socket: reconnect now
        self._go_away = False
        self._speaking = False  # model audio since the last turn boundary
        self._epoch = 0  # bumps per connection; tool calls belong to one epoch
        self._pending: dict[str, tuple[int, str]] = {}  # call_id -> (epoch, name)
        self._cancelled: set[str] = set()

    async def start(self) -> None:
        await self._connect()
        self._task = asyncio.create_task(self._run())

    # --- VoiceSession ---

    async def send_audio(self, pcm: bytes) -> None:
        # Frames arrive every 40 ms: during a reconnect they are dropped, not queued.
        if not self._ready.is_set():
            return
        await self._send(
            lambda live: live.send_realtime_input(audio=types.Blob(data=pcm, mime_type=INPUT_MIME)),
            droppable=True,
        )

    async def send_activity(self, start: bool) -> None:
        if not self._hold_to_talk:
            return  # automatic VAD decides turns
        if start:
            await self._send(
                lambda live: live.send_realtime_input(activity_start=types.ActivityStart())
            )
        else:
            await self._send(
                lambda live: live.send_realtime_input(activity_end=types.ActivityEnd())
            )

    async def send_text(self, text: str) -> None:
        await self._send(lambda live: live.send_realtime_input(text=text))

    async def send_tool_result(self, call_id: str, name: str, result: dict[str, Any]) -> None:
        if call_id in self._cancelled:
            self._cancelled.discard(call_id)
            return  # the model withdrew the call (barge-in); nothing is waiting for it
        epoch = self._pending.pop(call_id, (None, name))[0]
        body = json.dumps(result, ensure_ascii=False)

        async def deliver(live: Any) -> None:
            if epoch != self._epoch:
                # The connection was recycled since the call (possibly by this very send): the
                # resumed session does not know this call_id, so tell the model as a text turn.
                await live.send_realtime_input(
                    text=f"[context update] tool {name} finished: {body}"
                )
                return
            await live.send_tool_response(
                function_responses=[types.FunctionResponse(id=call_id, name=name, response=result)]
            )

        await self._send(deliver)

    async def _send(self, fn: Callable[[Any], Any], *, droppable: bool = False) -> None:
        """Run `fn` on the live socket; on a dead socket trigger a reconnect and retry once."""
        for attempt in (1, 2):
            if droppable and not self._ready.is_set():
                return
            live = await self._wait_live()
            try:
                await fn(live)
                return
            except asyncio.CancelledError:
                raise
            except Exception:
                if self._closing:
                    raise
                log.warning("live send failed; reconnecting", exc_info=True)
                self._ready.clear()
                self._dropped.set()
                if droppable or attempt == 2:
                    if droppable:
                        return
                    raise

    async def events(self) -> AsyncIterator[VoiceEvent]:
        while True:
            item = await self._queue.get()
            if item is _END:
                self._queue.put_nowait(_END)  # a second iterator also terminates
                return
            if isinstance(item, Exception):
                raise item
            yield item

    async def close(self) -> None:
        if self._closing:
            return
        self._closing = True
        if self._task is not None:
            self._task.cancel()
            await asyncio.gather(self._task, return_exceptions=True)
        await self._disconnect()
        self._queue.put_nowait(_END)

    # --- connection ---

    async def _wait_live(self) -> Any:
        if self._closing:
            raise ConnectionError("voice session closed")
        await asyncio.wait_for(self._ready.wait(), timeout=10)
        return self._live

    async def _connect(self) -> None:
        config = self._config
        if self._handle is not None:
            config = config.model_copy(
                update={"session_resumption": types.SessionResumptionConfig(handle=self._handle)}
            )
        stack = AsyncExitStack()
        try:
            live = await stack.enter_async_context(
                self._client.aio.live.connect(model=self._model, config=config)
            )
        except BaseException:
            await stack.aclose()
            raise
        self._stack, self._live = stack, live
        self._ready.set()

    async def _disconnect(self) -> None:
        self._ready.clear()
        stack, self._stack, self._live = self._stack, None, None
        if stack is not None:
            try:
                await stack.aclose()
            except Exception:
                log.debug("live connection close failed", exc_info=True)

    async def _reconnect(self) -> None:
        await self._disconnect()
        self._dropped.clear()  # after the disconnect: a send failure during it is the same drop
        self._epoch += 1
        for attempt, delay in enumerate(self._backoff[:MAX_RECONNECTS], start=1):
            await asyncio.sleep(delay)
            try:
                await self._connect()
                log.info("live reconnected", extra={"attempt": attempt})
                return
            except Exception:
                log.warning("live reconnect failed", extra={"attempt": attempt}, exc_info=True)
        raise ConnectionError("live connection lost and could not be resumed")

    # --- receive loop ---

    async def _run(self) -> None:
        try:
            while not self._closing:
                self._go_away = False
                recv = asyncio.create_task(self._receive(self._live))
                kick = asyncio.create_task(self._dropped.wait())
                try:
                    await asyncio.wait({recv, kick}, return_when=asyncio.FIRST_COMPLETED)
                    if recv.done():
                        recv.result()
                except asyncio.CancelledError:
                    raise
                except Exception:
                    if self._closing:
                        break
                    log.warning("live connection dropped", exc_info=True)
                finally:
                    for t in (recv, kick):
                        t.cancel()
                    await asyncio.gather(recv, kick, return_exceptions=True)
                if self._closing:
                    break
                await self._reconnect()  # GoAway or a dropped socket: resume with the handle
        except asyncio.CancelledError:
            raise
        except Exception as exc:
            self._queue.put_nowait(exc)
        finally:
            self._queue.put_nowait(_END)

    async def _receive(self, live: Any) -> None:
        """Returns on GoAway; raises when the socket ends."""
        while True:
            seen = False
            async for msg in live.receive():
                seen = True
                if msg.go_away is not None:
                    self._go_away = True
                    if not self._speaking:
                        return
                self._handle_message(msg)
                if self._go_away and not self._speaking:
                    return  # reply finished: recycle at the turn boundary, speech not cut off
            if not seen:
                raise ConnectionError("live stream ended")

    def _emit(self, event: VoiceEvent) -> None:
        self._queue.put_nowait(event)

    def _caption(self, role: str, text: str | None, final: bool) -> None:
        if text or final:
            self._emit(Caption(role=role, text=text or "", final=final))  # type: ignore[arg-type]
            self._open_caption[role] = not final

    def _close_captions(self, *roles: str) -> None:
        for role in roles:
            if self._open_caption[role]:
                self._caption(role, "", True)

    def _handle_message(self, msg: types.LiveServerMessage) -> None:
        update = msg.session_resumption_update
        if update is not None and update.resumable and update.new_handle:
            self._handle = update.new_handle
        if msg.tool_call is not None:
            for fc in msg.tool_call.function_calls or []:
                call_id = fc.id or uuid.uuid4().hex
                self._pending[call_id] = (self._epoch, fc.name or "")
                self._emit(ToolCall(call_id, fc.name or "", dict(fc.args or {})))
        if msg.tool_call_cancellation is not None:
            for call_id in msg.tool_call_cancellation.ids or []:
                if self._pending.pop(call_id, None) is not None:
                    self._cancelled.add(call_id)
        sc = msg.server_content
        if sc is None:
            return
        if sc.input_transcription is not None:
            t = sc.input_transcription
            self._caption("farmer", t.text, bool(t.finished))
        if sc.model_turn is not None:
            for part in sc.model_turn.parts or []:
                if part.inline_data is not None and part.inline_data.data:
                    self._close_captions("farmer")
                    self._speaking = True
                    self._emit(AudioOut(part.inline_data.data))
        if sc.output_transcription is not None:
            t = sc.output_transcription
            self._close_captions("farmer")
            self._caption("sarathi", t.text, bool(t.finished))
        if sc.interrupted or sc.turn_complete:
            self._speaking = False
        if sc.interrupted:
            self._close_captions("farmer", "sarathi")
            self._emit(Interrupted())
        if sc.turn_complete:
            self._close_captions("farmer", "sarathi")
            self._emit(TurnComplete())
