"""Crop doctor: photo diagnosis against the curated Crop KB, with escalation (PRD C-1..C-9)."""

from functools import cache
from pathlib import Path

from sarathi.agents.crop_doctor.tools import build_tools, summary_today
from sarathi.coordinator.registry import Agent
from sarathi.integrations.diag_model import DiagModel, GeminiDiagModel
from sarathi.integrations.photos import CloudPhotoStore, PhotoStore
from sarathi.settings import get_settings


@cache
def _real_diag() -> DiagModel:
    return GeminiDiagModel(get_settings())


@cache
def _real_photos() -> PhotoStore:
    return CloudPhotoStore(f"{get_settings().gcp_project}-media")


def make_agent(diag: DiagModel | None = None, photos: PhotoStore | None = None) -> Agent:
    """Tests pass fakes; production builds the real clients on first use."""
    return Agent(
        name="crop",
        package=Path(__file__).parent,
        tools=build_tools(lambda: diag or _real_diag(), lambda: photos or _real_photos()),
        summary_today=summary_today,
    )


AGENT = make_agent()

__all__ = ["AGENT", "make_agent"]
