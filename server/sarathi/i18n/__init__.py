"""Locale templates (sarathi/i18n/<locale>/<name>.yaml). The only place that reads them, so
domain/ stays pure: callers load a mapping here and pass it to domain renderers."""

from functools import cache
from importlib import resources
from typing import Any

import yaml


@cache
def load_templates(locale: str, name: str = "briefing") -> dict[str, Any]:
    """Packaged static strings. A missing locale or file raises FileNotFoundError."""
    path = resources.files("sarathi.i18n").joinpath(locale, f"{name}.yaml")
    return yaml.safe_load(path.read_text(encoding="utf-8"))
