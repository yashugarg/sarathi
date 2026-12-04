"""Briefing and Insight text (HLD §13, AD-10): computed facts + locale -> template -> string.

No model is involved. Every number arrives already computed in prices.py or the ledger; this
module only picks words. Templates live in sarathi/i18n/<locale>/briefing.yaml; the caller loads
them with `sarathi.i18n.load_templates` and passes the mapping in, so domain/ does no I/O.
"""

from collections.abc import Mapping
from datetime import date
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict

from sarathi.domain.prices import InsightFacts, RankedMandi, TodayPrice

MAX_DUES = 2  # a spoken briefing stays short
MAX_FOLLOW_UPS = 2


class Due(BaseModel):
    model_config = ConfigDict(frozen=True)

    party_name: str
    amount_paise: int  # always positive; `direction` says who owes
    direction: Literal["farmer_owes", "owed_to_farmer"]


class FollowUp(BaseModel):
    model_config = ConfigDict(frozen=True)

    kind: Literal["photo"]
    plot_name: str


class BriefingFacts(BaseModel):
    """Names are already in the Session locale; the template picks only the wording."""

    model_config = ConfigDict(frozen=True)

    today: date
    farmer_name: str
    crop_name: str
    mandi_names: Mapping[str, str]
    ranking: list[RankedMandi]  # best first; empty when no mandi has any price
    insight: InsightFacts | None
    dues: list[Due]
    follow_ups: list[FollowUp]


def _rupees(paise: int) -> str:
    """Whole rupees, half up, with Indian grouping: 18500000 -> '1,85,000'."""
    digits = str((paise + 50) // 100)
    head, tail = digits[:-3], digits[-3:]
    groups = []
    while len(head) > 2:
        groups.insert(0, head[-2:])
        head = head[:-2]
    if head:
        groups.insert(0, head)
    return ",".join([*groups, tail])


def _round_half_up(x: float) -> int:
    return int(abs(x) + 0.5)


def _date_text(t: Mapping[str, Any], d: date) -> str:
    return t["date"].format(day=d.day, month=t["months"][d.month - 1])


def _day_text(t: Mapping[str, Any], d: date, today: date) -> str:
    age = (today - d).days
    if age == 0:
        return t["day"]["today"]
    if age == 1:
        return t["day"]["yesterday"]
    return t["day"]["older"].format(date=_date_text(t, d))


def _trend_clause(t: Mapping[str, Any], facts: InsightFacts, crop_name: str) -> str:
    return t["trend"][facts.trend.direction].format(
        crop=crop_name,
        period=t["period"][str(facts.days)],
        pct=_round_half_up(facts.trend.pct_change),
    )


def _compare_clause(
    t: Mapping[str, Any],
    facts: InsightFacts,
    mandi_names: Mapping[str, str],
    today: date,
) -> str:
    price: TodayPrice = facts.best_price
    tense = "now" if price.date == today else "past"
    day = _day_text(t, price.date, today)
    best = mandi_names[facts.best_mandi_id]
    c = t["compare"]
    if facts.runner_up_mandi_id is None:
        return c[f"single_{tense}"].format(day=day, best=best, price=_rupees(price.modal_paise))
    second = mandi_names[facts.runner_up_mandi_id]
    if facts.gap_paise == 0:
        return c[f"tie_{tense}"].format(day=day, best=best, second=second)
    return c[f"ahead_{tense}"].format(
        day=day, best=best, second=second, gap=_rupees(facts.gap_paise or 0)
    )


def render_insight(
    facts: InsightFacts,
    *,
    crop_name: str,
    mandi_names: Mapping[str, str],
    today: date,
    templates: Mapping[str, Any],
) -> str:
    """One line, e.g. "सोयाबीन एक हफ़्ते में 6% ऊपर, आज इंदौर देवास से ₹120 ज़्यादा" (M-2)."""
    t = templates
    return t["insight_line"].format(
        trend=_trend_clause(t, facts, crop_name),
        compare=_compare_clause(t, facts, mandi_names, today),
    )


def _price_sentence(t: Mapping[str, Any], facts: BriefingFacts) -> str:
    p = t["price"]
    if not facts.ranking:
        return p["missing"].format(crop=facts.crop_name)
    best = facts.ranking[0]
    values = {
        "crop": facts.crop_name,
        "mandi": facts.mandi_names[best.mandi_id],
        "price": _rupees(best.price.modal_paise),
    }
    age = (facts.today - best.price.date).days
    if age >= 2:  # M-6: older than yesterday is said plainly, with its date
        return p["older"].format(**values, date=_date_text(t, best.price.date))
    when = "today" if age == 0 else "yesterday"  # "कल का भाव"
    # "highest at X" only when another mandi reported the same day (M-6)
    same_day = len(facts.ranking) > 1 and facts.ranking[1].gap_paise is not None
    shape = "multi" if same_day else "single"
    return p[f"{when}_{shape}"].format(**values)


def render_briefing(
    facts: BriefingFacts, templates: Mapping[str, Any], *, greeting: bool = True
) -> str:
    """Parts with nothing to say (no insight, dues, follow-ups) are left out.

    `greeting=False` is the on-request Roundup (V-6): "good morning" is wrong at 3 pm.
    """
    t = templates
    parts = [_price_sentence(t, facts)]
    if greeting:
        parts.insert(0, t["greeting"].format(name=facts.farmer_name))
    if facts.insight is not None:
        trend = _trend_clause(t, facts.insight, facts.crop_name)
        parts.append(t["sentence"].format(text=trend))
    parts += [
        t["due"][d.direction].format(party=d.party_name, amount=_rupees(d.amount_paise))
        for d in facts.dues[:MAX_DUES]
    ]
    parts += [
        t["follow_up"][f.kind].format(plot=f.plot_name) for f in facts.follow_ups[:MAX_FOLLOW_UPS]
    ]
    return " ".join(parts)
