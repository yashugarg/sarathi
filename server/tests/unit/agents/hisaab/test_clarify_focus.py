"""An unnamed amend after a clarify Card reaches the clarified Draft (not another open one)."""

from sarathi.voice import Caption, TurnComplete
from tests.unit.agents.hisaab.support import FARMER, seeded_store
from tests.unit.agents.hisaab.test_e2e import Env, call, run


async def test_voice_choice_after_clarify_amends_the_clarified_draft_then_confirms():
    env = Env(await seeded_store(two_ramus=True))
    script = [
        call("c1", "hisaab_draft", kind="labour_advance", party="रामू", amount_rupees=400),
        Caption("farmer", "रामू पटेल", True),
        call("c2", "hisaab_amend", party_id="ramu_patel"),  # no draft_id: the clarified Draft
        Caption("sarathi", "रामू पटेल को चार सौ रुपये पेशगी, सही है?", True),
        TurnComplete(),
        Caption("farmer", "हाँ", True),
        call("c3", "hisaab_confirm"),
    ]
    session, _ = run(env, script, 3 + 1 + 3 + 2 + 1 + 3)
    results = {cid: r for cid, _, r in session.tool_results}
    assert results["c2"]["draft_id"] == results["c1"]["draft_id"]
    assert results["c2"]["status"] == "ready"
    (entry,) = await env.store.list_entries(FARMER)
    assert (entry.party_id, entry.amount_paise) == ("ramu_patel", 40000)


async def test_clarify_of_a_new_draft_wins_over_an_older_open_confirm_card():
    env = Env(await seeded_store(two_ramus=True))
    script = [
        call(
            "c1", "hisaab_draft", kind="input_purchase", category="fertiliser", amount_rupees=2700
        ),
        call("c2", "hisaab_draft", kind="labour_advance", party="रामू", amount_rupees=400),
        call("c3", "hisaab_amend", party_id="ramu_patel"),
    ]
    session, _ = run(env, script, 3 + 3 + 3)
    results = {cid: r for cid, _, r in session.tool_results}
    assert results["c2"]["status"] == "ambiguous_party"
    assert results["c3"]["draft_id"] == results["c2"]["draft_id"] != results["c1"]["draft_id"]
    older = await env.store.get_draft(FARMER, results["c1"]["draft_id"])
    assert older.card_version == 1 and "party_id" not in older.fields
