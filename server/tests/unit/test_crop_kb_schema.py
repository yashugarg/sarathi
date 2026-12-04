"""Schema validation for the curated crop KB (see sarathi/content/crop_kb/SCHEMA.md)."""

import re
from pathlib import Path

import pytest
import yaml

KB_ROOT = Path(__file__).resolve().parents[2] / "sarathi" / "content" / "crop_kb"
FILES = sorted(KB_ROOT.glob("*/*.yaml"))

CROPS = {"soybean", "wheat"}
CATEGORIES = {"disease", "pest", "deficiency"}
STAGES = {
    "soybean": {"pre_sowing", "seedling", "vegetative", "flowering", "pod_fill", "maturity"},
    "wheat": {
        "pre_sowing",
        "germination",
        "tillering",
        "jointing",
        "booting",
        "heading_flowering",
        "grain_fill",
        "maturity",
    },
}
APPLICATIONS = {"foliar_spray", "seed_treatment", "soil_application"}
# Dose fields that must be a non-empty value, or be listed in `gaps`, per application type.
REQUIRED_DOSE_FIELDS = {
    "foliar_spray": ["dose_per_acre", "dose_per_litre", "water_per_acre", "phi_days"],
    "seed_treatment": ["dose_per_kg_seed"],
    "soil_application": ["dose_per_acre", "phi_days"],
}
DEVANAGARI = re.compile(r"[ऀ-ॿ]")


def _load(path: Path) -> dict:
    with path.open(encoding="utf-8") as f:
        data = yaml.safe_load(f)
    assert isinstance(data, dict), f"{path} must be a mapping"
    return data


def _all() -> dict[str, dict]:
    return {p.stem: _load(p) for p in FILES}


def _blank(value) -> bool:
    return value is None or (isinstance(value, str) and not value.strip())


def _nonempty_str(value) -> bool:
    return isinstance(value, str) and bool(value.strip())


def _is_url(value) -> bool:
    return isinstance(value, str) and value.startswith("https://")


def test_kb_has_enough_problems() -> None:
    assert len(FILES) >= 12  # no upper bound: uncovered Problems get added later
    crops = {p.parent.name for p in FILES}
    assert crops == CROPS


def test_ids_unique() -> None:
    ids = [d["id"] for d in _all().values()]
    assert len(ids) == len(set(ids))


