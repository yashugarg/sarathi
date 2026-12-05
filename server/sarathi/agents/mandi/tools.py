"""Mandi Tools. Every number comes from domain/prices.py and domain/money.py (invariant 1)."""

from datetime import date, datetime, timedelta
from typing import Any, Literal

from pydantic import BaseModel, Field

from sarathi.coordinator.registry import ToolContext, ToolDef
from sarathi.coordinator.summary import AgentSummary, Named, PriceSummary, SummaryContext
from sarathi.domain.money import number_words, speak_amount
from sarathi.domain.prices import (
    PricePoint,
    RankedMandi,
    TodayPrice,
    TrendDays,
    insight_facts,
    pinned_points,
    price_today,
    rank_mandis,
    trend,
)
from sarathi.gateway.results import IST, Card, ToolResult
from sarathi.i18n import load_templates
from sarathi.store.models import Crop, Farmer, Mandi, PriceSeries
from sarathi.store.service import Store


class CropArgs(BaseModel):
    crop: str | None = Field(
        None, description="Crop id, e.g. soybean or wheat. Leave empty for the farmer's main crop."
    )


class PricesTodayArgs(CropArgs):
    mandi: str | None = Field(
        None,
        description="Mandi name or id as the farmer said it, e.g. Dewas. Empty: all their mandis.",
    )


class TrendArgs(CropArgs):
    mandi: str | None = Field(None, description="Mandi id. Empty: the farmer's first mandi.")
    days: Literal[7, 30, 90] = 30


def _t(ctx: ToolContext) -> dict[str, Any]:
    return load_templates(ctx.locale, "mandi")


def _error(ctx: ToolContext, key: str) -> ToolResult:
    return ToolResult({"error": key, "speak": _t(ctx)[key]})


def _named(item: Crop | Mandi) -> dict[str, Any]:
    return {"id": item.id, "names": item.names}


def _name(item: Crop | Mandi, locale: str) -> str:
    return item.names.get(locale) or item.names.get("hi") or item.id


def _date_text(ctx: ToolContext, d: date) -> str:
    b = load_templates(ctx.locale)
    return b["date"].format(day=d.day, month=b["months"][d.month - 1])


def _points(series: PriceSeries) -> list[PricePoint]:
    # Only the pinned variety's points: varieties are never mixed (HLD §11)
    return pinned_points(series.points, series.variety)


class _Prices:
    """The farmer's crop with each of their mandis' series, loaded once per Tool call."""

    def __init__(self, crop: Crop, mandis: dict[str, Mandi], series: dict[str, PriceSeries]):
        self.crop, self.mandis, self.series = crop, mandis, series

    @property
    def as_of(self) -> datetime | None:
        stamps = [s.fetched_at for s in self.series.values() if s.fetched_at]
        return max(stamps) if stamps else None

    def points(self, mandi_id: str) -> list[PricePoint]:
        return _points(self.series[mandi_id])

    def ranked(self, today: date) -> list[RankedMandi]:
        return rank_mandis({m: price_today(self.points(m), today) for m in self.series})


async def _load(store: Store, farmer: Farmer | None, crop_id: str | None) -> _Prices | str:
    """The loaded prices, or the i18n key of why there are none."""
    crop = await store.get_crop(crop_id or (farmer.main_crop if farmer else None) or "")
    if crop is None:
        return "unknown_crop"
    mandis: dict[str, Mandi] = {}
    series: dict[str, PriceSeries] = {}
    for mid in farmer.mandi_ids if farmer else []:
        mandi = await store.get_mandi(mid)
        if mandi is None:
            return "unknown_mandi"
        mandis[mid] = mandi
        s = await store.get_price_series(crop.id, mid)
        if s is not None and _points(s):
            series[mid] = s
    return _Prices(crop, mandis, series)


def _card_header(ctx: ToolContext, p: _Prices, speak: str) -> dict[str, Any]:
    # Firestore returns fetched_at in UTC; the protocol wants +05:30.
    return {
        "speak": speak,
        "as_of": (p.as_of or ctx.now).astimezone(IST).isoformat(timespec="seconds"),
        "source": "agmarknet",
        "crop": _named(p.crop),
    }


