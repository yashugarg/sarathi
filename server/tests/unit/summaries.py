"""Fake `summary_today()` providers shaped like what tickets 12, 14 and 15 will return."""

from datetime import date, datetime
from pathlib import Path

from sarathi.coordinator.registry import Agent
from sarathi.coordinator.summary import AgentSummary, Named, PriceSummary, SummaryContext
from sarathi.domain.briefing import Due, FollowUp
from sarathi.domain.prices import PricePoint, insight_facts, price_today, rank_mandis
from sarathi.gateway.results import IST
from sarathi.store.memory import memory_store
from sarathi.store.models import Farmer

NOW = datetime(2026, 12, 3, 6, 0, tzinfo=IST)
TODAY = date(2026, 12, 3)


def pt(iso: str, modal: int) -> PricePoint:
    return PricePoint(
        date=date.fromisoformat(iso),
        min_paise=(modal - 50) * 100,
        modal_paise=modal * 100,
        max_paise=(modal + 50) * 100,
    )


# Indore leads Dewas by 120 today; Indore is up 6% on the week and rose 120 on the day.
SERIES = {
    "indore": [pt("2026-11-26", 4575), pt("2026-12-02", 4730), pt("2026-12-03", 4850)],
    "dewas": [pt("2026-11-26", 4500), pt("2026-12-03", 4730)],
}
SOYBEAN = Named(id="soybean", names={"hi": "सोयाबीन", "en": "Soybean"})
INDORE = Named(id="indore", names={"hi": "इंदौर", "en": "Indore"})
DEWAS = Named(id="dewas", names={"hi": "देवास", "en": "Dewas"})


async def mandi_summary(ctx: SummaryContext) -> AgentSummary:
    ranking = rank_mandis({m: price_today(s, ctx.today) for m, s in SERIES.items()})
    return AgentSummary(
        price=PriceSummary(
            crop=SOYBEAN,
            mandis=[INDORE, DEWAS],
            ranking=ranking,
            insight=insight_facts(SERIES, ctx.today, 7),
        )
    )


async def hisaab_summary(ctx: SummaryContext) -> AgentSummary:
    return AgentSummary(
        dues=[Due(party_name="Ramu", amount_paise=240_000, direction="farmer_owes")]
    )


async def crop_summary(ctx: SummaryContext) -> AgentSummary:
    return AgentSummary(follow_ups=[FollowUp(kind="photo", plot_name="Plot 2")])


async def broken_summary(ctx: SummaryContext) -> AgentSummary:
    raise RuntimeError("agmarknet is down")


def fake_agents(*, hisaab=hisaab_summary) -> list[Agent]:
    here = Path(__file__).parent
    return [
        Agent("mandi", here, summary_today=mandi_summary),
        Agent("hisaab", here, summary_today=hisaab),
        Agent("crop", here, summary_today=crop_summary),
    ]


async def seeded_store():
    store = memory_store()
    await store.put_farmer(Farmer(id="demo_ramesh", name="रमेश", locale="hi", main_crop="soybean"))
    return store
