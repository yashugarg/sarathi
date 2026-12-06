"""Crop KB access: the only source of Problems and Remedies (invariant 6, PRD C-4)."""

import re
from dataclasses import dataclass
from functools import cache
from pathlib import Path
from typing import Any

import yaml

KB_ROOT = Path(__file__).resolve().parents[2] / "content" / "crop_kb"


@dataclass(frozen=True)
class Problem:
    id: str
    crop: str
    raw: dict[str, Any]

    @property
    def names(self) -> dict[str, str]:
        return self.raw["names"]

    @property
    def symptoms(self) -> list[str]:
        return self.raw["symptoms"]

    @property
    def sources(self) -> list[str]:
        return [s["url"] for s in self.raw["sources"] if s["kind"] == "primary"]

    def usable_chemicals(self) -> list[dict[str, Any]]:
        """Verified, standing-crop remedies only: a `verified: false` one is never recommended."""
        return [
            c
            for c in self.raw["remedies"]["chemical"]
            if c.get("verified") is True and c["application"] != "seed_treatment"
        ]

    def name(self, locale: str) -> str:
        return self.names.get(locale) or self.names["hi"]


# Spoken and typed forms of each crop, casefolded. The farmer's own words beat the model's guess.
CROP_ALIASES: dict[str, tuple[str, ...]] = {
    "wheat": ("गेहूँ", "गेहूं", "गेहु", "गेंहू", "गेंहूँ", "gehun", "gehu", "gehoon", "wheat"),
    "soybean": ("सोयाबीन", "सोया बीन", "soyabean", "soyabeen", "soybean", "soya bean"),
}


def crop_from_text(text: str | None) -> str | None:
    """The one crop id named in `text`, or None when it names none or several."""
    folded = (text or "").casefold()

    def named(alias: str) -> bool:
        if alias.isascii():  # whole words only: not "buckwheat" or "wheatgrass"
            return re.search(rf"(?<![a-z]){re.escape(alias)}(?![a-z])", folded) is not None
        return alias in folded

    found = {c for c, names in CROP_ALIASES.items() if any(named(n) for n in names)}
    return found.pop() if len(found) == 1 else None


def kb_crops() -> list[str]:
    """Crop ids that have a KB, in a stable order."""
    return sorted(d.name for d in KB_ROOT.iterdir() if d.is_dir() and load_kb(d.name))


@cache
def load_kb(crop: str) -> dict[str, Problem]:
    """Problem id -> Problem for one crop; empty for a crop with no KB."""
    problems = {}
    for path in sorted((KB_ROOT / crop).glob("*.yaml")) if crop.isidentifier() else []:
        raw = yaml.safe_load(path.read_text(encoding="utf-8"))
        problems[raw["id"]] = Problem(raw["id"], crop, raw)
    return problems


def problems_text(crop: str) -> str:
    """The numbered Problem list the diagnosis model chooses from (ids, symptoms, look-alikes)."""
    blocks = []
    for p in load_kb(crop).values():
        lines = [f"problem_id: {p.id} ({p.names['en']})", "symptoms:"]
        lines += [f"  {i}. {s}" for i, s in enumerate(p.symptoms, 1)]
        for la in p.raw.get("look_alikes", []):
            lines.append(f"  not to confuse with {la['label']}: {la['how_to_tell_apart']}")
        blocks.append("\n".join(lines))
    return "\n\n".join(blocks)
