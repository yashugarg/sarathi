"""Worker Terms and attendance Drafts (H-19, H-20): earnings are previewed from stored Terms.

Both build a Draft the farmer confirms through the usual gate; nothing is written here.
"""

import datetime as dt
import uuid
from decimal import Decimal
from typing import Literal

from pydantic import BaseModel, Field

from sarathi.agents.hisaab import cards
from sarathi.agents.hisaab.drafts import paise
from sarathi.agents.hisaab.parties import find_party
from sarathi.coordinator.registry import ToolContext
from sarathi.domain.ledger import DATE_WINDOW_DAYS, EntryKind, Party, PartyKind, validate_draft
from sarathi.domain.workers import Attendance, TermsKind, daily_earned, piece_earned
from sarathi.gateway.results import Card, ToolResult
from sarathi.gateway.strings import text
from sarathi.store.models import Draft

_YEARLY_TERM_DAYS = 364  # start date + 364 days = last day of a year-long term


class WorkerArgs(BaseModel):
    name: str = Field(description="The name as spoken; in Hindi sessions write it in Devanagari.")
    terms_kind: Literal["yearly", "daily", "per_unit"] | None = None
    amount_rupees: float | None = None  # yearly: the agreed total; daily / per_unit: the rate
    unit: str | None = None  # per_unit: kg, quintal ...
    start_date: dt.date | None = None


class PieceItem(BaseModel):
    name: str
    qty: float
    unit: str | None = None  # default: the unit in the worker's Terms
    rate_rupees: float | None = None  # default: the rate in the worker's Terms


class AttendanceArgs(BaseModel):
    """Names as spoken. Calling again for the same day adds to the open attendance Draft."""

    date: dt.date | None = None
    present: list[str] = Field(default_factory=list)
    half_day: list[str] = Field(default_factory=list)
    leave: list[str] = Field(default_factory=list)
    piece_work: list[PieceItem] = Field(default_factory=list)


def _result(ctx: ToolContext, d: Draft, replaces: str | None) -> ToolResult:
    card = cards.confirm_card(ctx, d, replaces=replaces)
    return ToolResult(
        {
            "draft_id": d.id,
            "card_version": d.card_version,
            "status": "needs_info" if d.missing else "ready",
            "missing": d.missing,
            "speak": card.payload["speak"],
            "numbers": cards.draft_numbers(d),
        },
        card,
    )


def _no_party(ctx: ToolContext, name: str, candidates: list[Party]) -> ToolResult:
    if candidates:
        speak = text(
            "worker_ambiguous",
            ctx.locale,
            names=text("or_join", ctx.locale).join(p.name for p in candidates),
        )
        status = "ambiguous_party"
    else:
        speak = text("ask_party_unknown", ctx.locale, name=name)
        status = "party_not_found"
    return ToolResult({"status": status, "speak": speak, "numbers": []})


async def _open_draft_of(ctx: ToolContext, pick) -> Draft | None:
    drafts = [d for d in await ctx.store.open_drafts(ctx.farmer_id, ctx.now) if pick(d)]
    return drafts[-1] if drafts else None


async def _put(
    ctx: ToolContext, fields: dict, missing: list[str], kind: EntryKind, base: Draft | None
):
    if base is None:
        d = Draft(id=uuid.uuid4().hex[:12], farmer_id=ctx.farmer_id, kind=kind)
    else:
        d = base.model_copy(
            update={
                "card_version": base.card_version + 1,
                "spoken_ok_at": None,
                "confirm_utterance": None,
            }  # fmt: skip
        )
    d = d.model_copy(update={"fields": fields, "missing": missing})
    return await ctx.store.put_draft(d, ctx.now)


# --- worker with Terms ---


