from functools import lru_cache
from pathlib import Path

import yaml

_I18N = Path(__file__).resolve().parent.parent / "i18n"


@lru_cache
def _load(locale: str) -> dict[str, str]:
    return yaml.safe_load((_I18N / locale / "gateway.yaml").read_text(encoding="utf-8"))


def text(key: str, locale: str = "hi", **params: str) -> str:
    return _load(locale)[key].format(**params)