@pytest.mark.parametrize("path", FILES, ids=lambda p: p.stem)
class TestProblemFile:
    def test_identity(self, path: Path) -> None:
        d = _load(path)
        assert d["id"] == path.stem
        assert re.fullmatch(r"[a-z][a-z0-9_]*", d["id"])
        assert d["crop"] == path.parent.name
        assert d["crop"] in CROPS
        assert d["id"].startswith(d["crop"] + "_")
        assert d["category"] in CATEGORIES
        assert isinstance(d["kb_version"], int) and d["kb_version"] >= 1

    def test_names(self, path: Path) -> None:
        names = _load(path)["names"]
        assert DEVANAGARI.search(names["hi"]), "names.hi must be Devanagari"
        assert _nonempty_str(names["en"])
        assert _nonempty_str(names["scientific"])
        for alias in names.get("hi_aliases", []):
            assert DEVANAGARI.search(alias)

    def test_descriptive_fields(self, path: Path) -> None:
        d = _load(path)
        assert _nonempty_str(d["causal_agent"])
        assert d["stages"], "stages must not be empty"
        assert set(d["stages"]) <= STAGES[d["crop"]]
        assert len(d["symptoms"]) >= 3
        assert all(_nonempty_str(s) for s in d["symptoms"])
        assert "thresholds" in d  # may be null, but must be stated

    def test_look_alikes(self, path: Path) -> None:
        d = _load(path)
        known = set(_all())
        assert d["look_alikes"], "at least one look-alike with how to tell apart"
        for la in d["look_alikes"]:
            assert _nonempty_str(la["label"])
            assert _nonempty_str(la["how_to_tell_apart"])
            if la["problem_id"] is not None:
                assert la["problem_id"] in known
                assert la["problem_id"] != d["id"]

    def test_chemical_remedies(self, path: Path) -> None:
        for r in _load(path)["remedies"]["chemical"]:
            assert _nonempty_str(r["generic_name"])
            assert r["application"] in APPLICATIONS
            assert _nonempty_str(r["dose_basis"])
            assert _nonempty_str(r["timing"])
            assert r["ppe"] and all(_nonempty_str(p) for p in r["ppe"])
            reg = r["registration"]
            assert reg["status"] in {"registered", "not_found", "not_applicable"}
            assert _is_url(reg["source_url"])
            assert _nonempty_str(reg["basis"])
            assert isinstance(r["verified"], bool)
            assert isinstance(r["gaps"], list)
            assert isinstance(r["flags"], list)
            if r["verified"]:
                assert reg["status"] == "registered"
            else:
                assert r["flags"], "verified: false needs flags for the reviewer"

            required = REQUIRED_DOSE_FIELDS[r["application"]]
            for field in required:
                if field == "phi_days" and r.get("phi_not_applicable"):
                    continue
                if _blank(r.get(field)):
                    assert field in r["gaps"], f"{field} is empty but not listed in gaps"
                else:
                    assert field not in r["gaps"], f"{field} is set but listed in gaps"
            for gap in r["gaps"]:
                assert gap in required, f"unknown gap {gap}"
            if r["application"] == "seed_treatment":
                assert r.get("phi_not_applicable") is True
            if r.get("phi_days") is not None:
                assert isinstance(r["phi_days"], int) and r["phi_days"] >= 0
            # An unverified or gappy chemical must never be the only thing we can say.
            if r["gaps"]:
                assert r["verified"] is False or r["application"] != "foliar_spray"

    def test_organic_or_explicit_none(self, path: Path) -> None:
        o = _load(path)["remedies"]["organic_ipm"]
        assert isinstance(o["available"], bool)
        if o["available"]:
            assert o["options"] and all(_nonempty_str(x) for x in o["options"])
        else:
            assert _nonempty_str(o["none_known_reason"])

    def test_escalation(self, path: Path) -> None:
        e = _load(path)["escalate"]
        assert len(e["when"]) >= 2
        assert e["contact"] == "kcc_kvk"

    def test_sources(self, path: Path) -> None:
        sources = _load(path)["sources"]
        assert sources
        for s in sources:
            assert _nonempty_str(s["title"])
            assert _is_url(s["url"])
            assert s["kind"] in {"primary", "secondary"}
            assert _nonempty_str(str(s["accessed"]))
        assert any(s["kind"] == "primary" for s in sources)

    def test_review_block(self, path: Path) -> None:
        r = _load(path)["review"]
        assert r["status"] in {"draft", "agronomist_reviewed"}
        assert isinstance(r["flags"], list)


LABELS = Path(__file__).resolve().parents[3] / "evals" / "crop_photos" / "labels.yaml"


def test_photo_labels_file() -> None:
    data = _load(LABELS)
    photos = data["photos"]
    known = set(_all())
    assert len(photos) >= 15
    assert len({p["id"] for p in photos}) == len(photos)
    assert sum(1 for p in photos if p["case_type"] == "unclear") >= 2
    for p in photos:
        assert p["crop"] in CROPS
        assert p["problem_id"] == "none" or p["problem_id"] in known
        assert _is_url(p["page_url"]) and _is_url(p["image_url"])
        assert _nonempty_str(p["licence"])
        assert p["label_confidence"] in {"high", "medium", "low"}
        assert p["case_type"] in {"clear", "unclear"}
        if p["case_type"] == "unclear":
            assert p["label_confidence"] == "low"
    for pid in data["uncovered_problems"]:
        assert pid in known
