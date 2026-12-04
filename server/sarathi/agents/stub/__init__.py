"""Stub Agent: one Tool, so the whole voice path is testable before the real Agents land.

Shows the shape of an Agent package: `AGENT`, registered by one line in coordinator/agents.py.
"""

from pathlib import Path

from pydantic import BaseModel

from sarathi.coordinator.registry import Agent, ToolContext, ToolDef
from sarathi.gateway.results import ToolResult
from sarathi.gateway.strings import text


class NoArgs(BaseModel):
    pass


async def get_time(ctx: ToolContext, args: NoArgs) -> ToolResult:
    hhmm = ctx.now.strftime("%H:%M")
    return ToolResult({"time": hhmm, "speak": text("get_time_speak", ctx.locale, time=hhmm)})


AGENT = Agent(
    name="sarathi",
    package=Path(__file__).parent,
    tools=(ToolDef("get_time", "Current time in India (IST).", NoArgs, get_time),),
)
