"""Profile Agent: voice onboarding and profile updates (PRD O-2, O-3, O-4 basic, O-8)."""

from pathlib import Path

from sarathi.agents.profile import tools as t
from sarathi.coordinator.registry import Agent, ToolDef

AGENT = Agent(
    name="sarathi",
    package=Path(__file__).parent,
    tools=(
        ToolDef(
            "onboarding_next",
            "Onboarding: which step is next (consent first), and what to ask.",
            t.NoArgs,
            t.onboarding_next,
        ),
        ToolDef(
            "record_consent",
            "Onboarding: the farmer said yes to the data notice.",
            t.NoArgs,
            t.record_consent,
            "write",
        ),
        ToolDef(
            "update_profile",
            "Save profile answers (name, place, crops with area, plots, mandis, workers, dealer).",
            t.UpdateProfileArgs,
            t.update_profile,
            "write",
        ),
        ToolDef(
            "request_permission",
            "Ask the app to request the mic, camera or notification permission now.",
            t.PermissionArgs,
            t.request_permission,
        ),
    ),
)
