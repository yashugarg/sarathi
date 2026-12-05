"""Hisaab Tools through the registry; expected values are worked by hand (PRD journeys 3-4)."""

import pytest

from tests.unit.agents.hisaab.support import FARMER, Env, seeded_store


@pytest.fixture
async def env():
    return Env(await seeded_store())


async def draft_and_tap_confirm(env, **args):
    r = await env.call("hisaab_draft", args)
    assert r.for_model["status"] == "ready", r.for_model
    p = r.card.payload
    return await env.tap(
        "entry_confirm", "confirm", p, card_version=p["card_version"], card_id=r.card.card_id
    )


async def test_missing_kind_asks_one_question_and_blocks_confirm(env):
    r = await env.call("hisaab_draft", {"party": "रामू", "amount_rupees": 500})
    assert r.for_model["status"] == "needs_info"
    assert r.for_model["missing"] == ["kind"]
    assert r.for_model["speak"] == "पेशगी या मजदूरी?"
    assert r.card.card_type == "entry_confirm" and r.card.payload["missing"] == ["kind"]
    assert r.for_model["numbers"] == [50000]
    p = r.card.payload
    tapped = await env.tap("entry_confirm", "confirm", p, card_version=1)
    assert tapped.for_model["status"] == "incomplete"
    assert await env.store.list_entries(FARMER) == []


async def test_amend_bumps_version_and_replaces_the_same_card(env):
    first = await env.call("hisaab_draft", {"party": "रामू", "amount_rupees": 500})
    second = await env.call("hisaab_amend", {"kind": "labour_advance"})
    third = await env.call("hisaab_amend", {"amount_rupees": 400})
    assert [r.card.payload["card_version"] for r in (first, second, third)] == [1, 2, 3]
    assert second.card.card_id == third.card.card_id == first.card.card_id
    assert third.card.replaces == first.card.card_id
    assert third.card.payload["total_paise"] == 40000
    assert third.for_model["speak"] == "रामू को चार सौ रुपये (₹400) पेशगी, आज — सही है?"


async def test_tap_confirm_saves_one_entry_and_updates_ramus_balance(env):
    saved = await draft_and_tap_confirm(env, kind="labour_advance", party="रामू", amount_rupees=400)
    entries = await env.store.list_entries(FARMER)
    assert [e.amount_paise for e in entries] == [40000]
    assert await env.balance("ramu") == 200000  # ₹2,400 agreed - ₹400 advance
    p = saved.card.payload
    assert (p["amount_paise"], p["balance_paise"], p["party_name"]) == (40000, 200000, "रामू")
    assert saved.for_model["numbers"] == [40000, 200000]
    assert "₹2,000" in saved.for_model["speak"]
    assert p["undo_until"] > p["as_of"]


async def test_stale_tap_after_an_amend_saves_nothing(env):
    r = await env.call(
        "hisaab_draft", {"kind": "labour_advance", "party": "रामू", "amount_rupees": 500}
    )
    await env.call("hisaab_amend", {"amount_rupees": 400})
    stale = await env.tap("entry_confirm", "confirm", r.card.payload, card_version=1)
    assert stale.for_model["status"] == "rejected"
    assert await env.store.list_entries(FARMER) == []


async def test_undo_last_voids_and_restores_the_previous_balance(env):
    await draft_and_tap_confirm(env, kind="labour_advance", party="रामू", amount_rupees=400)
    assert await env.balance("ramu") == 200000
    undone = await env.call("hisaab_undo", {"entry_id": "last"})
    assert undone.for_model["status"] == "voided"
    assert undone.card.card_type == "entry_voided"
    assert await env.balance("ramu") == 240000
    assert "₹2,400" in undone.for_model["speak"]
    again = await env.call("hisaab_undo", {"entry_id": "last"})
    assert again.for_model["status"] == "already_voided"


async def test_tap_undo_does_the_same(env):
    saved = await draft_and_tap_confirm(env, kind="labour_advance", party="रामू", amount_rupees=400)
    undone = await env.tap("entry_saved", "undo", saved.card.payload)
    assert undone.card.card_type == "entry_voided"
    assert await env.balance("ramu") == 240000


async def test_cancel_discards_the_draft(env):
    r = await env.call(
        "hisaab_draft", {"kind": "labour_advance", "party": "रामू", "amount_rupees": 400}
    )
    c = await env.call("hisaab_cancel", {})
    assert c.card.card_type == "entry_cancelled" and c.card.replaces == r.card.card_id
    assert await env.store.open_drafts(FARMER, env.clock()) == []


async def test_sale_entry_stores_the_difference_from_the_days_modal_price(env):
    saved = await draft_and_tap_confirm(env, kind="sale", crop="soybean", qty=10, rate_rupees=4850)
    (entry,) = await env.store.list_entries(FARMER)
    assert entry.amount_paise == 4850000  # 10 quintals x ₹4,850
    assert entry.vs_modal_paise == 5000  # ₹4,850 vs modal ₹4,800
    assert saved.card.payload["vs_modal_paise"] == 5000
    assert "₹50" in saved.for_model["speak"]
    assert saved.for_model["numbers"] == [4850000, 5000]


