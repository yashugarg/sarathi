"""Tool host seam. Ticket 10's coordinator replaces `DummyTools` with the real registry."""

from collections.abc import Callable
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from typing import Any, Literal, Protocol

from sarathi.gateway.strings import text
from sarathi.voice import ToolSpec

IST = timezone(timedelta(hours=5, minutes=30))
AgentName = Literal["mandi", "hisaab", "crop", "sarathi"]


@dataclass(frozen=True)
class Card:
    """A protocol `card` message body; `payload` must match cards.schema.json for `card_type`."""

    card_type: str
    payload: dict[str, Any]
    card_id: str | None = None  # generated when omitted
    replaces: str | None = None


@dataclass(frozen=True)
class ToolResult:
    for_model: dict[str, Any]  # always carries `speak`
    card: Card | None = None


class ToolHost(Protocol):
    specs: tuple[ToolSpec, ...]

    def agent_of(self, name: str) -> AgentName:
        """Owning Agent, shown in `agent.status`. Needed before the Tool runs."""
        ...

    async def run(self, name: str, args: dict[str, Any], locale: str) -> ToolResult: ...


class DummyTools:
    """Only `get_time`, so the voice path is testable end to end before real Agents land."""

    specs = (ToolSpec(name="get_time", description="Current time in India (IST)."),)

    def __init__(self, now: Callable[[], datetime] = lambda: datetime.now(IST)):
        self._now = now

    def agent_of(self, name: str) -> AgentName:
        return "sarathi"

    async def run(self, name: str, args: dict[str, Any], locale: str) -> ToolResult:
        if name != "get_time":
            raise KeyError(f"unknown tool {name}")
        hhmm = self._now().strftime("%H:%M")
        return ToolResult({"time": hhmm, "speak": text("get_time_speak", locale, time=hhmm)})
