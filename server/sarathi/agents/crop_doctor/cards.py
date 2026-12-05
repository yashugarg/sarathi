"""Crop doctor Cards. Every remedy word is a KB literal or a fixed template around KB values."""

import re
from dataclasses import dataclass
from datetime import datetime
from typing import Any

from sarathi.agents.crop_doctor.kb import Problem
from sarathi.i18n import LOCALES, load_templates

KCC_PHONE = "18001801551"


def t(locale: str) -> dict[str, Any]:
    return load_templates(locale, "crop")


def _header(now: datetime, source: str = "crop_kb") -> dict[str, Any]:
    return {"as_of": now.isoformat(timespec="seconds"), "source": source}


def localised(en: str | None, hi: str | None, locale: str) -> dict[str, str] | None:
    """A {hi,en} pair, or None when the farmer's own language is missing (never model-translated).

    The other language may be empty: the app shows only the Session locale.
    """
    pair = {"hi": hi or "", "en": en or ""}
    return pair if pair[locale] else None


def _pairs(en: list[str], hi: list[str] | None, locale: str) -> list[dict[str, str]]:
    hi = hi if hi is not None and len(hi) == len(en) else [None] * len(en)
    return [p for e, h in zip(en, hi, strict=True) if (p := localised(e, h, locale))]


def dose_words(raw: str, locale: str) -> str:
    """'about 300 to 400 g' -> Hindi/English units around the KB's numbers, verbatim."""
    units = t(locale)["units"]
    return re.sub(r"[A-Za-z]+", lambda m: units.get(m.group(0), m.group(0)), raw)


def _dose(chem: dict[str, Any], locale: str) -> str | None:
    tpl = t(locale)
    parts = []
    for key, tkey in (
        ("dose_per_acre", "dose_acre"),
        ("dose_per_litre", "dose_litre"),
        ("water_per_acre", "dose_water"),
    ):
        if chem.get(key):
            parts.append(tpl[tkey].format(v=dose_words(chem[key], locale)))
    return tpl["dose"].format(parts=", ".join(parts)) if parts else None


def diagnosis_card(
    now: datetime,
    diagnosis_id: str,
    crop: dict[str, Any],
    candidates: list[dict[str, Any]],
    escalate: bool,
    speak: str,
) -> dict[str, Any]:
    return {
        "speak": speak,
        **_header(now),
        "diagnosis_id": diagnosis_id,
        "crop": crop,
        "escalate": escalate,
        "candidates": candidates,
    }


@dataclass(frozen=True)
class RemedyOut:
    payload: dict[str, Any]
    speak: str
    chemical: bool


def remedy_card(now: datetime, diagnosis_id: str, problem: Problem, locale: str) -> RemedyOut:
    """The first verified chemical (KB order) plus the organic options and the escalation list."""
    tpl = t(locale)
    raw = problem.raw
    oi = raw["remedies"]["organic_ipm"]
    organic = _pairs(oi.get("options") or [], oi.get("options_hi"), locale)
    watch = _pairs(raw["escalate"]["when"], raw["escalate"].get("when_hi"), locale)
    payload: dict[str, Any] = {
        **_header(now),
        "diagnosis_id": diagnosis_id,
        "problem_id": problem.id,
        "names": {k: problem.names.get(k, "") for k in LOCALES},
        "actions": [],
        "ppe": [],
        "organic": organic,
        "watch_for": watch,
    }
    chems = problem.usable_chemicals()
    if not chems:
        payload["speak"] = tpl["organic_only"]
        return RemedyOut(payload, tpl["organic_only"], chemical=False)

    c = chems[0]
    verb = tpl["soil" if c["application"] == "soil_application" else "spray"]
    sentences = [verb.format(name=c["generic_name"])]
    action = {
        loc: t(loc)["soil" if c["application"] == "soil_application" else "spray"].format(
            name=c["generic_name"]
        )
        for loc in LOCALES
    }
    payload["actions"].append(action)
    if timing := localised(c.get("timing"), c.get("timing_hi"), locale):
        payload["actions"].append(timing)
    dose = {loc: _dose(c, loc) for loc in LOCALES}
    if dose[locale]:
        payload["dose"] = {loc: dose[loc] or "" for loc in LOCALES}
        sentences.append(dose[locale])
    payload["ppe"] = _pairs(c["ppe"], c.get("ppe_hi"), locale)
    if c.get("phi_days") is not None:
        payload["phi_days"] = c["phi_days"]
        sentences.append(tpl["phi"].format(days=c["phi_days"]))
    sentences.append(tpl["label"])
    stop = "।" if locale == "hi" else "."
    speak = " ".join(s if s.endswith(("।", ".")) else s + stop for s in sentences)
    payload["speak"] = speak
    return RemedyOut(payload, speak, chemical=True)


def escalate_card(now: datetime, reason: str, speak: str) -> dict[str, Any]:
    return {
        "speak": speak,
        **_header(now),
        "reason": reason,
        "helpline": {
            "names": {loc: t(loc)["helpline"] for loc in LOCALES},
            "phone": KCC_PHONE,
        },
    }


def disclaimer_card(now: datetime, speak: str) -> dict[str, Any]:
    return {
        "speak": speak,
        **_header(now, "system"),
        "notice_kind": "disclaimer",
        "code": "crop_advice",
    }
