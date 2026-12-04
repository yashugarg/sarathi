"""The seam between the gateway/coordinator and a realtime voice model (NF-15).

Implemented by the ADK adapter (ticket 09b) and by `FakeVoiceProvider` (voice/fake.py).
Drivers (the gateway, ticket 10's coordinator) use only these types, never a model SDK.

What an adapter must implement
------------------------------
`VoiceProvider.open(config)` starts one live conversation and returns a `VoiceSession`:

- `send_audio(pcm)`: app audio, PCM16 LE 16 kHz mono (~1,280 bytes). Forward it to the model.
- `send_activity(start)`: hold-to-talk markers (`activity.start` / `activity.end`).
- `send_text(text)`: a text turn for the model ("[context update] ...", "farmer tapped confirm").
- `send_tool_result(call_id, name, result)`: the answer to a `ToolCall` event. Exactly one per
  call; `result` is the Tool's `for_model` dict.
- `events()`: ONE async iterator of `VoiceEvent`s in the order the model produced them. It ends
  when the session closes (by `close()` or because the model connection is gone for good).
  Model speech arrives as `AudioOut` (PCM16 LE 24 kHz mono); transcription as `Caption`;
  barge-in as `Interrupted` (the consumer flushes playback); end of a reply as `TurnComplete`;
  a function call as `ToolCall`, after which the model waits for `send_tool_result`.
- `close()`: idempotent; releases the model connection.

Adapters keep reconnects and resumption (HLD §7.2 step 5) inside the session: the consumer
sees one continuous `events()` stream. A failure that cannot be hidden raises from `open()`,
`send_*` or `events()`; the consumer turns it into a protocol `error`.
Audio bytes are never logged or stored (NF-9).
"""

from collections.abc import AsyncIterator
from dataclasses import dataclass, field
from typing import Any, Literal, Protocol


@dataclass(frozen=True)
class ToolSpec:
    """A Tool the model may call. `parameters` is a JSON Schema object."""

    name: str
    description: str
    parameters: dict[str, Any] = field(default_factory=lambda: {"type": "object", "properties": {}})


@dataclass(frozen=True)
class VoiceConfig:
    session_id: str
    farmer_id: str
    mode: Literal["talk", "onboarding"]
    locale: Literal["hi", "en"]
    system_instruction: str = ""  # built by the coordinator (HLD §7.3)
    tools: tuple[ToolSpec, ...] = ()


@dataclass(frozen=True)
class AudioOut:
    pcm: bytes


@dataclass(frozen=True)
class Caption:
    role: Literal["farmer", "sarathi"]
    text: str
    final: bool


@dataclass(frozen=True)
class Interrupted:
    pass


@dataclass(frozen=True)
class TurnComplete:
    pass


@dataclass(frozen=True)
class ToolCall:
    call_id: str
    name: str
    args: dict[str, Any]


VoiceEvent = AudioOut | Caption | Interrupted | TurnComplete | ToolCall


class VoiceSession(Protocol):
    async def send_audio(self, pcm: bytes) -> None: ...
    async def send_activity(self, start: bool) -> None: ...
    async def send_text(self, text: str) -> None: ...
    async def send_tool_result(self, call_id: str, name: str, result: dict[str, Any]) -> None: ...
    def events(self) -> AsyncIterator[VoiceEvent]: ...
    async def close(self) -> None: ...


class VoiceProvider(Protocol):
    async def open(self, config: VoiceConfig) -> VoiceSession: ...
