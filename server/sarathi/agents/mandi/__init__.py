"""Mandi agent: today's price, trend and mandi ranking (PRD M-1..M-3, M-6, M-9)."""

from pathlib import Path

from sarathi.agents.mandi.tools import TOOLS, summary_today
from sarathi.coordinator.registry import Agent

AGENT = Agent(name="mandi", package=Path(__file__).parent, tools=TOOLS, summary_today=summary_today)

__all__ = ["AGENT"]
