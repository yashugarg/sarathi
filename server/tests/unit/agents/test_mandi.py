"""Mandi Tools through the registry, with the in-memory store and hand-written price series.

Rupee literals are hand-worked (PRD §8: soybean at Indore up Rs120 on yesterday); the store holds
paise.
"""

import json
from datetime import UTC, date, datetime
from pathlib import Path

import pytest
from jsonschema import Draft202012Validator
from referencing import Registry, Resource

from sarathi.agents.mandi import AGENT
from sarathi.coordinator.registry import ToolContext, ToolRegistry
from sarathi.coordinator.roundup import agent as roundup_agent
from sarathi.coordinator.summary import SummaryContext
from sarathi.gateway.results import IST
from sarathi.store.memory import memory_store
from sarathi.store.models import Crop, Farmer, Mandi, PricePoint, PriceSeries

NOW = datetime(2026, 11, 20, 6, 30, tzinfo=IST)
SCHEMA = json.loads(
    (Path(__file__).resolve().parents[4] / "protocol/cards.schema.json").read_text()
)


def card_errors(card) -> list[str]:
    reg = Registry().with_resource(SCHEMA["$id"], Resource.from_contents(SCHEMA))
    schema = {"$ref": f"{SCHEMA['$id']}#/$defs/{card.card_type}"}
    return [e.message for e in Draft202012Validator(schema, registry=reg).iter_errors(card.payload)]


def pp(iso: str, modal: int, variety: str | None = "Yellow") -> PricePoint:
    return PricePoint(
        date=date.fromisoformat(iso),
        min=(modal - 100) * 100,
        modal=modal * 100,
        max=(modal + 80) * 100,
        variety=variety,
    )


def series(
    mandi: str, *pts: PricePoint, crop="soybean", variety: str | None = "Yellow"
) -> PriceSeries:
    return PriceSeries(
        crop_id=crop,
        mandi_id=mandi,
        variety=variety,
        points=list(pts),
        last_date=pts[-1].date,
        fetched_at=datetime(2026, 11, 20, 6, 0, tzinfo=IST),
    )


async def make_store(*all_series: PriceSeries):
    store = memory_store()
    await store.put_farmer(
        Farmer(id="f1", name="रमेश", main_crop="soybean", mandi_ids=["indore", "dewas"])
    )
    await store.put_crop(
        Crop(id="soybean", names={"hi": "सोयाबीन", "en": "Soybean"}, agmarknet_commodity="Soyabean")
    )
    await store.put_crop(Crop(id="wheat", names={"hi": "गेहूँ"}, agmarknet_commodity="Wheat"))
    for mid, hi, en in (("indore", "इंदौर", "Indore"), ("dewas", "देवास", "Dewas")):
        await store.put_mandi(
            Mandi(id=mid, names={"hi": hi, "en": en}, district=en, state="MP", agmarknet_market=en)
        )
    for s in all_series:
        await store.put_price_series(s)
    return store


async def call(store, tool: str, args: dict | None = None, locale="hi", now=NOW):
    ctx = ToolContext("f1", "s1", locale, now, store, None)  # type: ignore[arg-type]

    async def late(_):
        raise AssertionError("read Tools never answer late")

    return await ToolRegistry([AGENT]).call(ctx, tool, args or {}, late)


INDORE = series("indore", pp("2026-11-19", 4730), pp("2026-11-20", 4850))
DEWAS = series("dewas", pp("2026-11-19", 4700), pp("2026-11-20", 4730))


async def test_prices_today_card_and_speak():
    r = await call(await make_store(INDORE, DEWAS), "get_prices_today", {"crop": "soybean"})

    assert r.for_model["speak"] == (
        "सोयाबीन आज इंदौर में चार हज़ार आठ सौ पचास रुपये (₹4,850) क्विंटल है। "
        "कल से एक सौ बीस रुपये (₹120) ज़्यादा।"
    )
    assert r.for_model["numbers"] == [485000, 12000]
    assert r.card.card_type == "price_today" and card_errors(r.card) == []
    p = r.card.payload
    assert p["stale"] is False and p["as_of"] == "2026-11-20T06:00:00+05:30"
    assert [(x["mandi"]["id"], x["modal_paise"], x.get("change_paise")) for x in p["rows"]] == [
        ("indore", 485000, 12000),
        ("dewas", 473000, 3000),
    ]
    assert p["rows"][0]["prev_modal_paise"] == 473000


async def test_prices_today_defaults_to_farmers_main_crop_and_english_locale():
    r = await call(await make_store(INDORE, DEWAS), "get_prices_today", locale="en")
    assert r.for_model["speak"].startswith("Soybean is four thousand eight hundred fifty rupees")
    assert "Up one hundred twenty rupees (₹120) from yesterday." in r.for_model["speak"]


