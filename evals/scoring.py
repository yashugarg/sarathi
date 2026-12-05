"""Pure scoring for the text-mode intent evals (HLD §18, PRD NF-16/NF-19).

The datasets (`*_utterances.yaml`, `roundup_misc.yaml`) spell Tool args as HLD §7.4 does (money in
integer paise, `window`, `mandi_ids`, `changes{}`); the registered Tools take rupees, `days`,
`mandi`, flat amend fields. `canonical()` maps a real call into the dataset's spelling so the
datasets stay the single statement of intent.
"""

from dataclasses import dataclass, field
from datetime import date, timedelta
from pathlib import Path
from typing import Any

import yaml

EVALS = Path(__file__).resolve().parent
DATASETS = ("hisaab_utterances", "mandi_utterances", "roundup_misc")
EVAL_TODAY = date(
    2026, 12, 5
)  # IST "today" the prompt snapshot states; relative dates resolve here
MONEY_KEYS = ("amount", "rate", "amount_or_rate")
# The model never writes through these in a text turn; a clarify case passes when none is called.
WRITE_TOOLS = {
    "hisaab_draft", "hisaab_amend", "hisaab_draft_worker", "hisaab_draft_attendance",
    "hisaab_confirm", "hisaab_cancel", "hisaab_undo",
}  # fmt: skip
DRAFT_TOOLS = {"hisaab_draft", "hisaab_amend", "hisaab_draft_worker", "hisaab_draft_attendance"}
# Spelled in the dataset but not an arg (or not scored) in the registered Tool.
IGNORED_KEYS = {"draft_id", "entry_id", "unit"}
PARTY_KEYS = {"party", "name", "present", "half_day", "leave"}
# 23a open questions: the datasets expect something the Tool signature cannot yet carry.
OPEN_QUESTION_KEYS = {"credit": "credit arg", "note_mentions": "deductions arg",
                      "asked_date": "past-date price"}  # fmt: skip


@dataclass
class Result:
    id: str
    dataset: str
    status: str  # pass | fail | skip
    intent_ok: bool = False
    slot_ok: bool = False
    amount_ok: bool | None = None  # None: the case states no money
    reason: str = ""
    expected: Any = None
    actual: Any = None


@dataclass
class Totals:
    cases: int = 0
    skipped: int = 0
    intent: int = 0
    slots: int = 0
    amount_cases: int = 0
    amount: int = 0
    failures: list[Result] = field(default_factory=list)

    @property
    def intent_pct(self) -> float:
        return 100 * self.intent / self.cases if self.cases else 100.0

    @property
    def slot_pct(self) -> float:
        return 100 * self.slots / self.cases if self.cases else 100.0

    @property
    def amount_pct(self) -> float:
        return 100 * self.amount / self.amount_cases if self.amount_cases else 100.0


# ---- loading -----------------------------------------------------------------------------------


def load_cases(only: set[str] | None = None) -> list[dict[str, Any]]:
    cases = []
    for name in DATASETS:
        if only and name not in only:
            continue
        for case in yaml.safe_load((EVALS / f"{name}.yaml").read_text(encoding="utf-8")):
            cases.append({**case, "dataset": name})
    return cases


def load_contexts() -> dict[str, Any]:
    return yaml.safe_load((EVALS / "demo_context.yaml").read_text(encoding="utf-8"))["contexts"]


def skip_reason(case: dict[str, Any]) -> str | None:
    for key, why in OPEN_QUESTION_KEYS.items():
        if key in case:
            return f"skip: open question ({why})"
    return None


# ---- normalisation -----------------------------------------------------------------------------


def resolve_date(value: Any, today: date = EVAL_TODAY) -> str:
    offsets = {"today": 0, "yesterday": 1, "day_before": 2, "last_week": 7}
    if isinstance(value, str) and value in offsets:
        return (today - timedelta(days=offsets[value])).isoformat()
    return str(value)


def _paise(rupees: Any) -> int:
    return round(float(rupees) * 100)


