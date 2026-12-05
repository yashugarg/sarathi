"""Turning what the model heard into Draft fields: party resolution, amounts, Sale check.

The model supplies rupees and names; paise, quantities x rates and the Modal-price difference
are computed here (invariants 1 and 5).
"""

import datetime as dt
from dataclasses import dataclass, field
from datetime import date
from decimal import ROUND_HALF_UP, Decimal
from typing import Any, Literal

from pydantic import BaseModel

from sarathi.agents.hisaab.parties import find_party
from sarathi.coordinator.registry import ToolContext
from sarathi.domain.ledger import Entry, EntryKind, Party, validate_draft
from sarathi.store.models import Draft

# Mirrors protocol/cards.schema.json entry kinds the farmer can say by voice.
DraftKind = Literal[
    "labour_payment",
    "labour_advance",
    "input_purchase",
    "udhaar_repayment",
    "sale",
    "other_expense",
    "other_income",
]
PLACEHOLDER_KIND = EntryKind.OTHER_EXPENSE  # Draft.kind is required; "kind" in `missing` blocks it
_PROBLEM_FIELD = {
    "amount_not_positive": "amount_paise",
    "amount_too_large": "amount_paise",
    "date_out_of_window": "date",
}


class DraftInput(BaseModel):
    """What the model may say about an entry. Every field is optional; amend sends only changes."""

    kind: DraftKind | None = None
    party: str | None = None  # the name as spoken
    party_id: str | None = None  # when a clarify choice or earlier result gave an id
    amount_rupees: float | None = None
    date: dt.date | None = None
    category: str | None = None  # input purchase: fertiliser, seed, diesel ...
    credit: bool | None = None  # input purchase on udhaar
    crop: str | None = None  # crop id, e.g. soybean
    qty: float | None = None  # quintals
    rate_rupees: float | None = None  # per quintal
    mandi_id: str | None = None


def paise(rupees: float) -> int:
    return int((Decimal(str(rupees)) * 100).to_integral_value(ROUND_HALF_UP))


@dataclass
class Applied:
    kind: EntryKind | None
    fields: dict[str, Any]
    missing: list[str]
    problems: list[str] = field(default_factory=list)
    party_status: Literal["found", "ambiguous", "none"] | None = None  # None: no party in play
    party_query: str = ""
    candidates: dict[str, str] = field(default_factory=dict)  # id -> name when ambiguous


async def _resolve_party(ctx: ToolContext, inp: DraftInput, f: dict, parties: list[Party]):
    if inp.party_id:
        p = next((p for p in parties if p.id == inp.party_id), None)
        return ("found", [p]) if p else ("none", [])
    if inp.party:
        m = find_party(inp.party, parties)
        return m.status, list(m.parties)
    return None, []


async def apply(
    ctx: ToolContext, current_kind: EntryKind | None, fields: dict, inp: DraftInput
) -> Applied:
    f = dict(fields)
    kind = EntryKind(inp.kind) if inp.kind else current_kind
    parties = await ctx.store.list_parties(ctx.farmer_id)

    status, found = await _resolve_party(ctx, inp, f, parties)
    candidates: dict[str, str] = {}
    if status == "found":
        p = found[0]
        f |= {"party_id": p.id, "party_name": p.name, "party_kind": p.kind.value}
        f.pop("party_candidates", None)
    elif status in ("ambiguous", "none"):
        for k in ("party_id", "party_name", "party_kind"):
            f.pop(k, None)
        candidates = {p.id: p.name for p in found}
        f["party_candidates"] = list(candidates)

    if inp.amount_rupees is not None:
        f["amount_paise"] = paise(inp.amount_rupees)
    if inp.rate_rupees is not None:
        f["rate_paise"] = paise(inp.rate_rupees)
    if inp.qty is not None:
        f["qty"] = str(Decimal(str(inp.qty)))
    for name in ("category", "credit", "mandi_id"):
        if getattr(inp, name) is not None:
            f[name] = getattr(inp, name)
    if inp.crop:
        f["crop"] = inp.crop
        crop = await ctx.store.get_crop(inp.crop)
        f["crop_name"] = crop.names.get(ctx.locale) or crop.names.get("hi") if crop else inp.crop
    f["date"] = (inp.date or date.fromisoformat(f.get("date") or ctx.today.isoformat())).isoformat()

    if kind == EntryKind.SALE:
        await _sale_fields(
            ctx,
            f,
            explicit_amount=inp.amount_rupees is not None,
            explicit_rate=inp.rate_rupees is not None,
        )

    def check() -> Any:
        d = date.fromisoformat(f["date"]) if f.get("date") else None
        return validate_draft(kind or PLACEHOLDER_KIND, {**f, "date": d}, ctx.today)

    problems = check().problems
    for code in problems:  # an implausible value is dropped and asked for again
        f.pop(_PROBLEM_FIELD[code], None)
    missing = check().missing
    if kind is None:
        missing.insert(0, "kind")
    if status in ("ambiguous", "none") and "party_id" not in missing:
        missing.append("party_id")
    return Applied(
        kind,
        f,
        list(dict.fromkeys(missing)),
        problems,
        status,
        inp.party or "",
        candidates,
    )


