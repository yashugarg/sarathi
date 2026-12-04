"""The Agent registry: one line per Agent package (tickets 12-16 add theirs here)."""

from sarathi.agents import stub
from sarathi.coordinator import core
from sarathi.coordinator.registry import Agent


def default_agents() -> list[Agent]:
    return [
        core.AGENT,
        stub.AGENT,
    ]