def _since(ctx: ToolContext, price: TodayPrice) -> str:
    t = _t(ctx)["since"]
    assert price.prev_date is not None
    if price.prev_date == price.date - timedelta(days=1):
        return t["yesterday"]
    return t["older"].format(date=_date_text(ctx, price.prev_date))


def _speak_today(ctx: ToolContext, p: _Prices, top: RankedMandi) -> str:
    t, price = _t(ctx), top.price
    values = {
        "crop": _name(p.crop, ctx.locale),
        "mandi": _name(p.mandis[top.mandi_id], ctx.locale),
        "price": speak_amount(price.modal_paise, ctx.locale),
    }
    if price.stale:  # M-6: an old price always carries its date
        line = t["today_stale"].format(**values, date=_date_text(ctx, price.date))
    else:
        line = t["today_fresh"].format(**values)
    if price.change_paise is None:
        return line
    direction = "up" if price.change_paise > 0 else "down" if price.change_paise < 0 else "flat"
    delta = speak_amount(abs(price.change_paise), ctx.locale)
    return f"{line} {t['change'][direction].format(since=_since(ctx, price), delta=delta)}"


def _no_prices(ctx: ToolContext, p: _Prices) -> ToolResult:
    speak = _t(ctx)["no_prices"].format(crop=_name(p.crop, ctx.locale))
    return ToolResult({"speak": speak, "numbers": []})


def _only_mandi(loaded: _Prices, query: str) -> bool:
    """Narrow to the named mandi (id or any localised name); False when none matches."""
    q = query.strip().casefold()
    for mid, m in loaded.mandis.items():
        if q == mid.casefold() or q in {n.casefold() for n in m.names.values()}:
            loaded.mandis = {mid: m}
            loaded.series = {k: v for k, v in loaded.series.items() if k == mid}
            return True
    return False


async def get_prices_today(ctx: ToolContext, args: PricesTodayArgs) -> ToolResult:
    loaded = await _load(ctx.store, await ctx.store.get_farmer(ctx.farmer_id), args.crop)
    if isinstance(loaded, str):
        return _error(ctx, loaded)
    if args.mandi and not _only_mandi(loaded, args.mandi):
        return _error(ctx, "unknown_mandi")
    ranked = loaded.ranked(ctx.today)
    if not ranked:
        return _no_prices(ctx, loaded)
    speak = _speak_today(ctx, loaded, ranked[0])
    rows = []
    for r in ranked:
        row: dict[str, Any] = {
            "mandi": _named(loaded.mandis[r.mandi_id]),
            "price_date": r.price.date.isoformat(),
            "modal_paise": r.price.modal_paise,
            "min_paise": r.price.min_paise,
            "max_paise": r.price.max_paise,
        }
        if r.price.change_paise is not None:
            row["prev_modal_paise"] = r.price.modal_paise - r.price.change_paise
            row["change_paise"] = r.price.change_paise
        rows.append(row)
    stale = ranked[0].price.stale  # follows the headline mandi, the one that is spoken
    card = Card("price_today", {**_card_header(ctx, loaded, speak), "stale": stale, "rows": rows})
    top = ranked[0].price
    numbers = [top.modal_paise] + ([abs(top.change_paise)] if top.change_paise is not None else [])
    return ToolResult({"speak": speak, "numbers": numbers, "stale": stale}, card)


async def compare_mandis(ctx: ToolContext, args: CropArgs) -> ToolResult:
    loaded = await _load(ctx.store, await ctx.store.get_farmer(ctx.farmer_id), args.crop)
    if isinstance(loaded, str):
        return _error(ctx, loaded)
    ranked = loaded.ranked(ctx.today)
    if not ranked:
        return _no_prices(ctx, loaded)
    t = _t(ctx)["compare"]
    # M-6: only mandis reporting the best's date are ranked against each other
    same_day = [r for r in ranked if r.gap_paise is not None]
    best = same_day[0]
    numbers: list[int] = []
    if len(same_day) < 2:
        speak = t["single"]
    else:
        second = same_day[1]
        names = {
            "best": _name(loaded.mandis[best.mandi_id], ctx.locale),
            "second": _name(loaded.mandis[second.mandi_id], ctx.locale),
        }
        gap = second.gap_paise or 0
        if gap == 0:
            speak = t["tie"].format(**names)
        else:
            speak = t["ahead_past" if best.price.stale else "ahead_now"].format(
                **names, gap=speak_amount(gap, ctx.locale), date=_date_text(ctx, best.price.date)
            )
            numbers = [gap]
    rows = [
        {
            "mandi": _named(loaded.mandis[r.mandi_id]),
            "modal_paise": r.price.modal_paise,
            "gap_paise": r.gap_paise,
            "best": r is best,
        }
        for r in same_day
    ]
    card = Card("mandi_compare", {**_card_header(ctx, loaded, speak), "rows": rows})
    return ToolResult({"speak": speak, "numbers": numbers}, card)


