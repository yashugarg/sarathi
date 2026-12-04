"""Tool host seam. Ticket 10's coordinator replaces `DummyTools` with the real registry."""

from collections.abc import Callable
from datetime import datetime, timedelta, timezone
from typing import Any, Protocol

from sarathi.gateway.strings import text
from sarathi.voice import ToolSpec

IST = timezone(timedelta(hours=5, minutes=30))


class ToolHost(Protocol):
    specs: tuple[ToolSpec, ...]

    async def run(self, name: str, args: dict[str, Any], locale: str) -> dict[str, Any]:
        """Run a Tool and return its `for_model` dict (always with `speak`)."""
        ...


class DummyTools:
    """Only `get_time`, so the voice path is testable end to end before real Agents land."""

    specs = (ToolSpec(name="get_time", description="Current time in India (IST)."),)

    def __init__(self, now: Callable[[], datetime] = lambda: datetime.now(IST)):
        self._now = now

    async def run(self, name: str, args: dict[str, Any], locale: str) -> dict[str, Any]:
        if name != "get_time":
            raise KeyError(f"unknown tool {name}")
        hhmm = self._now().strftime("%H:%M")
        return {"time": hhmm, "speak": text("get_time_speak", locale, time=hhmm)}