async def test_stale_price_says_its_date_and_never_claims_today():
    old = series("indore", pp("2026-11-16", 4700), pp("2026-11-18", 4800))
    r = await call(await make_store(old), "get_prices_today")

    assert r.for_model["speak"].startswith("सोयाबीन का 18 नवंबर का भाव इंदौर में")
    assert "16 नवंबर से एक सौ रुपये (₹100) ज़्यादा।" in r.for_model["speak"]
    assert r.for_model["stale"] is True and r.card.payload["stale"] is True
    assert card_errors(r.card) == []


async def test_compare_mandis_ranks_with_gap():
    r = await call(await make_store(INDORE, DEWAS), "compare_mandis")

    assert r.for_model["speak"] == ("इंदौर सबसे ऊपर है, देवास से एक सौ बीस रुपये (₹120) ज़्यादा।")
    assert r.card.card_type == "mandi_compare" and card_errors(r.card) == []
    assert [(x["mandi"]["id"], x["gap_paise"], x["best"]) for x in r.card.payload["rows"]] == [
        ("indore", 0, True),
        ("dewas", 12000, False),
    ]


async def test_compare_never_ranks_a_mandi_that_reported_on_another_day_M6():
    dewas_old = series("dewas", pp("2026-11-17", 5000), pp("2026-11-18", 5200))
    r = await call(await make_store(INDORE, dewas_old), "compare_mandis")

    assert r.for_model["speak"] == "तुलना के लिए दूसरी मंडी का उसी दिन का भाव नहीं मिला।"
    assert [x["mandi"]["id"] for x in r.card.payload["rows"]] == ["indore"]
    assert card_errors(r.card) == []


async def test_compare_equal_prices_is_a_tie():
    same = series("dewas", pp("2026-11-19", 4730), pp("2026-11-20", 4850))
    r = await call(await make_store(INDORE, same), "compare_mandis")
    assert r.for_model["speak"] == "इंदौर और देवास का भाव बराबर है।"


@pytest.mark.parametrize("days", [7, 30, 90])
async def test_trend_windows(days):
    pts = [
        pp("2026-08-25", 5000),
        pp("2026-10-25", 4000),
        pp("2026-11-14", 4700),
        pp("2026-11-20", 4850),
    ]
    r = await call(await make_store(series("indore", *pts)), "get_price_trend", {"days": days})
    # 7d: 4700->4850 = 3.2%; 30d: 4000->4850 = 21.3%; 90d: 5000->4850 = -3%
    expected = {7: ("up", "3.2"), 30: ("up", "21.3"), 90: ("down", "3")}[days]
    assert r.card.payload["direction"] == expected[0]
    assert f"{expected[1]}%" in r.for_model["speak"]
    assert r.card.payload["window_days"] == days
    assert card_errors(r.card) == []


async def test_trend_card_high_low_and_points():
    pts = [pp("2026-10-25", 4000), pp("2026-11-05", 4900), pp("2026-11-20", 4850)]
    r = await call(await make_store(series("indore", *pts)), "get_price_trend", {"days": 30})

    p = r.card.payload
    assert p["mandi"]["id"] == "indore"
    assert p["high"] == {"paise": 490000, "date": "2026-11-05"}
    assert p["low"] == {"paise": 400000, "date": "2026-10-25"}
    assert [x["modal_paise"] for x in p["points"]] == [400000, 490000, 485000]


async def test_trend_card_chart_starts_at_the_baseline_the_percent_uses():
    # 7 days back is 11-13; the nearest price within slack is 11-11 (Rs4000): 4000 -> 4400 = 10%
    pts = [pp("2026-11-11", 4000), pp("2026-11-18", 4200), pp("2026-11-20", 4400)]
    r = await call(await make_store(series("indore", *pts)), "get_price_trend", {"days": 7})

    assert "दस प्रतिशत (10%)" in r.for_model["speak"]
    p = r.card.payload
    assert p["low"] == {"paise": 400000, "date": "2026-11-11"}
    assert [x["date"] for x in p["points"]] == ["2026-11-11", "2026-11-18", "2026-11-20"]
    assert card_errors(r.card) == []


async def test_flat_trend_card_does_not_show_a_nonzero_change_pct():
    # 4850 -> 4896 is +0.95%: flat, which would round to 1.0 beside "flat"
    pts = [pp("2026-11-13", 4850), pp("2026-11-20", 4896)]
    r = await call(await make_store(series("indore", *pts)), "get_price_trend", {"days": 7})

    assert r.card.payload["direction"] == "flat" and r.card.payload["change_pct"] == 0.0


