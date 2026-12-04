"""Price analytics over a Price series (HLD §10.2). Pure: time is passed in, money is paise.

Prices are integer paise per quintal. Percentages are rounded to one decimal, half away from
zero, using exact fractions so no float error leaks into a number the farmer hears (H-18).
"""

from collections.abc import Iterable, Mapping, Sequence
from datetime import date, timedelta
from fractions import Fraction
from typing import Literal, Protocol

from pydantic import BaseModel, ConfigDict, model_validator

Direction = Literal["up", "down", "flat"]
TrendDays = Literal[7, 30, 90]

# M-2 leaves "flat" undefined; a move under 1% is not worth calling a direction.
FLAT_BELOW_PCT = 1


class _Frozen(BaseModel):
    model_config = ConfigDict(frozen=True)


class PricePoint(_Frozen):
    date: date
    min_paise: int
    modal_paise: int
    max_paise: int

    @model_validator(mode="after")
    def _ordered(self) -> "PricePoint":
        # Agmarknet rows sometimes carry min 0; modal must be positive (it is a % base).
        if not (0 <= self.min_paise <= self.modal_paise <= self.max_paise and self.modal_paise > 0):
            raise ValueError("expected 0 <= min <= modal <= max and modal > 0")
        return self


class TodayPrice(_Frozen):
    date: date
    min_paise: int
    modal_paise: int
    max_paise: int
    stale: bool  # M-6: latest report is older than today; always say its date
    prev_date: date | None  # previous *reported* date, not necessarily the day before
    change_paise: int | None
    change_pct: float | None


class Trend(_Frozen):
    days: int
    direction: Direction
    pct_change: float
    start_date: date
    end_date: date
    high_paise: int
    high_date: date
    low_paise: int
    low_date: date


class RankedMandi(_Frozen):
    mandi_id: str
    price: TodayPrice
    # Best modal minus this modal. None when this mandi's latest price is older than the best's:
    # prices from different days are never compared (M-6).
    gap_paise: int | None


class SaleCheck(_Frozen):
    modal_paise: int
    vs_modal_paise: int  # rate minus that day's modal; negative = below
    relation: Literal["above", "below", "equal"]


class InsightFacts(_Frozen):
    days: int
    trend: Trend
    best_mandi_id: str
    best_price: TodayPrice
    runner_up_mandi_id: str | None
    runner_up_price: TodayPrice | None
    gap_paise: int | None


def _pct(delta: int, base: int) -> float:
    """delta/base as a percent, one decimal, half away from zero."""
    tenths = Fraction(delta * 1000, base)
    rounded = int(abs(tenths) + Fraction(1, 2)) * (1 if tenths >= 0 else -1)
    return rounded / 10


def _known(series: Sequence[PricePoint], today: date) -> list[PricePoint]:
    return sorted((p for p in series if p.date <= today), key=lambda p: p.date)


def price_today(series: Sequence[PricePoint], today: date) -> TodayPrice | None:
    points = _known(series, today)
    if not points:
        return None
    last = points[-1]
    prev = points[-2] if len(points) > 1 else None
    return TodayPrice(
        date=last.date,
        min_paise=last.min_paise,
        modal_paise=last.modal_paise,
        max_paise=last.max_paise,
        stale=last.date < today,
        prev_date=prev.date if prev else None,
        change_paise=last.modal_paise - prev.modal_paise if prev else None,
        change_pct=_pct(last.modal_paise - prev.modal_paise, prev.modal_paise) if prev else None,
    )