async def _sale_fields(
    ctx: ToolContext, f: dict, *, explicit_amount: bool, explicit_rate: bool
) -> None:
    """Keep amount = qty x rate. Whichever was not said is derived, and re-derived on each amend."""
    f.setdefault("unit", "quintal")
    qty = Decimal(f["qty"]) if f.get("qty") else None
    if explicit_amount and explicit_rate:
        f.pop("derived", None)
    elif explicit_amount:
        f["derived"] = "rate"
    elif explicit_rate:
        f["derived"] = "amount"
    derived = f.get("derived")
    if qty and derived == "rate" and f.get("amount_paise"):
        f["rate_paise"] = int((Decimal(f["amount_paise"]) / qty).to_integral_value(ROUND_HALF_UP))
    elif qty and derived == "amount" and f.get("rate_paise"):
        f["amount_paise"] = int((qty * f["rate_paise"]).to_integral_value(ROUND_HALF_UP))
    elif qty and not derived and f.get("rate_paise") and not f.get("amount_paise"):
        f["derived"] = "amount"
        f["amount_paise"] = int((qty * f["rate_paise"]).to_integral_value(ROUND_HALF_UP))
    elif qty and not derived and f.get("amount_paise") and not f.get("rate_paise"):
        f["derived"] = "rate"
        f["rate_paise"] = int((Decimal(f["amount_paise"]) / qty).to_integral_value(ROUND_HALF_UP))
    f.pop("vs_modal_paise", None)
    modal = await modal_price(ctx, f.get("crop"), f.get("mandi_id"), date.fromisoformat(f["date"]))
    if modal is not None and f.get("rate_paise") is not None:
        f["vs_modal_paise"] = f["rate_paise"] - modal  # H-21


async def modal_price(
    ctx: ToolContext, crop: str | None, mandi_id: str | None, day: date
) -> int | None:
    """That day's Modal price at the Mandi, or None when no price is known for the day."""
    if not crop:
        return None
    if mandi_id is None:
        farmer = await ctx.store.get_farmer(ctx.farmer_id)
        mandi_id = farmer.mandi_ids[0] if farmer and farmer.mandi_ids else None
    if mandi_id is None:
        return None
    today = await ctx.store.get_prices_today(crop)
    if today and (p := today.by_mandi.get(mandi_id)) and p.date == day:
        return p.modal
    series = await ctx.store.get_price_series(crop, mandi_id)
    for point in series.points if series else []:
        if point.date == day:
            return point.modal
    return None


def to_draft(ctx: ToolContext, draft_id: str, a: Applied, base: Draft | None = None) -> Draft:
    kind = a.kind or PLACEHOLDER_KIND
    if base is None:
        return Draft(
            id=draft_id, farmer_id=ctx.farmer_id, kind=kind, fields=a.fields, missing=a.missing
        )
    return base.model_copy(
        update={
            "kind": kind,
            "fields": a.fields,
            "missing": a.missing,
            "card_version": base.card_version + 1,  # a new version resets consent (HLD §9.2)
            "spoken_ok_at": None,
            "confirm_utterance": None,
        }
    )


def entry_party_name(entry: Entry, parties: dict[str, Party]) -> str | None:
    p = parties.get(entry.party_id) if entry.party_id else None
    return p.name if p else None
