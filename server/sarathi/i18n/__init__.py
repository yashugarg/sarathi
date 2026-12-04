"""Locale templates (sarathi/i18n/<locale>/<name>.yaml), loaded outside domain/ so it stays pure:
callers load a mapping here and pass it to domain renderers. (gateway/strings.py still has its own
loader; fold it in here later.)"""

import copy
from functools import cache
from importlib import resources
from typing import Any

import yaml

LOCALES = ("hi", "en")


@cache
def _read(locale: str, name: str) -> dict[str, Any]:
    path = resources.files("sarathi.i18n").joinpath(locale, f"{name}.yaml")
    return yaml.safe_load(path.read_text(encoding="utf-8"))


def load_templates(locale: str, name: str = "briefing") -> dict[str, Any]:
    """Packaged static strings, as a fresh copy. Unknown locale -> ValueError."""
    if locale not in LOCALES or not name.isidentifier():
        raise ValueError(f"unsupported locale or template: {locale!r}/{name!r}")
    return copy.deepcopy(_read(locale, name))
