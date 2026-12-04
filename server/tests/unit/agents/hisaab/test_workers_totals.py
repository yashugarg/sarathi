"""Workers, attendance and totals; every expected value is hand-worked (PRD §8 journeys 3, 6)."""

from datetime import date, datetime

import pytest

from sarathi.admin.seed import load_farmer
from sarathi.agents.hisaab import AGENT
from sarathi.coordinator.summary import SummaryContext
from sarathi.domain.ledger import Party, PartyKind
from sarathi.domain.workers import TermsKind, WorkerTerms
from sarathi.gateway.results import IST
from sarathi.store.memory import MemoryBackend
from sarathi.store.service import Store
from tests.unit.agents.hisaab.support import FARMER, Env, seeded_store

START = date(2026, 11, 1)


async def confirm_by_tap(env, r):
    assert r.for_model["status"] == "ready", r.for_model
    p = r.card.payload
    return await env.tap(
        "entry_confirm", "confirm", p, card_version=p["card_version"], card_id=r.card.card_id
    )


@pytest.fixture
async def env():
    store = await seeded_store()
    terms = {
        "ramu": WorkerTerms(kind=TermsKind.DAILY, rate_paise=30000, start_date=START),
        "shyam": WorkerTerms(kind=TermsKind.YEARLY, amount_paise=6000000, start_date=START),
        "geeta": WorkerTerms(kind=TermsKind.PER_UNIT, rate_paise=500, unit="kg", start_date=START),
    }
    for pid, name in (("ramu", "रामू"), ("shyam", "श्याम"), ("geeta", "गीता")):
        await store.put_party(
            FARMER, Party(id=pid, name=name, kind=PartyKind.LABOURER, terms=terms[pid])
        )
    return Env(store)


@pytest.fixture
async def seed_env():
    backend = MemoryBackend()
    await load_farmer(backend, FARMER)
    return Env(Store(backend))


async def test_new_worker_on_yearly_terms_becomes_a_party_after_confirm(env):
    r = await env.call(
        "hisaab_draft_worker", {"name": "मोहन", "terms_kind": "yearly", "amount_rupees": 60000}
    )
    assert r.card.payload["lines"] == [{"amount_paise": 6000000, "party_name": "मोहन"}]
    assert r.card.payload["total_paise"] == 6000000
    assert r.for_model["speak"] == (
        "मोहन को साल भर के लिए साठ हज़ार रुपये (₹60,000) में रखना है, आज से — सही है?"
    )
    assert await env.store.list_entries(FARMER) == []  # a Draft, not an Entry

    saved = await confirm_by_tap(env, r)
    assert saved.card.payload["party_name"] == "मोहन"
    mohan = next(p for p in await env.store.list_parties(FARMER) if p.name == "मोहन")
    assert mohan.terms.kind == TermsKind.YEARLY
    assert mohan.terms.amount_paise == 6000000
    assert mohan.terms.end_date == date(2027, 11, 19)  # clock is 2026-11-20; 364 days on
    assert (await env.store.get_balance(FARMER, mohan.id)).balance_paise == 6000000


async def test_worker_draft_asks_for_missing_terms_then_merges_the_answer(env):
    first = await env.call("hisaab_draft_worker", {"name": "मोहन"})
    assert first.for_model["missing"][0] == "terms_kind"
    second = await env.call(
        "hisaab_draft_worker", {"name": "मोहन", "terms_kind": "daily", "amount_rupees": 350}
    )
    assert second.for_model["draft_id"] == first.for_model["draft_id"]
    assert second.card.replaces == first.card.card_id
    assert second.card.payload["card_version"] == 2
    assert second.for_model["status"] == "ready"
    assert second.card.payload["lines"][0]["rate_paise"] == 35000


async def test_per_unit_worker_needs_a_unit(env):
    r = await env.call(
        "hisaab_draft_worker", {"name": "मोहन", "terms_kind": "per_unit", "amount_rupees": 5}
    )
    assert r.for_model["missing"] == ["unit"]


async def test_attendance_with_piece_work_is_one_draft_and_updates_balances(env):
    # Ramu earns ₹300 a day: 8 days present = ₹2,400 baaki (PRD journey 1)
    for day in range(1, 9):
        r = await env.call(
            "hisaab_draft_attendance", {"date": f"2026-11-{day:02d}", "present": ["रामू"]}
        )
        await confirm_by_tap(env, r)
    assert await env.balance("ramu") == 240000

    r = await env.call(
        "hisaab_draft_attendance",
        {"date": "2026-11-19", "present": ["श्याम", "गीता"], "leave": ["रामू"]},
    )
    assert r.for_model["status"] == "ready"
    assert [(ln["party_name"], ln["amount_paise"]) for ln in r.card.payload["lines"]] == [
        ("श्याम", 0), ("गीता", 0), ("रामू", 0),
    ]  # fmt: skip
    # "गीता ने 40 किलो तोड़ा": the same Draft grows; 40 kg x ₹5 = ₹200
    r2 = await env.call(
        "hisaab_draft_attendance",
        {"date": "2026-11-19", "piece_work": [{"name": "गीता", "qty": 40}]},
    )
    assert r2.for_model["draft_id"] == r.for_model["draft_id"]
    assert r2.card.replaces == r.card.card_id and r2.card.payload["card_version"] == 2
    piece = r2.card.payload["lines"][-1]
    assert (piece["party_name"], piece["qty"], piece["unit"], piece["amount_paise"]) == (
        "गीता", 40.0, "kg", 20000,
    )  # fmt: skip
    assert r2.card.payload["total_paise"] == 20000
    assert r2.for_model["numbers"] == [20000]
    assert "₹200" in r2.for_model["speak"]

    saved = await confirm_by_tap(env, r2)
    assert await env.balance("geeta") == 20000
    assert await env.balance("ramu") == 240000  # leave earns nothing
    assert saved.card.payload["amount_paise"] == 20000
    assert "गीता" in saved.for_model["speak"]
    assert len(await env.store.list_entries(FARMER)) == 8 + 4  # 3 work days + 1 piece line

    undone = await env.tap("entry_saved", "undo", saved.card.payload)
    assert undone.card.payload["amount_paise"] == 20000
    assert await env.balance("geeta") == 0