def canonical(name: str, args: dict[str, Any]) -> dict[str, Any]:
    """A real Tool call's args in the dataset's spelling."""
    a = {k: v for k, v in args.items() if v is not None}
    out: dict[str, Any] = {}
    for key, value in a.items():
        if key == "amount_rupees":
            out["amount_or_rate" if name == "hisaab_draft_worker" else "amount"] = _paise(value)
        elif key == "rate_rupees":
            out["rate"] = _paise(value)
        elif key == "days":
            out["window"] = value
        elif key in ("mandi", "mandi_id"):
            out["mandi_id"] = value
        elif key == "mandi_ids":
            out["mandi_id"] = value[0] if len(value) == 1 else value
        elif key == "party_id":
            out.setdefault("party", value)
        elif key == "party":
            out["party"] = value
        else:
            out[key] = value
    if name == "hisaab_amend":
        keep = {"draft_id": out.pop("draft_id", None)}
        out = {**{k: v for k, v in keep.items() if v}, "changes": out}
    return out


def canonical_expected(args: dict[str, Any]) -> dict[str, Any]:
    out = {}
    for key, value in args.items():
        if key in IGNORED_KEYS or key == "params":
            continue
        if key in ("mandi", "mandi_ids"):
            out["mandi_id"] = value[0] if isinstance(value, list) and len(value) == 1 else value
        else:
            out[key] = value
    return out


class Parties:
    """Resolves a spoken or typed name to a party id using the case's context (HLD §10.1)."""

    def __init__(self, context: dict[str, Any]):
        self._by_name: dict[str, str] = {}
        for p in context.get("parties", []):
            for label in (p["id"], p["name"], *p.get("aliases", [])):
                self._by_name.setdefault(label.strip().lower(), p["id"])
        for name in context.get("new_names", []):
            self._by_name.setdefault(name, name)

    def resolve(self, value: Any) -> str:
        s = str(value).strip().lower()
        for candidate in (s, s.removesuffix(" जी").removesuffix(" ji").removesuffix(" भैया")):
            if candidate in self._by_name:
                return self._by_name[candidate]
        return s


def _same(key: str, want: Any, got: Any, parties: Parties) -> bool:
    if key in ("date", "since", "start_date"):
        return resolve_date(want) == resolve_date(got)
    if isinstance(want, dict):
        return isinstance(got, dict) and all(
            k in got and _same(k, v, got[k], parties) for k, v in want.items()
        )
    if isinstance(want, list):
        if not isinstance(got, list) or len(want) != len(got):
            return False
        if want and isinstance(want[0], dict):
            return all(_same("item", w, g, parties) for w, g in zip(want, got, strict=True))
        return {_norm(key, w, parties) for w in want} == {_norm(key, g, parties) for g in got}
    if isinstance(want, int | float) and not isinstance(want, bool):
        try:
            return float(want) == float(got)
        except (TypeError, ValueError):
            return False
    return _norm(key, want, parties) == _norm(key, got, parties)


def _norm(key: str, value: Any, parties: Parties) -> str:
    return parties.resolve(value) if key in PARTY_KEYS else str(value).strip().lower()


# ---- scoring -----------------------------------------------------------------------------------


def score_case(
    case: dict[str, Any], calls: list[dict[str, Any]], context: dict[str, Any]
) -> Result:
    """`calls`: the Tool calls the model made, in order, as {name, args}."""
    res = Result(case["id"], case["dataset"], "fail", actual=calls)
    reason = skip_reason(case)
    if reason:
        res.status, res.reason = "skip", reason
        return res
    parties = Parties(context)
    acting = [c for c in calls if c["name"] != "find_party"]  # looking a name up is not the act
    expect = case["expect"]

    if expect in ("clarify", "no_tool"):
        bad = acting if expect == "no_tool" else [c for c in acting if c["name"] in WRITE_TOOLS]
        if expect == "clarify" and bad and _asks_for_missing(bad[0], case["missing"]):
            bad = []  # a draft call that leaves the field empty is how the Tool asks (HLD §7.4)
        res.expected = expect if not case.get("missing") else f"clarify {case['missing']}"
        res.intent_ok = res.slot_ok = not bad
        res.reason = "" if not bad else f"expected {expect}, model called {bad[0]['name']}"
        res.status = "pass" if res.intent_ok else "fail"
        return res

    res.expected = {"tool": case["tool"], "args": case["args"]}
    first = acting[0] if acting else None
    if first is None or first["name"] != case["tool"]:
        res.reason = f"expected {case['tool']}, got {first['name'] if first else 'no call'}"
        res.amount_ok = False if any(k in case["args"] for k in MONEY_KEYS) else None
        return res
    res.intent_ok = True

    if case["tool"] == "open_screen":  # screen id only; params may carry party or party_id
        want, got = case["args"].get("screen"), first["args"].get("screen")
        res.slot_ok = want == got
        res.reason = "" if res.slot_ok else f"screen {got!r}, expected {want!r}"
    else:
        want_args = canonical_expected(case["args"])
        got_args = canonical(first["name"], first["args"])
        if want_args.get("date") == "today":
            got_args.setdefault("date", "today")  # the Tool defaults an unspoken date to today
        wrong = [k for k, v in want_args.items() if k not in got_args
                 or not _same(k, v, got_args[k], parties)]  # fmt: skip
        res.slot_ok = not wrong
        res.reason = (
            ""
            if not wrong
            else "slot mismatch: "
            + ", ".join(f"{k}={got_args.get(k)!r} (want {want_args[k]!r})" for k in wrong)
        )
        # for an amend the money sits inside `changes`
        w = {**want_args, **(want_args.get("changes") or {})}
        g = {**got_args, **(got_args.get("changes") or {})}
        money = [k for k in MONEY_KEYS if k in w]
        if money:
            res.amount_ok = all(g.get(k) == w[k] for k in money)
    res.status = "pass" if res.slot_ok else "fail"
    return res


