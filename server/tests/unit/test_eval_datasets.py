"""Schema checks over evals/*.yaml (ticket 23a, HLD §18).

Tool names and argument names are copied from HLD §7.4 on purpose, so a rename in the HLD fails here
rather than silently drifting from the eval sets.
"""

from pathlib import Path

import pytest
import yaml

EVALS = Path(__file__).resolve().parents[3] / "evals"

# HLD §7.4: tool -> allowed arg names.
TOOLS: dict[str, set[str]] = {
    "get_daily_roundup": set(),
    "open_screen": {"screen", "params"},
    "get_prices_today": {"crop", "mandi_ids"},
    "get_price_trend": {"crop", "mandi_id", "window"},
    "compare_mandis": {"crop"},
    "find_party": {"name"},
    "hisaab_draft": {
        "kind",
        "party",
        "amount",
        "category",
        "qty",
        "unit",
        "rate",
        "crop",
        "mandi",
        "date",
        "note",
    },  # fmt: skip
    "hisaab_draft_worker": {"name", "terms_kind", "amount_or_rate", "unit", "start_date"},
    "hisaab_draft_attendance": {"date", "present", "leave", "half_day", "piece_work"},
    "hisaab_amend": {"draft_id", "changes"},
    "hisaab_confirm": {"draft_id"},
    "hisaab_cancel": {"draft_id"},
    "hisaab_undo": {"entry_id"},
    "get_balance": {"party"},
    "get_totals": {"scope", "month", "category", "season_id"},
    "list_entries": {"party", "kind", "since", "limit"},
    "diagnose_crop": {
        "photo_id",
        "crop",
        "plot",
        "stage_days",
        "days_since_spray",
        "affected_share",
        "farmer_words",
    },  # fmt: skip
    "escalate_to_expert": {"reason"},
    "update_profile": {"patch"},
}
MONEY_ARGS = {"amount", "rate", "amount_or_rate"}
DATE_TOKENS = {"today", "yesterday", "day_before", "last_week"}
TERMS_KINDS = {"yearly", "daily", "per_unit"}
UNITS = {"kg", "quintal", "bag"}
EXPECTS = {"tool", "clarify", "no_tool"}
CONFIRM_LABELS = {"affirm", "negate", "unclear"}
LOCALES = {"hi", "en"}
CASE_FILES = {
    "hisaab_utterances.yaml": 60,
    "mandi_utterances.yaml": 20,
    "roundup_misc.yaml": 10,
}


def _load(name: str):
    return yaml.safe_load((EVALS / name).read_text(encoding="utf-8"))


@pytest.fixture(scope="module")
def ctx() -> dict:
    return _load("demo_context.yaml")


@pytest.fixture(scope="module")
def cases() -> list[dict]:
    return [dict(c, _file=f) for f in CASE_FILES for c in _load(f)]


def _names(context: dict) -> set[str]:
    names = set(context["new_names"])
    for p in context["parties"]:
        names.add(p["name"])
        names.update(p["aliases"])
    return names


def _is_int(v) -> bool:
    return isinstance(v, int) and not isinstance(v, bool)


def test_demo_context_is_consistent(ctx):
    for key, c in ctx["contexts"].items():
        ids = [p["id"] for p in c["parties"]]
        assert len(ids) == len(set(ids)), key
        assert set(c["mandi_ids"]) <= set(ctx["mandis"]), key
        for p in c["parties"]:
            terms = p.get("terms")
            if terms:
                assert terms["kind"] in TERMS_KINDS
                for k in ("amount_paise", "rate_paise"):
                    if k in terms:
                        assert _is_int(terms[k]) and terms[k] % 100 == 0
    # Only the second context may hold two Ramus.
    ramus = [
        p for p in ctx["contexts"]["demo_ramesh"]["parties"] if "रामू" in (p["name"], *p["aliases"])
    ]
    assert len(ramus) == 1


@pytest.mark.parametrize("name,minimum", CASE_FILES.items())
def test_minimum_cases_per_file(name, minimum):
    assert len(_load(name)) >= minimum


def test_total_cases_and_clarify_ratio(cases):
    assert len(cases) >= 90
    clarify = sum(c["expect"] == "clarify" for c in cases)
    assert clarify / len(cases) >= 0.20, f"{clarify}/{len(cases)}"


def test_ids_are_unique_across_files(cases):
    ids = [c["id"] for c in cases]
    assert len(ids) == len(set(ids))


def test_english_and_hinglish_coverage(cases):
    tagged = [c for c in cases if {"english", "hinglish"} & set(c["tags"])]
    assert len(tagged) >= 10


def test_every_case_is_well_formed(cases, ctx):
    for c in cases:
        where = c["id"]
        assert c["utterance"].strip(), where
        assert c["context"] in ctx["contexts"], where
        assert c["locale"] in LOCALES, where
        assert c["tags"], where
        assert c["expect"] in EXPECTS, where
        if c["expect"] == "tool":
            assert c["tool"] in TOOLS, where
            assert isinstance(c["args"], dict), where
        elif c["expect"] == "clarify":
            assert c["missing"] and all(isinstance(m, str) for m in c["missing"]), where
            assert "tool" not in c, where
        else:
            assert "tool" not in c and "missing" not in c, where
        if "state" in c:
            assert set(c["state"]) <= {"open_draft", "last_entry"}, where
            for s in c["state"].values():
                assert _is_int(s["amount"]) and s["amount"] % 100 == 0, where


