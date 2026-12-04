"""get_daily_roundup through the Tool registry, against fake summary_today providers (V-6)."""

import json
from pathlib import Path

import jsonschema

from sarathi.coordinator.gate import ConfirmGate
from sarathi.coordinator.registry import Agent, ToolContext, ToolRegistry
from sarathi.coordinator.roundup import agent as roundup_agent
from sarathi.coordinator.summary import AgentSummary, PriceSummary
from sarathi.domain.prices import price_today, rank_mandis
from tests.unit.summaries import (
    INDORE,
    NOW,
    SOYBEAN,
    broken_summary,
    fake_agents,
    pt,
    seeded_store,
)

# Party and plot names are English in the fakes; the sentence shape is what is under test.
ROUNDUP_HI = (
    "सोयाबीन का भाव ₹4,850, इंदौर सबसे ऊपर। सोयाबीन एक हफ़्ते में 6% ऊपर। "
    "Ramu को ₹2,400 देना बाक़ी है। Plot 2 की फ़ोटो भेजनी है।"
)


async def call(agents, locale="hi"):
    store = await seeded_store()
    registry = ToolRegistry([*agents, roundup_agent(lambda: agents)])
    gate = ConfirmGate(store, "demo_ramesh", locale, lambda: NOW)
    ctx = ToolContext("demo_ramesh", "s1", locale, NOW, store, gate)

    async def late(_):
        raise AssertionError("a read has no late result")

    return await registry.call(ctx, "get_daily_roundup", {}, late)


async def test_merges_three_summaries_into_one_card():
    result = await call(fake_agents())
    assert result.for_model["speak"] == ROUNDUP_HI
    assert result.for_model["numbers"] == [485000, 12000, 240000]
    card = result.card
    assert card.card_type == "roundup"
    p = card.payload
    assert p["speak"] == ROUNDUP_HI
    assert p["as_of"] == "2026-12-03T06:00:00+05:30"
    assert p["price"]["modal_paise"] == 485000
    assert p["price"]["change_paise"] == 12000
    assert p["price"]["best_mandi"]["id"] == "indore"
    assert p["dues"] == [{"party_name": "Ramu", "balance_paise": 240000}]
    assert p["todos"] == [{"code": "send_plot_photo", "params": {"plot": "Plot 2"}}]


async def test_one_agent_failing_still_yields_the_other_two_plus_a_notice():
    result = await call(fake_agents(hisaab=broken_summary))
    assert result.for_model["speak"] == (
        "सोयाबीन का भाव ₹4,850, इंदौर सबसे ऊपर। सोयाबीन एक हफ़्ते में 6% ऊपर। "
        "Plot 2 की फ़ोटो भेजनी है। हिसाब की जानकारी अभी नहीं मिली।"
    )
    assert result.card.payload["dues"] == []
    assert result.card.payload["price"]["modal_paise"] == 485000


async def test_english_roundup_has_no_greeting():
    result = await call(fake_agents(), locale="en")
    assert result.for_model["speak"] == (
        "Soybean is ₹4,850, highest at Indore. Soybean up 6% in a week. "
        "You owe Ramu ₹2,400. Photo pending for Plot 2."
    )


async def test_no_providers_still_gives_a_card_without_price():
    result = await call([])
    assert result.card.payload["dues"] == [] and "price" not in result.card.payload


async def first_report(ctx):
    series = {"indore": [pt("2026-12-03", 4850)]}
    ranking = rank_mandis({m: price_today(x, ctx.today) for m, x in series.items()})
    return AgentSummary(price=PriceSummary(crop=SOYBEAN, mandis=[INDORE], ranking=ranking))


async def test_price_change_is_left_out_when_there_is_no_earlier_report():
    result = await call([Agent("mandi", Path(__file__), summary_today=first_report)])
    assert result.card.payload["price"] == {
        "crop": SOYBEAN.model_dump(),
        "best_mandi": INDORE.model_dump(),
        "modal_paise": 485000,
    }


async def test_roundup_card_validates_against_the_protocol_schema():
    schema = json.loads((Path(__file__).parents[4] / "protocol/cards.schema.json").read_text())
    for agents in (fake_agents(), [Agent("mandi", Path(__file__), summary_today=first_report)], []):
        card = (await call(agents)).card
        jsonschema.validate(card.payload, {"$ref": "#/$defs/roundup", "$defs": schema["$defs"]})
