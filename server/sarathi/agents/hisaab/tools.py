"""Hisaab Tools and tap actions: draft -> confirm -> undo, party lookup, Balance (H-1..H-6, H-9).

Core operations take a `ToolContext` so the voice Tools, the Card taps and the REST routes
share one implementation.
"""

import uuid
from typing import Any

from pydantic import BaseModel

from sarathi.agents.hisaab import cards, workers
from sarathi.agents.hisaab.drafts import Applied, DraftInput, apply, to_draft
from sarathi.agents.hisaab.parties import find_party
from sarathi.coordinator.registry import ToolContext
from sarathi.domain.ledger import EntryKind, EntryStatus, PartyKind
from sarathi.domain.money import speak_amount
from sarathi.gateway.results import Card, ToolResult
from sarathi.gateway.strings import text
from sarathi.store.models import Draft, DraftStatus


class DraftArgs(DraftInput):
    pass


class AmendArgs(DraftInput):
    draft_id: str | None = None  # default: the latest open Draft


class DraftRef(BaseModel):
    draft_id: str | None = None


class UndoArgs(BaseModel):
    entry_id: str = "last"


class PartyArgs(BaseModel):
    name: str


class BalanceArgs(BaseModel):
    party: str | None = None
    party_id: str | None = None


# --- helpers ---


async def _open_draft(ctx: ToolContext, draft_id: str | None) -> Draft | None:
    if draft_id:
        d = await ctx.store.get_draft(ctx.farmer_id, draft_id)
        return d if d and d.status == DraftStatus.OPEN else None
    shown = ctx.gate.current_draft_id  # never guess among several open Drafts
    d = await ctx.store.get_draft(ctx.farmer_id, shown) if shown else None
    return d if d and d.status == DraftStatus.OPEN else None


def _refusal(ctx: ToolContext, status: str, key: str) -> ToolResult:
    return ToolResult({"status": status, "speak": text(key, ctx.locale), "numbers": []})


def _draft_result(
    ctx: ToolContext, d: Draft, a: Applied, replaces: str | None, *, was_clarify: bool = False
) -> ToolResult:
    if a.party_status == "ambiguous":
        card = cards.clarify_card(ctx, d, a.candidates)
        speak = card.payload["speak"]
        status = "ambiguous_party"
    else:
        card = cards.confirm_card(
            ctx, d, replaces=cards.clarify_id(d.id) if was_clarify else replaces
        )
        status = "needs_info" if d.missing else "ready"
        speak = card.payload["speak"]
        if a.party_status == "none":
            status = "party_not_found"
            speak = text("ask_party_unknown", ctx.locale, name=a.party_query)
        problems = [text(f"problem_{p}", ctx.locale) for p in a.problems]
        speak = " ".join([*problems, speak])
    return ToolResult(
        {
            "draft_id": d.id,
            "card_version": d.card_version,
            "status": status,
            "missing": d.missing,
            "speak": speak,
            "numbers": cards.draft_numbers(d),
        },
        card,
    )


# --- Tools ---


def _focus_clarify(ctx: ToolContext, d: Draft, result: ToolResult) -> ToolResult:
    # A clarify Card is not a confirm Card, so the coordinator does not present it; the next
    # unnamed amend must still reach this Draft.
    if result.card is not None and result.card.card_type == "clarify":
        ctx.gate.focus(d.id)
    return result


async def hisaab_draft(ctx: ToolContext, args: DraftArgs) -> ToolResult:
    a = await apply(ctx, None, {}, args)
    d = to_draft(ctx, uuid.uuid4().hex[:12], a)
    d = await ctx.store.put_draft(d, ctx.now)
    return _focus_clarify(ctx, d, _draft_result(ctx, d, a, None))


async def hisaab_amend(ctx: ToolContext, args: AmendArgs) -> ToolResult:
    d = await _open_draft(ctx, args.draft_id)
    if d is None:
        return _refusal(ctx, "not_open", "draft_not_open")
    if d.fields.get("lines") or d.kind == EntryKind.WORKER_TERMS:
        return _refusal(ctx, "use_draft_tool", "attendance_amend")  # these have their own Tools
    was_clarify = bool(d.fields.get("party_candidates"))
    current = None if "kind" in d.missing else d.kind
    a = await apply(ctx, current, d.fields, args)
    d = await ctx.store.put_draft(to_draft(ctx, d.id, a, d), ctx.now)
    result = _draft_result(ctx, d, a, cards.confirm_id(d.id), was_clarify=was_clarify)
    return _focus_clarify(ctx, d, result)