async def hisaab_draft_worker(ctx: ToolContext, args: WorkerArgs) -> ToolResult:
    parties = await ctx.store.list_parties(ctx.farmer_id)
    m = find_party(args.name, parties)
    if m.status == "ambiguous":
        return _no_party(ctx, args.name, list(m.parties))
    known = m.party if m.status == "found" and m.party.kind == PartyKind.LABOURER else None

    base = await _open_draft_of(
        ctx,
        lambda d: (
            d.kind == EntryKind.WORKER_TERMS
            and (known is None or d.fields.get("party_id") == known.id)
            and (known is not None or d.fields.get("party_name") == args.name)
        ),
    )
    f = dict(base.fields) if base else {}
    if known:
        f |= {"party_id": known.id, "party_name": known.name}
    elif not base:
        f |= {"party_id": f"w_{uuid.uuid4().hex[:8]}", "party_name": args.name}

    if args.terms_kind:
        f["terms_kind"] = args.terms_kind
    if args.unit:
        f["unit"] = args.unit
    start = args.start_date or dt.date.fromisoformat(f.get("start_date") or ctx.today.isoformat())
    f["start_date"] = start.isoformat()
    f["date"] = ctx.today.isoformat()  # the Entry is dated when it is recorded
    if args.amount_rupees is not None:
        key = "amount_paise" if f.get("terms_kind") == "yearly" else "rate_paise"
        f[key] = paise(args.amount_rupees)
    if f.get("terms_kind") == "yearly":
        f["end_date"] = (start + dt.timedelta(days=_YEARLY_TERM_DAYS)).isoformat()
        f.pop("rate_paise", None)
    elif f.get("terms_kind"):
        f.pop("amount_paise", None)
        f.pop("end_date", None)

    check = validate_draft(
        EntryKind.WORKER_TERMS, {**f, "date": ctx.today, "start_date": start}, ctx.today
    )
    if check.problems:  # an implausible amount is dropped and asked again
        f.pop("amount_paise", None)
        f.pop("rate_paise", None)
    missing = check.missing
    if f.get("terms_kind") == "per_unit" and not f.get("unit"):
        missing.append("unit")
    d = await _put(ctx, f, list(dict.fromkeys(missing)), EntryKind.WORKER_TERMS, base)
    return _result(ctx, d, cards.confirm_id(d.id) if base else None)


# --- attendance ---


def _line(party: Party, attendance: Attendance) -> dict:
    earned = 0
    if party.terms and party.terms.kind == TermsKind.DAILY:
        earned = daily_earned(party.terms.rate_paise or 0, [attendance])
    return {
        "party_id": party.id,
        "party_name": party.name,
        "kind": EntryKind.WORK_DAY.value,
        "attendance": attendance.value,
        "amount_paise": earned,
    }


def _piece_line(party: Party, item: PieceItem) -> dict:
    terms = party.terms
    rate = paise(item.rate_rupees) if item.rate_rupees else (terms.rate_paise if terms else None)
    unit = item.unit or (terms.unit if terms else None)
    qty = Decimal(str(item.qty))
    line = {
        "party_id": party.id,
        "party_name": party.name,
        "kind": EntryKind.PIECE_WORK.value,
        "qty": str(qty),
        "unit": unit,
        "rate_paise": rate,
        "amount_paise": piece_earned(rate, qty) if rate else 0,
    }
    return line


