"""Scripted VoiceProvider for tests (server/CLAUDE.md: fakes live next to their interface)."""

import asyncio
from collections.abc import AsyncIterator
from dataclasses import dataclass
from typing import Any

from sarathi.voice.provider import ToolCall, VoiceConfig, VoiceEvent


@dataclass(frozen=True)
class Sleep:
    """Script step: wait `seconds` before the next event (e.g. transcription lag)."""

    seconds: float


@dataclass(frozen=True)
class Unawaited:
    """Script step: emit `call` but keep going without waiting for its result.

    Lets a test put a Caption after a ToolCall, as the real model does when
    transcription trails the function call (HLD §9.2).
    """

    call: ToolCall


class FakeVoiceSession:
    """Plays `script` after the first audio frame (or text turn) arrives.

    A `ToolCall` pauses the script until `send_tool_result` answers it, like the real model.
    Once the script ends the stream stays open until `close()`, like a live connection.
    Everything the driver sent is recorded for assertions.
    """

    def __init__(self, config: VoiceConfig, script: list[Any]):
        self.config = config
        self.audio: list[bytes] = []
        self.activity: list[bool] = []
        self.texts: list[str] = []
        self.tool_results: list[tuple[str, str, dict[str, Any]]] = []
        self.closed = False
        self._script = list(script)
        self._triggered = asyncio.Event()
        self._closed = asyncio.Event()
        self._results: dict[str, asyncio.Event] = {}

    async def send_audio(self, pcm: bytes) -> None:
        self.audio.append(pcm)
        self._triggered.set()

    async def send_activity(self, start: bool) -> None:
        self.activity.append(start)

    async def send_text(self, text: str) -> None:
        self.texts.append(text)
        self._triggered.set()

    async def send_tool_result(self, call_id: str, name: str, result: dict[str, Any]) -> None:
        self.tool_results.append((call_id, name, result))
        self._results.setdefault(call_id, asyncio.Event()).set()

    async def close(self) -> None:
        self.closed = True
        self._closed.set()

    async def events(self) -> AsyncIterator[VoiceEvent]:
        if await self._closed_before(self._triggered):
            return
        for event in self._script:
            if isinstance(event, Sleep):
                await asyncio.sleep(event.seconds)
                continue
            if isinstance(event, Unawaited):
                yield event.call
                continue
            yield event
            if isinstance(event, ToolCall) and await self._closed_before(
                self._results.setdefault(event.call_id, asyncio.Event())
            ):
                return
        await self._closed.wait()

    async def _closed_before(self, event: asyncio.Event) -> bool:
        """Wait for `event`; True if the session closed first."""
        waiter = asyncio.ensure_future(event.wait())
        closer = asyncio.ensure_future(self._closed.wait())
        done, pending = await asyncio.wait({waiter, closer}, return_when=asyncio.FIRST_COMPLETED)
        for task in pending:
            task.cancel()
        return waiter not in done


class FakeVoiceProvider:
    def __init__(self, script: list[Any] | None = None, *, fail_open: bool = False):
        self.script = script or []
        self.fail_open = fail_open
        self.sessions: list[FakeVoiceSession] = []

    async def open(self, config: VoiceConfig) -> FakeVoiceSession:
        if self.fail_open:
            raise ConnectionError("fake provider unavailable")
        session = FakeVoiceSession(config, self.script)
        self.sessions.append(session)
        return session