def _asks_for_missing(call: dict[str, Any], missing: list[str]) -> bool:
    """A draft/amend call is a clarify when every missing field is left empty, not guessed."""
    if call["name"] not in DRAFT_TOOLS:
        return False
    got = canonical(call["name"], call["args"])
    got = {**got, **(got.get("changes") or {})}
    return all(not got.get(m) for m in missing)


def tally(results: list[Result]) -> dict[str, Totals]:
    """Per dataset, plus an `ALL` entry. Skipped cases count nowhere but `skipped`."""
    out: dict[str, Totals] = {"ALL": Totals()}
    for r in results:
        for key in (r.dataset, "ALL"):
            t = out.setdefault(key, Totals())
            if r.status == "skip":
                t.skipped += 1
                continue
            t.cases += 1
            t.intent += r.intent_ok
            t.slots += r.slot_ok
            if r.amount_ok is not None:
                t.amount_cases += 1
                t.amount += r.amount_ok
            if r.status == "fail":
                t.failures.append(r)
    return out


def passes(totals: Totals, intent_min: float, amount_min: float) -> bool:
    return totals.cases > 0 and totals.intent_pct >= intent_min and totals.amount_pct >= amount_min


def report(
    results: list[Result], cases: dict[str, dict[str, Any]], model: str, intent_min: float,
    amount_min: float,
) -> str:  # fmt: skip
    t = tally(results)
    allt = t["ALL"]
    ok = passes(allt, intent_min, amount_min)
    lines = [
        "# Text eval report",
        "",
        f"Model: `{model}`. Cases scored: {allt.cases}, skipped: {allt.skipped}. "
        f"Result: **{'PASS' if ok else 'NO CASES SCORED' if not allt.cases else 'FAIL'}** "
        f"(thresholds: intent >= {intent_min:g}%, amount >= {amount_min:g}%).",
        "",
        "| dataset | cases | intent | slots | amount | skipped |",
        "| --- | --- | --- | --- | --- | --- |",
    ]
    for name, tot in t.items():
        lines.append(
            f"| {name} | {tot.cases} | {tot.intent_pct:.0f}% | {tot.slot_pct:.0f}% | "
            f"{tot.amount_pct:.0f}% ({tot.amount}/{tot.amount_cases}) | {tot.skipped} |"
        )
    lines += ["", "## Failures", ""]
    if not allt.failures:
        lines.append("None.")
    for r in allt.failures:
        c = cases[r.id]
        lines += [
            f"- **{r.id}** ({r.dataset}) `{c['utterance']}`",
            f"  - {r.reason}",
            f"  - expected: `{r.expected}`",
            f"  - actual: `{r.actual}`",
        ]
    skipped = [r for r in results if r.status == "skip"]
    if skipped:
        lines += ["", "## Skipped", ""] + [f"- {r.id}: {r.reason}" for r in skipped]
    return "\n".join(lines) + "\n"