async def _saved(ctx: ToolContext, entry, draft_id: str | None) -> ToolResult:
    party = await ctx.store.get_party(ctx.farmer_id, entry.party_id) if entry.party_id else None
    balance = None
    if party and (
        entry.kind in cards.BALANCE_KINDS
        or (entry.kind == EntryKind.INPUT_PURCHASE and entry.credit)
    ):
        bal = await ctx.store.get_balance(ctx.farmer_id, party.id)
        balance = bal.balance_paise if bal else 0
    card, for_model = cards.saved_card(ctx, entry, party.name if party else None, balance, draft_id)
    return ToolResult(for_model, card)


async def confirm_draft(
    ctx: ToolContext, draft_id: str | None, *, via: str, card_version: int | None = None
) -> ToolResult:
    if via == "voice":
        d = await _open_draft(ctx, draft_id)
        draft_id = d.id if d else draft_id  # a confirmed Draft is no longer open: keep the id
    if not draft_id:
        return _refusal(ctx, "not_found", "draft_not_found")
    result = await ctx.gate.commit(draft_id, via=via, card_version=card_version)  # type: ignore[arg-type]
    if result.entry is None:
        reason = result.decision.reason
        return ToolResult(
            {"status": reason, "speak": result.decision.speak(ctx.locale), "numbers": []}
        )
    draft = await ctx.store.get_draft(ctx.farmer_id, draft_id)
    if draft and draft.fields.get("lines"):
        card, for_model = await workers.attendance_saved(ctx, result.entry, draft)
        return ToolResult(for_model, card)
    if draft and draft.kind == EntryKind.WORKER_TERMS:
        card, for_model = workers.worker_saved(ctx, result.entry, draft)
        return ToolResult(for_model, card)
    return await _saved(ctx, result.entry, draft_id)


async def hisaab_confirm(ctx: ToolContext, args: DraftRef) -> ToolResult:
    return await confirm_draft(ctx, args.draft_id, via="voice")


async def cancel_draft(ctx: ToolContext, draft_id: str | None) -> ToolResult:
    d = await _open_draft(ctx, draft_id)
    if d is None:
        return _refusal(ctx, "not_open", "draft_not_open")
    await ctx.store.put_draft(d.model_copy(update={"status": DraftStatus.CANCELLED}), ctx.now)
    speak = text("cancelled", ctx.locale)
    payload = {
        "speak": speak,
        "as_of": ctx.now.isoformat(timespec="seconds"),
        "source": "ledger",
        "draft_id": d.id,
    }
    card = Card("entry_cancelled", payload, f"card-cancel-{d.id}", cards.confirm_id(d.id))
    return ToolResult({"status": "cancelled", "speak": speak, "numbers": []}, card)


async def hisaab_cancel(ctx: ToolContext, args: DraftRef) -> ToolResult:
    return await cancel_draft(ctx, args.draft_id)


async def _last_entry_id(ctx: ToolContext) -> str | None:
    """The newest saved Entry, voided or not: a second "last" must not reach further back."""
    for item in await ctx.store.list_feed(ctx.farmer_id, limit=50):
        if item.kind == "entry_saved":
            return item.params["entry_id"]
    return None


async def undo_entry(ctx: ToolContext, entry_id: str) -> ToolResult:
    if entry_id == "last":
        entry_id = await _last_entry_id(ctx) or ""
    entry = await ctx.store.get_entry(ctx.farmer_id, entry_id) if entry_id else None
    if entry is None:
        return _refusal(ctx, "not_found", "undo_none")
    if entry.status == EntryStatus.VOIDED:
        return _refusal(ctx, "already_voided", "already_voided")
    voided = await ctx.store.void_entry_group(ctx.farmer_id, entry.id, ctx.now)
    if not voided:
        return _refusal(ctx, "already_voided", "already_voided")
    total = sum(e.amount_paise for e in voided)  # only what this call removed
    group_id = entry.id.split("-")[0]  # attendance lines are `<id>-<n>`; the Card is the first's
    party = await ctx.store.get_party(ctx.farmer_id, entry.party_id) if entry.party_id else None
    speak = text("voided", ctx.locale, amount=speak_amount(total, ctx.locale))
    numbers = [total]
    payload: dict[str, Any] = {
        "as_of": ctx.now.isoformat(timespec="seconds"),
        "source": "ledger",
        "entry_id": group_id,
        "kind": entry.kind.value,
        "amount_paise": total,
    }
    if party and len(voided) == 1:
        payload["party_name"] = party.name
        if entry.kind in cards.BALANCE_KINDS:
            bal = await ctx.store.get_balance(ctx.farmer_id, party.id)
            balance = bal.balance_paise if bal else 0
            speak += " " + cards.balance_sentence(ctx, party.name, balance)
            numbers.append(abs(balance))
    payload["speak"] = speak
    card = Card("entry_voided", payload, f"card-void-{group_id}", cards.saved_id(group_id))
    return ToolResult(
        {"status": "voided", "entry_id": group_id, "speak": speak, "numbers": numbers}, card
    )


