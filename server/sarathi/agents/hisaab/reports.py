"""Read-only Hisaab queries: Season and month totals, entry list, Roundup dues (H-7, H-9, H-22).

Every figure is read from the stored projections that `domain.ledger.project` wrote.
"""

import datetime as dt
from typing import Literal

from pydantic import BaseModel, Field

from sarathi.agents.hisaab import cards
from sarathi.agents.hisaab.parties import find_party
from sarathi.agents.hisaab.tools import PartyArgs, find_party_tool
from sarathi.coordinator.registry import ToolContext
from sarathi.coordinator.summary import AgentSummary, SummaryContext
from sarathi.domain.briefing import Due
from sarathi.domain.ledger import EntryKind, EntryStatus, MonthTotals, SeasonSummary
from sarathi.domain.money import speak_amount
from sarathi.gateway.results import Card, ToolResult
from sarathi.gateway.strings import text

DEFAULT_SEASON = "current"
TOP_DUES = 3


class TotalsArgs(BaseModel):
    scope: Literal["season", "month"] = "season"
    month: str | None = Field(None, pattern=r"^\d{4}-\d{2}$")  # YYYY-MM; default this month
    category: str | None = None  # labour, seed, fertiliser, spray, diesel ...
    season_id: str | None = None  # default: the current Season


class ListArgs(BaseModel):
    party: str | None = None
    kind: EntryKind | None = None
    since: dt.date | None = None
    limit: int = Field(10, ge=1, le=50)


def _base(ctx: ToolContext, speak: str) -> dict:
    return {"speak": speak, "as_of": ctx.now.isoformat(timespec="seconds"), "source": "ledger"}


def _say(ctx: ToolContext, paise: int) -> str:
    return speak_amount(paise, ctx.locale)


async def get_totals(ctx: ToolContext, args: TotalsArgs) -> ToolResult:
    farmer = await ctx.store.get_farmer(ctx.farmer_id)
    season_id = args.season_id or (farmer.current_season_id if farmer else None) or DEFAULT_SEASON
    summary = await ctx.store.get_summary(ctx.farmer_id, season_id) or SeasonSummary()
    if args.scope == "month":
        return _month(ctx, summary, args)
    return _season(ctx, summary, season_id, args.category)


def _season(ctx: ToolContext, s: SeasonSummary, season_id: str, category: str | None) -> ToolResult:
    key = "season_profit" if s.profit_paise >= 0 else "season_loss"
    speak = text(
        key,
        ctx.locale,
        sales=_say(ctx, s.sales_paise),
        costs=_say(ctx, s.costs_paise),
        profit=_say(ctx, abs(s.profit_paise)),
    )
    numbers = [s.sales_paise, s.costs_paise, abs(s.profit_paise)]
    if category:
        speak, numbers = _category_speak(ctx, s.costs_by_category, category, speak, numbers)
    elif s.costs_by_category:
        top, amount = max(s.costs_by_category.items(), key=lambda kv: kv[1])
        speak += " " + text(
            "biggest_cost",
            ctx.locale,
            category=cards.category_name(ctx, top),
            amount=_say(ctx, amount),
        )
        numbers.append(amount)
    payload = {
        **_base(ctx, speak),
        "season_id": season_id,
        "sales_paise": s.sales_paise,
        "costs_paise": s.costs_paise,
        "profit_paise": s.profit_paise,
        "costs_by_category": s.costs_by_category,
        "dues_to_pay_paise": s.dues_to_pay_paise,
        "dues_to_receive_paise": s.dues_to_receive_paise,
    }
    card = Card("season_summary", payload, f"card-season-{season_id}")
    return ToolResult({"status": "ok", "speak": speak, "numbers": numbers}, card)


