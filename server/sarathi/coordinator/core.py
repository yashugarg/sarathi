"""Coordinator-owned Tools: `open_screen` (R-7)."""

from pathlib import Path
from typing import Any, Literal

from pydantic import BaseModel, Field

from sarathi.coordinator.registry import Agent, ToolContext, ToolDef
from sarathi.gateway.results import ToolResult
from sarathi.gateway.strings import text

Screen = Literal[
    "home", "farm_books", "worker_ledger", "price_analysis", "diagnosis", "briefing_player"
]


class OpenScreenArgs(BaseModel):
    screen: Screen
    params: dict[str, Any] = Field(default_factory=dict)


async def open_screen(ctx: ToolContext, args: OpenScreenArgs) -> ToolResult:
    return ToolResult(
        {"speak": text("open_screen_speak", ctx.locale)}, navigate=(args.screen, args.params)
    )


AGENT = Agent(
    name="sarathi",
    package=Path(__file__).parent,
    tools=(ToolDef("open_screen", "Open a screen in the app.", OpenScreenArgs, open_screen),),
)