async def test_udhaar_purchase_needs_a_dealer_and_adds_to_the_dealers_balance(env):
    r = await env.call(
        "hisaab_draft",
        {"kind": "input_purchase", "category": "fertiliser", "amount_rupees": 2700, "credit": True},
    )
    assert r.for_model["missing"] == ["party_id"]
    await env.call("hisaab_amend", {"party": "शर्मा खाद"})
    r = await env.call("hisaab_amend", {})
    p = r.card.payload
    await env.tap("entry_confirm", "confirm", p, card_version=p["card_version"])
    assert await env.balance("sharma") == 270000
    repaid = await draft_and_tap_confirm(
        env, kind="udhaar_repayment", party="शर्मा", amount_rupees=1000
    )
    assert repaid.card.payload["balance_paise"] == 170000


async def test_implausible_amount_is_dropped_and_asked_again(env):
    r = await env.call(
        "hisaab_draft", {"kind": "labour_advance", "party": "रामू", "amount_rupees": 5000000}
    )
    assert r.for_model["missing"] == ["amount_paise"]
    assert r.for_model["speak"].endswith("कितने रुपये?")


async def test_get_balance_reads_the_projection(env):
    await draft_and_tap_confirm(env, kind="labour_advance", party="रामू", amount_rupees=400)
    r = await env.call("get_balance", {"party": "Ramu"})
    p = r.card.payload
    assert (p["earned_paise"], p["paid_paise"], p["balance_paise"], p["agreed_paise"]) == (
        240000, 40000, 200000, 240000,
    )  # fmt: skip
    assert r.for_model["numbers"] == [200000]


async def test_two_ramus_give_a_clarify_card_and_choosing_by_tap_resolves_it():
    env = Env(await seeded_store(two_ramus=True))
    r = await env.call(
        "hisaab_draft", {"kind": "labour_advance", "party": "रामू", "amount_rupees": 400}
    )
    assert r.for_model["status"] == "ambiguous_party"
    assert r.card.card_type == "clarify"
    assert [o["label"] for o in r.card.payload["options"]] == ["रामू पटेल", "रामू यादव"] or {
        o["label"] for o in r.card.payload["options"]
    } == {"रामू पटेल", "रामू यादव"}
    picked = await env.tap("clarify", "choose", r.card.payload, value="ramu_yadav")
    assert picked.card.card_type == "entry_confirm"
    assert picked.card.replaces == r.card.card_id
    assert picked.card.payload["lines"][0]["party_name"] == "रामू यादव"
    assert picked.for_model["status"] == "ready"


async def test_find_party_is_a_read_tool_that_returns_the_match(env):
    r = await env.call("find_party", {"name": "shyam"})
    assert r.for_model["status"] == "none"
    r = await env.call("find_party", {"name": "रामू जी"})
    assert (r.for_model["status"], r.for_model["party_id"]) == ("found", "ramu")


async def test_undo_last_twice_voids_only_the_newest_entry(env):
    await draft_and_tap_confirm(env, kind="labour_advance", party="रामू", amount_rupees=300)
    await draft_and_tap_confirm(env, kind="labour_advance", party="रामू", amount_rupees=400)
    first = await env.call("hisaab_undo", {"entry_id": "last"})
    second = await env.call("hisaab_undo", {"entry_id": "last"})
    assert first.card.payload["amount_paise"] == 40000
    assert second.for_model["status"] == "already_voided"
    active = [e for e in await env.store.list_entries(FARMER) if e.status == "active"]
    assert [e.amount_paise for e in active] == [30000]
    assert await env.balance("ramu") == 210000  # ₹2,400 - ₹300


async def test_amending_a_sales_amount_rederives_rate_and_modal_difference(env):
    r = await env.call(
        "hisaab_draft", {"kind": "sale", "crop": "soybean", "qty": 10, "amount_rupees": 48500}
    )
    assert r.card.payload["lines"][0]["rate_paise"] == 485000  # ₹4,850
    r = await env.call("hisaab_amend", {"amount_rupees": 47000})
    assert r.card.payload["lines"][0]["rate_paise"] == 470000  # ₹4,700
    p = r.card.payload
    await env.tap("entry_confirm", "confirm", p, card_version=p["card_version"])
    (entry,) = await env.store.list_entries(FARMER)
    assert (entry.amount_paise, entry.rate_paise, entry.vs_modal_paise) == (4700000, 470000, -10000)


async def test_amend_without_an_id_targets_the_draft_on_screen_not_another_open_one(env):
    first = await env.call(
        "hisaab_draft", {"kind": "labour_advance", "party": "रामू", "amount_rupees": 100}
    )
    await env.call("hisaab_draft", {"kind": "labour_advance", "party": "रामू", "amount_rupees": 200})
    await env.gate.present(first.for_model["draft_id"])  # the app is now showing the first Card
    r = await env.call("hisaab_amend", {"amount_rupees": 150})
    assert r.for_model["draft_id"] == first.for_model["draft_id"]


@pytest.mark.parametrize("kind", ["other_expense", "other_income"])
async def test_protocol_other_kinds_are_accepted_so_diesel_style_drafts_keep_their_kind(env, kind):
    r = await env.call("hisaab_draft", {"kind": kind, "category": "diesel", "amount_rupees": 1200})
    assert r.for_model["status"] == "ready", r.for_model
    assert r.card.payload["kind"] == kind and r.card.payload["total_paise"] == 120000