async def test_trend_with_one_price_says_so_and_has_no_card():
    r = await call(await make_store(series("indore", pp("2026-11-20", 4850))), "get_price_trend")
    assert r.card is None
    assert r.for_model["speak"] == "सोयाबीन का 30 दिन का रुझान बताने लायक भाव नहीं मिला।"


async def test_no_prices_and_unknown_crop_are_short_messages_without_a_card():
    store = await make_store()
    none = await call(store, "get_prices_today")
    assert none.card is None and none.for_model["speak"] == "सोयाबीन का भाव अभी नहीं मिला।"
    bad = await call(store, "compare_mandis", {"crop": "tulsi"})
    assert bad.card is None and bad.for_model["error"] == "unknown_crop"


async def test_two_varieties_on_one_date_never_mix():
    # Pinned Yellow went 4730 -> 4850; a Black lot at 9000 on the same dates must not count
    mixed = series(
        "indore",
        pp("2026-11-13", 4730),  # a week back, so the 7-day trend has a real baseline
        pp("2026-11-13", 9000, "Black"),
        pp("2026-11-20", 4850),
        pp("2026-11-20", 9500, "Black"),
    )
    r = await call(await make_store(mixed), "get_prices_today")
    row = r.card.payload["rows"][0]
    assert (row["modal_paise"], row["change_paise"]) == (485000, 12000)
    t = await call(await make_store(mixed), "get_price_trend", {"days": 7})
    assert t.card.payload["high"]["paise"] == 485000
    assert [x["modal_paise"] for x in t.card.payload["points"]] == [473000, 485000]


async def test_unpinned_series_is_skipped():
    unpinned = series("indore", pp("2026-11-20", 4850), variety=None)
    r = await call(await make_store(unpinned, DEWAS), "get_prices_today")
    assert [x["mandi"]["id"] for x in r.card.payload["rows"]] == ["dewas"]


async def test_roundup_with_the_real_mandi_agent_is_a_schema_valid_card():
    store = await make_store(INDORE, DEWAS)
    ctx = ToolContext("f1", "s1", "hi", NOW, store, None)  # type: ignore[arg-type]

    async def late(_):
        raise AssertionError

    reg = ToolRegistry([AGENT, roundup_agent(lambda: [AGENT])])
    r = await reg.call(ctx, "get_daily_roundup", {}, late)

    assert r.card.card_type == "roundup" and card_errors(r.card) == []
    assert r.card.payload["price"] == {
        "crop": {"id": "soybean", "names": {"hi": "सोयाबीन", "en": "Soybean"}},
        "best_mandi": {"id": "indore", "names": {"hi": "इंदौर", "en": "Indore"}},
        "modal_paise": 485000,
        "change_paise": 12000,
    }


async def test_prices_today_for_a_named_mandi_speaks_only_that_mandi():
    r = await call(
        await make_store(INDORE, DEWAS), "get_prices_today", {"crop": "soybean", "mandi": "Dewas"}
    )

    assert r.for_model["numbers"] == [473000, 3000]  # Dewas Rs4,730, up Rs30 on yesterday
    assert "देवास" in r.for_model["speak"] and "इंदौर" not in r.for_model["speak"]
    assert [x["mandi"]["id"] for x in r.card.payload["rows"]] == ["dewas"]


async def test_prices_today_mandi_matches_hindi_names_too():
    r = await call(
        await make_store(INDORE, DEWAS), "get_prices_today", {"crop": "soybean", "mandi": "देवास"}
    )
    assert [x["mandi"]["id"] for x in r.card.payload["rows"]] == ["dewas"]


async def test_prices_today_unknown_mandi_says_so_instead_of_guessing():
    r = await call(await make_store(INDORE, DEWAS), "get_prices_today", {"mandi": "Ujjain"})
    assert r.for_model == {"error": "unknown_mandi", "speak": "यह आपकी मंडियों में नहीं है"}


async def test_summary_today_without_prices_has_no_price():
    farmer = await (await make_store()).get_farmer("f1")
    s = await AGENT.summary_today(SummaryContext(farmer, await make_store(), NOW))
    assert s.price is not None and s.price.ranking == []


async def test_card_as_of_is_ist_when_the_store_returns_utc():
    # Firestore hands datetimes back in UTC; the protocol requires +05:30 (found in emulator QA).
    utc = series("indore", pp("2026-11-19", 4730), pp("2026-11-20", 4850)).model_copy(
        update={"fetched_at": datetime(2026, 11, 20, 0, 30, tzinfo=UTC)}
    )
    r = await call(await make_store(utc), "get_prices_today", {"crop": "soybean"})

    assert r.card.payload["as_of"] == "2026-11-20T06:00:00+05:30"
    assert card_errors(r.card) == []
