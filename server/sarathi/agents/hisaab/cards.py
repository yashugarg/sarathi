"""Hisaab Cards and the spoken read-back, built only from stored Draft/Entry values (AD-8)."""

from datetime import date, timedelta
from decimal import Decimal

from sarathi.coordinator.registry import ToolContext
from sarathi.domain.ledger import Entry, EntryKind, PartyKind
from sarathi.domain.money import speak_amount
from sarathi.gateway.results import Card
from sarathi.gateway.strings import text
from sarathi.store.models import Draft

UNDO_WINDOW = timedelta(seconds=10)  # H-3

# Entry kinds whose party has a running Balance worth reading out after saving
BALANCE_KINDS = {EntryKind.LABOUR_PAYMENT, EntryKind.LABOUR_ADVANCE, EntryKind.UDHAAR_REPAYMENT}


def confirm_id(draft_id: str) -> str:
    return f"card-draft-{draft_id}"


def clarify_id(draft_id: str) -> str:
    return f"card-clarify-{draft_id}"


def saved_id(entry_id: str) -> str:
    return f"card-entry-{entry_id}"


def _base(ctx: ToolContext, speak: str) -> dict:
    return {"speak": speak, "as_of": ctx.now.isoformat(timespec="seconds"), "source": "ledger"}


def _when(ctx: ToolContext, d: date) -> str:
    if d == ctx.today:
        return text("when_today", ctx.locale)
    return text("when_date", ctx.locale, day=d.day, month=d.month, year=d.year)


def ask(ctx: ToolContext, d: Draft) -> str:
    """One short question for the first missing field (V-5)."""
    field = d.missing[0]
    if field == "kind":
        suffix = {PartyKind.LABOURER.value: "_labourer", PartyKind.DEALER.value: "_dealer"}
        return text("ask_kind" + suffix.get(d.fields.get("party_kind"), ""), ctx.locale)
    return text(f"ask_{field}", ctx.locale)


def readback(ctx: ToolContext, d: Draft) -> str:
    f = d.fields
    key = f"readback_{d.kind.value}"
    if d.kind == EntryKind.INPUT_PURCHASE and f.get("credit"):
        key += "_credit"
    try:
        template = text(key, ctx.locale, **_params(ctx, d))
    except KeyError:
        template = text("readback_other", ctx.locale, **_params(ctx, d))
    return template


def _params(ctx: ToolContext, d: Draft) -> dict:
    f, loc = d.fields, ctx.locale
    return {
        "party": f.get("party_name", ""),
        "amount": speak_amount(f["amount_paise"], loc),
        "when": _when(ctx, date.fromisoformat(f["date"])),
        "category": f.get("category", ""),
        "crop": f.get("crop_name") or f.get("crop", ""),
        "qty": f.get("qty", ""),
        "rate": speak_amount(f["rate_paise"], loc) if f.get("rate_paise") else "",
    }


def draft_speak(ctx: ToolContext, d: Draft) -> str:
    return ask(ctx, d) if d.missing else readback(ctx, d)


def draft_numbers(d: Draft) -> list[int]:
    return [v for k in ("amount_paise", "rate_paise") if (v := d.fields.get(k)) is not None]


def confirm_card(ctx: ToolContext, d: Draft, replaces: str | None = None) -> Card:
    f = d.fields
    line: dict = {"amount_paise": f.get("amount_paise", 0)}
    for src, dst in (("party_name", "party_name"), ("category", "category"), ("unit", "unit"),
                     ("rate_paise", "rate_paise"), ("crop_name", "crop")):  # fmt: skip
        if f.get(src) is not None:
            line[dst] = f[src]
    if "crop_name" not in f and f.get("crop"):
        line["crop"] = f["crop"]
    if f.get("qty") is not None:
        line["qty"] = float(Decimal(str(f["qty"])))
    payload = {
        **_base(ctx, draft_speak(ctx, d)),
        "draft_id": d.id,
        "card_version": d.card_version,
        "kind": d.kind.value,
        "date": f.get("date") or ctx.today.isoformat(),
        "total_paise": f.get("amount_paise", 0),
        "missing": list(d.missing),
        "lines": [line],
    }
    return Card("entry_confirm", payload, card_id=confirm_id(d.id), replaces=replaces)


def clarify_card(ctx: ToolContext, d: Draft, names: dict[str, str]) -> Card:
    speak = text(
        "ask_party_choice", ctx.locale, names=text("or_join", ctx.locale).join(names.values())
    )
    payload = {
        **_base(ctx, speak),
        "field": "party",
        "options": [{"value": pid, "label": name} for pid, name in names.items()],
    }
    replaces = confirm_id(d.id) if d.card_version > 1 else None
    return Card("clarify", payload, card_id=clarify_id(d.id), replaces=replaces)


def draft_card(ctx: ToolContext, d: Draft) -> Card | None:
    """Rebuilds the Card of an open Draft after a reconnect (HLD §7.2)."""
    return confirm_card(ctx, d)


def balance_sentence(ctx: ToolContext, party: str, balance_paise: int) -> str:
    key = (
        "balance_zero"
        if balance_paise == 0
        else ("balance_owed" if balance_paise > 0 else "balance_advance")
    )
    return text(key, ctx.locale, party=party, amount=speak_amount(abs(balance_paise), ctx.locale))


def saved_card(
    ctx: ToolContext,
    entry: Entry,
    party_name: str | None,
    balance_paise: int | None,
    draft_id: str | None = None,
) -> tuple[Card, dict]:
    """The `entry_saved` Card plus the `for_model` carrying its spoken text and numbers."""
    speak = text("saved", ctx.locale, amount=speak_amount(entry.amount_paise, ctx.locale))
    numbers = [entry.amount_paise]
    payload = {
        "entry_id": entry.id,
        "kind": entry.kind.value,
        "amount_paise": entry.amount_paise,
        "date": entry.date.isoformat(),
        "undo_until": (ctx.now + UNDO_WINDOW).isoformat(timespec="seconds"),
    }
    if party_name:
        payload["party_name"] = party_name
    if balance_paise is not None and party_name:
        payload["balance_paise"] = balance_paise
        speak += " " + balance_sentence(ctx, party_name, balance_paise)
        numbers.append(abs(balance_paise))
    if entry.vs_modal_paise is not None:
        payload["vs_modal_paise"] = entry.vs_modal_paise
        key = "vs_modal_above" if entry.vs_modal_paise >= 0 else "vs_modal_below"
        speak += " " + text(
            key, ctx.locale, amount=speak_amount(abs(entry.vs_modal_paise), ctx.locale)
        )
        numbers.append(abs(entry.vs_modal_paise))
    replaces = confirm_id(draft_id) if draft_id else None  # the saved Card takes the Draft's slot
    card = Card("entry_saved", {**_base(ctx, speak), **payload}, saved_id(entry.id), replaces)
    return card, {"entry_id": entry.id, "speak": speak, "numbers": numbers}