async def test_undo_of_a_line_removes_the_whole_draft_and_says_only_what_it_removed(env):
    r = await env.call(
        "hisaab_draft_attendance",
        {"date": "2026-11-19", "present": ["रामू"], "piece_work": [{"name": "गीता", "qty": 40}]},
    )
    saved = await confirm_by_tap(env, r)  # Ramu ₹300 + Geeta ₹200
    first = saved.card.payload["entry_id"]
    undone = await env.call("hisaab_undo", {"entry_id": f"{first}-1"})
    assert undone.card.payload["amount_paise"] == 50000
    assert undone.for_model["numbers"] == [50000]
    assert await env.balance("ramu") == 0 and await env.balance("geeta") == 0
    again = await env.call("hisaab_undo", {"entry_id": "last"})
    assert again.for_model["status"] == "already_voided"


async def test_piece_work_for_a_worker_without_per_unit_terms_is_refused(env):
    r = await env.call("hisaab_draft_attendance", {"piece_work": [{"name": "रामू", "qty": 40}]})
    assert r.for_model["status"] == "no_piece_terms" and r.card is None
    assert await env.store.open_drafts(FARMER, env.clock()) == []


async def test_half_day_earns_half_the_daily_rate(env):
    r = await env.call("hisaab_draft_attendance", {"half_day": ["रामू"]})
    assert r.card.payload["lines"][0]["amount_paise"] == 15000
    assert r.card.payload["lines"][0]["attendance"] == "half"


async def test_unknown_name_saves_no_draft(env):
    r = await env.call("hisaab_draft_attendance", {"present": ["कालू"]})
    assert r.for_model["status"] == "party_not_found" and r.card is None
    assert await env.store.open_drafts(FARMER, env.clock()) == []


async def test_shyam_yearly_60000_less_22000_paid_is_38000(env):
    r = await env.call(
        "hisaab_draft", {"kind": "labour_payment", "party": "श्याम", "amount_rupees": 22000}
    )
    await confirm_by_tap(env, r)
    b = await env.call("get_balance", {"party": "श्याम"})
    assert b.card.payload["balance_paise"] == 3800000


async def test_season_profit_on_the_demo_seed(seed_env):
    r = await seed_env.call("get_totals", {"scope": "season"})
    p = r.card.payload
    assert r.card.card_type == "season_summary" and p["season_id"] == "kharif_2026"
    assert (p["sales_paise"], p["costs_paise"], p["profit_paise"]) == (
        21390000, 14090000, 7300000,
    )  # fmt: skip
    assert "₹73,000" in r.for_model["speak"]
    assert "मजदूरी" in r.for_model["speak"] and "₹71,100" in r.for_model["speak"]  # biggest cost
    assert r.for_model["numbers"] == [21390000, 14090000, 7300000, 7110000]


async def test_november_totals_by_category_on_the_demo_seed(seed_env):
    # Nov costs: Ramu 19 days x ₹300 = ₹5,700 + Geeta 1,500 kg x ₹3 = ₹4,500 -> labour ₹10,200
    r = await seed_env.call("get_totals", {"scope": "month", "month": "2026-11"})
    p = r.card.payload
    assert r.card.card_type == "month_totals"
    assert (p["sales_paise"], p["costs_paise"]) == (21390000, 1020000)
    assert p["costs_by_category"] == {"labour": 1020000}


async def test_month_total_for_one_category_leads_with_it(seed_env):
    r = await seed_env.call(
        "get_totals", {"scope": "month", "month": "2026-06", "category": "seed"}
    )
    assert r.for_model["speak"].startswith("बीज पर चौबीस हज़ार रुपये (₹24,000) खर्च।")
    none = await seed_env.call(
        "get_totals", {"scope": "month", "month": "2026-11", "category": "diesel"}
    )
    assert none.for_model["speak"].startswith("डीज़ल पर कोई खर्च नहीं।")


async def test_list_entries_for_one_party_newest_first(seed_env):
    r = await seed_env.call("list_entries", {"party": "श्याम"})
    assert [(e["date"], e["amount_paise"]) for e in r.card.payload["entries"]] == [
        ("2026-12-01", 500000), ("2026-11-10", 500000),
    ]  # fmt: skip
    assert all(e["party_name"] == "श्याम" for e in r.card.payload["entries"])
    limited = await seed_env.call("list_entries", {"kind": "sale", "limit": 1})
    assert [e["amount_paise"] for e in limited.card.payload["entries"]] == [21390000]


async def test_summary_today_lists_the_biggest_balances_first(seed_env):
    farmer = await seed_env.store.get_farmer(FARMER)
    ctx = SummaryContext(farmer, seed_env.store, datetime(2026, 12, 4, 6, 0, tzinfo=IST))
    s = await AGENT.summary_today(ctx)
    assert [(d.party_name, d.amount_paise, d.direction) for d in s.dues] == [
        ("श्याम", 5000000, "farmer_owes"),
        ("गुप्ता", 1400000, "farmer_owes"),
        ("रामू", 240000, "farmer_owes"),
    ]