def _check_party(value, context, where):
    assert value in _names(context), f"{where}: unknown party {value!r}"


def test_tool_calls_match_the_catalog_and_demo_context(cases, ctx):
    for c in cases:
        if c["expect"] != "tool":
            continue
        where = c["id"]
        context = ctx["contexts"][c["context"]]
        tool, args = c["tool"], c["args"]
        assert set(args) <= TOOLS[tool], f"{where}: args {set(args) - TOOLS[tool]} not in HLD §7.4"
        for k in MONEY_ARGS & set(args):
            v = args[k]
            assert _is_int(v) and v > 0 and v % 100 == 0, (
                f"{where}: {k}={v!r} must be whole-rupee paise"
            )
        if "qty" in args:
            assert args["qty"] > 0, where
        if "unit" in args:
            assert args["unit"] in UNITS, where
        if "crop" in args:
            assert args["crop"] in ctx["crops"], where
        if "mandi" in args:
            assert args["mandi"] in ctx["mandis"], where
        if "mandi_id" in args:
            assert args["mandi_id"] in ctx["mandis"], where
        for m in args.get("mandi_ids", []):
            assert m in ctx["mandis"], where
        if "party" in args:
            _check_party(args["party"], context, where)
        if "date" in args:
            assert args["date"] in DATE_TOKENS or len(args["date"]) == 10, where
        if "since" in args:
            assert args["since"] in DATE_TOKENS, where
        if tool == "hisaab_draft":
            assert args["kind"] in ctx["draft_kinds"], where
            if "category" in args:
                assert args["category"] in ctx["categories"], where
        if tool == "hisaab_draft_worker":
            assert args["terms_kind"] in TERMS_KINDS, where
            assert args["name"] in _names(context), where
        if tool == "hisaab_draft_attendance":
            for key in ("present", "leave", "half_day"):
                for n in args.get(key, []):
                    _check_party(n, context, where)
            for pw in args.get("piece_work", []):
                _check_party(pw["name"], context, where)
                assert pw["qty"] > 0 and pw["unit"] in UNITS, where
        if tool == "open_screen":
            assert args["screen"] in ctx["screens"], where
        if tool == "get_totals":
            assert args["scope"] in {"season", "month"}, where
        if tool == "hisaab_amend":
            draft = c["state"]["open_draft"]
            assert args["draft_id"] == draft["id"], where
            changes = args["changes"]
            assert changes, where
            for k in MONEY_ARGS & set(changes):
                assert _is_int(changes[k]) and changes[k] % 100 == 0, where
            if "party" in changes:
                _check_party(changes["party"], context, where)
            if "kind" in changes:
                assert changes["kind"] in ctx["draft_kinds"], where
        if tool in {"hisaab_amend", "hisaab_cancel"}:
            assert "open_draft" in c.get("state", {}), where
        if tool == "hisaab_undo":
            assert "last_entry" in c.get("state", {}), where


def test_ambiguous_name_cases_use_the_two_ramu_context(cases):
    for c in cases:
        if "ambiguous_name" in c["tags"]:
            assert c["context"] == "demo_ramesh_two_ramus", c["id"]
    # A bare "रामू" with a clarify expectation only makes sense where two Ramus exist.
    for c in cases:
        if c["expect"] == "clarify" and "ambiguous_name" in c["tags"]:
            assert c["missing"] == ["party"], c["id"]


def test_credit_and_deduction_markers_are_well_typed(cases):
    for c in cases:
        if "credit" in c:
            assert isinstance(c["credit"], bool) and c["tool"] == "hisaab_draft", c["id"]
        if "note_mentions" in c:
            assert c["tool"] == "hisaab_draft" and c["args"]["kind"] == "sale", c["id"]
            assert all(isinstance(s, str) and s for s in c["note_mentions"]), c["id"]
    assert any("deductions" in c["tags"] for c in cases)


def test_confirm_replies():
    replies = _load("confirm_replies.yaml")
    assert len(replies) >= 30
    ids = [r["id"] for r in replies]
    assert len(ids) == len(set(ids))
    for r in replies:
        assert r["reply"].strip() and r["readback"].strip(), r["id"]
        assert r["label"] in CONFIRM_LABELS, r["id"]
        assert r["locale"] in LOCALES, r["id"]
    assert {r["label"] for r in replies} == CONFIRM_LABELS
    texts = {r["reply"]: r["label"] for r in replies}
    # The examples the ticket names, with the labels the gate rules (HLD §9.2) give them.
    assert texts["हाँ"] == "affirm"
    assert texts["हां जी कर दो"] == "affirm"
    assert texts["नहीं"] == "negate"
    assert texts["हाँ… नहीं रुको"] == "negate"
    assert texts["नहीं 400"] == "negate"
    assert texts["हम्म"] == "unclear"
    # Any digit in a reply is a correction, so it can never be labelled affirm.
    for r in replies:
        if any(ch.isdigit() for ch in r["reply"]):
            assert r["label"] == "negate", r["id"]
