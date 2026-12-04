from functools import lru_cache
from pathlib import Path

import yaml

_I18N = Path(__file__).resolve().parent.parent / "i18n"
_CATALOGUES = ("gateway.yaml", "coordinator.yaml")  # spoken templates; confirm.yaml is a lexicon


@lru_cache
def _load(locale: str) -> dict[str, str]:
    merged: dict[str, str] = {}
    for name in _CATALOGUES:
        merged |= yaml.safe_load((_I18N / locale / name).read_text(encoding="utf-8"))
    return merged


def text(key: str, locale: str = "hi", **params: str) -> str:
    return _load(locale)[key].format(**params)