def _month(ctx: ToolContext, s: SeasonSummary, args: TotalsArgs) -> ToolResult:
    month = args.month or ctx.today.strftime("%Y-%m")
    m = s.by_month.get(month, MonthTotals())
    year, num = (int(x) for x in month.split("-"))
    speak = text(
        "month_summary",
        ctx.locale,
        month=f"{cards.month_name(ctx, num)} {year}",
        sales=_say(ctx, m.sales_paise),
        costs=_say(ctx, m.costs_paise),
    )
    numbers = [m.sales_paise, m.costs_paise]
    if args.category:
        speak, numbers = _category_speak(ctx, m.costs_by_category, args.category, speak, numbers)
    payload = {
        **_base(ctx, speak),
        "month": month,
        "sales_paise": m.sales_paise,
        "costs_paise": m.costs_paise,
        "costs_by_category": m.costs_by_category,
    }
    card = Card("month_totals", payload, f"card-month-{month}")
    return ToolResult({"status": "ok", "speak": speak, "numbers": numbers}, card)


def _category_speak(
    ctx: ToolContext, by_category: dict[str, int], category: str, speak: str, numbers: list[int]
) -> tuple[str, list[int]]:
    """The asked category leads; the rest of the totals follow."""
    amount = by_category.get(category, 0)
    name = cards.category_name(ctx, category)
    if amount:
        lead = text("category_cost", ctx.locale, category=name, amount=_say(ctx, amount))
        return f"{lead} {speak}", [amount, *numbers]
    return text("category_cost_none", ctx.locale, category=name) + " " + speak, numbers


async def list_entries(ctx: ToolContext, args: ListArgs) -> ToolResult:
    parties = await ctx.store.list_parties(ctx.farmer_id)
    names = {p.id: p.name for p in parties}
    party_id = None
    if args.party:
        m = find_party(args.party, parties)
        if m.status == "ambiguous":
            return await find_party_tool(ctx, PartyArgs(name=args.party))
        if m.status == "none":
            return ToolResult(
                {"status": "not_found", "speak": text("party_not_found", ctx.locale), "numbers": []}
            )
        party_id = m.party.id
    entries = [
        e
        for e in await ctx.store.list_entries(ctx.farmer_id)
        if e.status == EntryStatus.ACTIVE
        and (party_id is None or e.party_id == party_id)
        and (args.kind is None or e.kind == args.kind)
        and (args.since is None or e.date >= args.since)
    ]
    entries.sort(key=lambda e: e.date, reverse=True)
    shown = entries[: args.limit]
    if not shown:
        speak = text("entry_list_none", ctx.locale)
    else:
        items = [_item(ctx, e, names) for e in shown]
        speak = text("entry_list_intro", ctx.locale, count=len(shown), items=", ".join(items))
    rows = []
    for e in shown:
        row = {
            "entry_id": e.id,
            "kind": e.kind.value,
            "amount_paise": e.amount_paise,
            "date": e.date.isoformat(),
            "status": e.status.value,
        }
        if e.party_id in names:
            row["party_name"] = names[e.party_id]
        rows.append(row)
    card = Card(
        "entry_list", {**_base(ctx, speak), "entries": rows}, f"card-entries-{ctx.now:%H%M%S}"
    )
    numbers = [e.amount_paise for e in shown if e.amount_paise]
    return ToolResult({"status": "ok", "speak": speak, "numbers": numbers}, card)


def _item(ctx: ToolContext, e, names: dict[str, str]) -> str:
    kind = text(f"kind_{e.kind.value}", ctx.locale)
    if e.party_id in names:
        return text(
            "entry_list_item_party", ctx.locale, kind=kind, party=names[e.party_id],
            amount=_say(ctx, e.amount_paise),
        )  # fmt: skip
    return text("entry_list_item", ctx.locale, kind=kind, amount=_say(ctx, e.amount_paise))


async def summary_today(ctx: SummaryContext) -> AgentSummary:
    """Largest Balances first, in either direction (Roundup, Briefing)."""
    dues = []
    for p in await ctx.store.list_parties(ctx.farmer.id):
        bal = await ctx.store.get_balance(ctx.farmer.id, p.id)
        if bal and bal.balance_paise:
            direction = "farmer_owes" if bal.balance_paise > 0 else "owed_to_farmer"
            dues.append(
                Due(party_name=p.name, amount_paise=abs(bal.balance_paise), direction=direction)
            )
    dues.sort(key=lambda d: d.amount_paise, reverse=True)
    return AgentSummary(dues=dues[:TOP_DUES])
