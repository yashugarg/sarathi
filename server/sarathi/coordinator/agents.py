"""The Agent registry: one line per Agent package (tickets 12-16 add theirs here)."""

from sarathi.agents import crop_doctor, hisaab, mandi, profile, stub
from sarathi.coordinator import core, roundup
from sarathi.coordinator.registry import Agent


def default_agents() -> list[Agent]:
    agents: list[Agent] = []
    agents += [
        core.AGENT,
        mandi.AGENT,
        hisaab.AGENT,
        profile.AGENT,
        crop_doctor.AGENT,
        stub.AGENT,
        roundup.agent(lambda: agents),
    ]
    return agents