def _pct_text(ctx: ToolContext, pct: float) -> str:
    shown = f"{abs(pct):g}"
    whole = abs(pct) == int(abs(pct))
    words = number_words(int(abs(pct)), ctx.locale) if whole else shown
    return f"{words} {_t(ctx)['trend']['percent']} ({shown}%)"


async def get_price_trend(ctx: ToolContext, args: TrendArgs) -> ToolResult:
    loaded = await _load(ctx.store, await ctx.store.get_farmer(ctx.farmer_id), args.crop)
    if isinstance(loaded, str):
        return _error(ctx, loaded)
    mandi_id = args.mandi or next(iter(loaded.mandis), None)
    if mandi_id is None or mandi_id not in loaded.mandis:
        return _error(ctx, "unknown_mandi")
    days: TrendDays = args.days
    crop_name = _name(loaded.crop, ctx.locale)
    result = trend(loaded.points(mandi_id), ctx.today, days) if mandi_id in loaded.series else None
    if result is None:
        speak = _t(ctx)["no_trend"].format(crop=crop_name, days=days)
        return ToolResult({"speak": speak, "numbers": []})
    speak = _t(ctx)["trend"][result.direction].format(
        crop=crop_name,
        mandi=_name(loaded.mandis[mandi_id], ctx.locale),
        days=days,
        pct=_pct_text(ctx, result.pct_change),
    )
    points = [
        {"date": p.date.isoformat(), "modal_paise": p.modal_paise}
        for p in loaded.points(mandi_id)
        if result.start_date <= p.date <= ctx.today  # the baseline the % and low come from
    ]
    card = Card(
        "price_trend",
        {
            **_card_header(ctx, loaded, speak),
            "mandi": _named(loaded.mandis[mandi_id]),
            "window_days": days,
            "direction": result.direction,
            # a flat trend is under 1%: never show a rounded 1.0 beside "flat"
            "change_pct": 0.0 if result.direction == "flat" else result.pct_change,
            "high": {"paise": result.high_paise, "date": result.high_date.isoformat()},
            "low": {"paise": result.low_paise, "date": result.low_date.isoformat()},
            "points": points,
        },
    )
    return ToolResult({"speak": speak, "numbers": []}, card)


async def summary_today(ctx: SummaryContext) -> AgentSummary:
    """Roundup provider: the farmer's main crop across their mandis (HLD §13)."""
    loaded = await _load(ctx.store, ctx.farmer, None)
    if isinstance(loaded, str):
        return AgentSummary()
    by_mandi = {m: loaded.points(m) for m in loaded.series}
    return AgentSummary(
        price=PriceSummary(
            crop=Named(id=loaded.crop.id, names=loaded.crop.names),
            mandis=[Named(id=m.id, names=m.names) for m in loaded.mandis.values()],
            ranking=loaded.ranked(ctx.today),
            insight=insight_facts(by_mandi, ctx.today),
        )
    )


TOOLS = (
    ToolDef(
        "get_prices_today",
        "Today's mandi prices for a crop at the farmer's mandis (latest report, with its date).",
        PricesTodayArgs,
        get_prices_today,
    ),
    ToolDef(
        "compare_mandis",
        "Which of the farmer's mandis has the highest price today, and by how much.",
        CropArgs,
        compare_mandis,
    ),
    ToolDef(
        "get_price_trend",
        "Price trend over 7, 30 or 90 days at one mandi: direction, percent, high and low.",
        TrendArgs,
        get_price_trend,
    ),
)