async def hisaab_draft_attendance(ctx: ToolContext, args: AttendanceArgs) -> ToolResult:
    parties = await ctx.store.list_parties(ctx.farmer_id)

    def resolve(name: str) -> Party | ToolResult:
        by_id = next((p for p in parties if p.id == name), None)
        if by_id:
            return by_id
        m = find_party(name, parties)
        if m.status == "found":
            return m.party
        return _no_party(ctx, name, list(m.parties))

    new: list[dict] = []
    groups = (
        [(n, _line, Attendance.PRESENT) for n in args.present]
        + [(n, _line, Attendance.HALF) for n in args.half_day]
        + [(n, _line, Attendance.LEAVE) for n in args.leave]
        + [(i.name, _piece_line, i) for i in args.piece_work]
    )
    for name, build, arg in groups:
        p = resolve(name)
        if isinstance(p, ToolResult):
            return p  # nothing is saved until every name is understood
        if build is _piece_line and not (p.terms and p.terms.kind == TermsKind.PER_UNIT):
            # only per-unit Terms earn from Piece work: never read back an uncredited earning
            speak = text("piece_no_terms", ctx.locale, party=p.name)
            return ToolResult({"status": "no_piece_terms", "speak": speak, "numbers": []})
        new.append(build(p, arg))

    base = await _open_draft_of(ctx, lambda d: bool(d.fields.get("lines")))
    day = args.date or dt.date.fromisoformat(
        (base.fields["date"] if base else None) or ctx.today.isoformat()
    )
    if base and base.fields["date"] != day.isoformat():
        base = None  # another day's attendance is a new Draft
    kept = list(base.fields["lines"]) if base else []
    for ln in new:  # a worker's line for the same kind of record is replaced, never doubled
        kept = [k for k in kept if (k["party_id"], k["kind"]) != (ln["party_id"], ln["kind"])]
        kept.append(ln)

    missing: list[str] = []
    if not kept:
        missing.append("lines")
    if any(ln["kind"] == EntryKind.PIECE_WORK.value and not ln["rate_paise"] for ln in kept):
        missing.append("rate_paise")
    if any(ln["kind"] == EntryKind.PIECE_WORK.value and not ln["unit"] for ln in kept):
        missing.append("unit")
    if day > ctx.today or day < ctx.today - dt.timedelta(days=DATE_WINDOW_DAYS):
        missing.append("date")
    d = await _put(ctx, {"date": day.isoformat(), "lines": kept}, missing, EntryKind.WORK_DAY, base)
    return _result(ctx, d, cards.confirm_id(d.id) if base else None)


# --- saved Cards ---


def worker_saved(ctx: ToolContext, entry, draft: Draft) -> tuple[Card, dict]:
    name = draft.fields["party_name"]
    speak = text("saved_worker", ctx.locale, party=name)
    payload = {
        "speak": speak,
        "as_of": ctx.now.isoformat(timespec="seconds"),
        "source": "ledger",
        "entry_id": entry.id,
        "kind": entry.kind.value,
        "amount_paise": entry.amount_paise,
        "date": entry.date.isoformat(),
        "undo_until": (ctx.now + cards.UNDO_WINDOW).isoformat(timespec="seconds"),
        "party_name": name,
    }
    card = Card("entry_saved", payload, cards.saved_id(entry.id), cards.confirm_id(draft.id))
    return card, {"entry_id": entry.id, "speak": speak, "numbers": [entry.amount_paise]}


async def attendance_saved(ctx: ToolContext, entry, draft: Draft) -> tuple[Card, dict]:
    """The farmer hears each earning Worker's new Balance."""
    lines = draft.fields["lines"]
    total = sum(ln["amount_paise"] for ln in lines)
    speak = text("saved_attendance", ctx.locale)
    numbers = [total] if total else []
    for ln in lines:
        if not ln["amount_paise"]:
            continue
        bal = await ctx.store.get_balance(ctx.farmer_id, ln["party_id"])
        balance = bal.balance_paise if bal else 0
        speak += " " + cards.balance_sentence(ctx, ln["party_name"], balance)
        numbers.append(abs(balance))
    kind = EntryKind.WORK_DAY if any(ln["kind"] == "work_day" for ln in lines) else entry.kind
    payload = {
        "speak": speak,
        "as_of": ctx.now.isoformat(timespec="seconds"),
        "source": "ledger",
        "entry_id": entry.id,
        "kind": kind.value,
        "amount_paise": total,
        "date": entry.date.isoformat(),
        "undo_until": (ctx.now + cards.UNDO_WINDOW).isoformat(timespec="seconds"),
    }
    card = Card("entry_saved", payload, cards.saved_id(entry.id), cards.confirm_id(draft.id))
    return card, {"entry_id": entry.id, "speak": speak, "numbers": numbers}