async def hisaab_undo(ctx: ToolContext, args: UndoArgs) -> ToolResult:
    return await undo_entry(ctx, args.entry_id)


async def find_party_tool(ctx: ToolContext, args: PartyArgs) -> ToolResult:
    parties = await ctx.store.list_parties(ctx.farmer_id)
    m = find_party(args.name, parties)
    if m.status == "found":
        p = m.parties[0]
        return ToolResult(
            {"status": "found", "party_id": p.id, "name": p.name, "kind": p.kind.value,
             "speak": p.name, "numbers": []}
        )  # fmt: skip
    if m.status == "none":
        return ToolResult(
            {"status": "none", "speak": text("ask_party_unknown", ctx.locale, name=args.name),
             "numbers": []}
        )  # fmt: skip
    names = {p.id: p.name for p in m.parties}
    speak = text(
        "ask_party_choice", ctx.locale, names=text("or_join", ctx.locale).join(names.values())
    )
    payload = {
        "speak": speak,
        "as_of": ctx.now.isoformat(timespec="seconds"),
        "source": "ledger",
        "field": "party",
        "options": [{"value": i, "label": n} for i, n in names.items()],
    }
    card = Card("clarify", payload, f"card-clarify-find-{'-'.join(names)}")
    return ToolResult(
        {"status": "ambiguous", "options": names, "speak": speak, "numbers": []}, card
    )


async def get_balance(ctx: ToolContext, args: BalanceArgs) -> ToolResult:
    parties = await ctx.store.list_parties(ctx.farmer_id)
    if args.party_id:
        party = next((p for p in parties if p.id == args.party_id), None)
    else:
        m = find_party(args.party or "", parties)
        if m.status == "ambiguous":
            return await find_party_tool(ctx, PartyArgs(name=args.party or ""))
        party = m.party
    if party is None:
        return _refusal(ctx, "not_found", "party_not_found")
    bal = await ctx.store.get_balance(ctx.farmer_id, party.id)
    earned, paid, balance = (
        (bal.earned_paise, bal.paid_paise, bal.balance_paise) if bal else (0, 0, 0)
    )
    if party.kind == PartyKind.DEALER:
        terms_kind = "udhaar"
    else:
        terms_kind = (
            party.terms.kind.value if party.terms else "daily"
        )  # no Terms yet: nothing earned
    speak = cards.balance_sentence(ctx, party.name, balance)
    payload: dict[str, Any] = {
        "speak": speak,
        "as_of": ctx.now.isoformat(timespec="seconds"),
        "source": "ledger",
        "party_id": party.id,
        "party_name": party.name,
        "terms_kind": terms_kind,
        "earned_paise": earned,
        "paid_paise": paid,
        "balance_paise": balance,
    }
    numbers = [abs(balance)]
    if party.terms and party.terms.amount_paise is not None:
        payload["agreed_paise"] = party.terms.amount_paise
    card = Card("balance", payload, f"card-balance-{party.id}")
    return ToolResult(
        {"status": "ok", "balance_paise": balance, "speak": speak, "numbers": numbers}, card
    )


# --- tap path (Cards) ---


async def tap_confirm(ctx: ToolContext, payload: dict, msg: Any) -> ToolResult:
    return await confirm_draft(ctx, payload["draft_id"], via="tap", card_version=msg.card_version)


async def tap_cancel(ctx: ToolContext, payload: dict, msg: Any) -> ToolResult:
    return await cancel_draft(ctx, payload["draft_id"])


async def tap_undo(ctx: ToolContext, payload: dict, msg: Any) -> ToolResult:
    return await undo_entry(ctx, payload["entry_id"])


async def tap_choose(ctx: ToolContext, payload: dict, msg: Any) -> ToolResult:
    """A tap on a clarify option: resolve the Draft that is waiting for this party."""
    party_id = msg.value
    waiting = [
        d
        for d in await ctx.store.open_drafts(ctx.farmer_id, ctx.now)
        if party_id in d.fields.get("party_candidates", [])
    ]
    if not waiting:
        party = await ctx.store.get_party(ctx.farmer_id, party_id)
        name = party.name if party else party_id
        return ToolResult(
            {"speak": text("party_chosen", ctx.locale, name=name), "numbers": []},
            context_update=f"party chosen: {name} (party_id={party_id})",
        )
    d = waiting[-1]
    return await hisaab_amend(ctx, AmendArgs(draft_id=d.id, party_id=party_id))