def trend(series: Sequence[PricePoint], today: date, days: TrendDays) -> Trend | None:
    start = today - timedelta(days=days)
    window = [p for p in _known(series, today) if p.date >= start]
    if len(window) < 2:
        return None
    first, last = window[0], window[-1]
    pct = _pct(last.modal_paise - first.modal_paise, first.modal_paise)
    # min/max pick the earliest date on ties because the window is date-ordered
    high = max(window, key=lambda p: p.modal_paise)
    low = min(window, key=lambda p: p.modal_paise)
    direction: Direction = "flat" if abs(pct) < FLAT_BELOW_PCT else ("up" if pct > 0 else "down")
    return Trend(
        days=days,
        direction=direction,
        pct_change=pct,
        start_date=first.date,
        end_date=last.date,
        high_paise=high.modal_paise,
        high_date=high.date,
        low_paise=low.modal_paise,
        low_date=low.date,
    )


def rank_mandis(prices: Mapping[str, TodayPrice | None]) -> list[RankedMandi]:
    """Only mandis at the latest reported date are ranked against each other (M-6).

    Those come first, best modal first, with a gap from the best. Mandis whose latest price is
    older follow, newest first, with `gap_paise=None`: a stale price is never ranked above, or
    compared with, a fresher one. Ties keep the caller's order (the farmer's own mandi order).
    """
    present = [(m, p) for m, p in prices.items() if p is not None]
    if not present:
        return []
    latest = max(p.date for _, p in present)
    fresh = sorted((x for x in present if x[1].date == latest), key=lambda x: -x[1].modal_paise)
    older = sorted(
        (x for x in present if x[1].date < latest),
        key=lambda x: (-x[1].date.toordinal(), -x[1].modal_paise),
    )
    best = fresh[0][1].modal_paise
    return [RankedMandi(mandi_id=m, price=p, gap_paise=best - p.modal_paise) for m, p in fresh] + [
        RankedMandi(mandi_id=m, price=p, gap_paise=None) for m, p in older
    ]


def check_sale(rate_paise: int, series: Sequence[PricePoint], on: date) -> SaleCheck | None:
    """H-21: compare a sale rate with that day's modal price; None if the mandi didn't report."""
    modal = next((p.modal_paise for p in series if p.date == on), None)
    if modal is None:
        return None
    diff = rate_paise - modal
    relation = "above" if diff > 0 else "below" if diff < 0 else "equal"
    return SaleCheck(modal_paise=modal, vs_modal_paise=diff, relation=relation)


def insight_facts(
    series_by_mandi: Mapping[str, Sequence[PricePoint]], today: date, days: TrendDays = 7
) -> InsightFacts | None:
    """Facts for the one-line insight: trend at the best mandi, and its lead over the next."""
    ranked = rank_mandis({m: price_today(s, today) for m, s in series_by_mandi.items()})
    if not ranked:
        return None
    best = ranked[0]
    best_trend = trend(series_by_mandi[best.mandi_id], today, days)
    if best_trend is None:
        return None
    # Same-day mandis only (M-6); a staler mandi is left out of the comparison.
    runner_up = ranked[1] if len(ranked) > 1 and ranked[1].gap_paise is not None else None
    return InsightFacts(
        days=days,
        trend=best_trend,
        best_mandi_id=best.mandi_id,
        best_price=best.price,
        runner_up_mandi_id=runner_up.mandi_id if runner_up else None,
        runner_up_price=runner_up.price if runner_up else None,
        gap_paise=runner_up.gap_paise if runner_up else None,
    )


class StoredPoint(Protocol):
    """What `pinned_points` reads; the store's PricePoint fits (domain can't import store)."""

    date: date
    min: int
    modal: int
    max: int
    variety: str | None


def pinned_points(points: Iterable[StoredPoint], pinned: str | None) -> list[PricePoint]:
    """The only points trend, change and ranking may use: the pinned variety's, by date.

    A Price series stores every variety (HLD §11); an unpinned series has no usable points.
    """
    if pinned is None:
        return []
    want = pinned.casefold()
    return [
        PricePoint(date=p.date, min_paise=p.min, modal_paise=p.modal, max_paise=p.max)
        for p in sorted(points, key=lambda p: p.date)
        if p.variety is not None and p.variety.casefold() == want
    ]
