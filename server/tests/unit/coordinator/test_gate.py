"""Confirm gate (ADR-0005, HLD §9.2) through the coordinator session and the tool registry."""

import asyncio
from datetime import timedelta

import pytest

from sarathi.coordinator.agents import default_agents
from sarathi.coordinator.coordinator import Coordinator
from sarathi.coordinator.registry import Deadlines
from sarathi.gateway.protocol import UiAction
from tests.unit.coordinator.support import Clock, Hooks, coordinator, seeded_store

FARMER = "demo_ramesh"


class Sink:
    def __init__(self):
        self.cards, self.navs, self.texts, self.status = [], [], [], []

    async def card(self, card):
        self.cards.append(card)

    async def navigate(self, screen, params):
        self.navs.append((screen, params))

    async def agent_status(self, agent, state):
        self.status.append((agent, state))

    async def model_text(self, text):
        self.texts.append(text)


class Rig:
    def __init__(self, store, clock, session, sink):
        self.store, self.clock, self.s, self.sink = store, clock, session, sink

    async def say(self, words, final=True):
        await self.s.on_caption("farmer", words, final)

    async def call(self, name, **args):
        return await self.s.run(name, args)

    async def readback(self):
        await self.s.on_caption("sarathi", "रामू को पेशगी, सही है?", True)

    async def draft(self, rupees=500, draft_id="d1"):
        out = await self.call("hisaab_draft", draft_id=draft_id, rupees=rupees)
        await self.readback()  # the model reads the card back; only then does a reply count
        return out

    async def amend(self, rupees, draft_id="d1"):
        out = await self.call("hisaab_amend", draft_id=draft_id, rupees=rupees)
        await self.readback()
        return out

    async def entries(self):
        return await self.store.list_entries(FARMER)

    async def tap(self, version, card_id="card-d1"):
        await self.s.on_ui_action(
            UiAction(
                id="c-9", ts="2026-11-20T06:31:00+05:30", card_id=card_id,
                action="confirm", card_version=version,
            )
        )  # fmt: skip


async def rig(**timing) -> Rig:
    store, clock = await seeded_store(), Clock()
    timing.setdefault("confirm_wait_s", 0.05)
    timing.setdefault("confirm_settle_s", 0.01)
    s = await coordinator(store, clock, **timing).open_session(
        farmer_id=FARMER, session_id="s1", locale="hi", mode="talk"
    )
    sink = Sink()
    await s.start(sink)
    return Rig(store, clock, s, sink)


@pytest.mark.parametrize("words", ["नहीं", "हाँ… नहीं", "नहीं, 400 था", "हाँ 400 था"])
async def test_no_or_correction_after_the_card_is_rejected(words):
    r = await rig()
    await r.draft()
    await r.say(words)

    out = await r.call("hisaab_confirm", draft_id="d1")

    assert out["status"] == "rejected"
    assert await r.entries() == []


async def test_haan_ji_after_the_card_saves_one_entry():
    r = await rig()
    await r.draft(500)
    await r.say("हाँ जी")

    out = await r.call("hisaab_confirm", draft_id="d1")

    assert out["speak"] == "लिख दिया"
    (entry,) = await r.entries()
    assert entry.amount_paise == 50000
    draft = await r.store.get_draft(FARMER, "d1")
    assert draft.confirm_utterance.text == "हाँ जी"


async def test_unclear_words_do_not_confirm():
    r = await rig()
    await r.draft()
    await r.say("अच्छा")

    out = await r.call("hisaab_confirm", draft_id="d1")

    assert out["status"] == "needs_farmer_yes"
    assert out["speak"] == "हाँ बोलिए या बटन दबाइए"
    assert await r.entries() == []


async def test_a_haan_said_before_an_amend_does_not_confirm_the_amended_version():
    r = await rig()
    await r.draft(500)
    await r.say("हाँ")
    await r.s.on_turn_complete()  # classified: v1 now has spoken_ok_at

    await r.amend(400)
    out = await r.call("hisaab_confirm", draft_id="d1")

    assert out["status"] == "needs_farmer_yes"
    assert await r.entries() == []


async def test_a_fresh_haan_to_the_amended_card_confirms_the_amended_amount():
    r = await rig()
    await r.draft(500)
    await r.amend(400)
    await r.say("हाँ")

    await r.call("hisaab_confirm", draft_id="d1")

    assert [e.amount_paise for e in await r.entries()] == [40000]


async def test_unclassified_haan_buffered_before_an_amend_is_dropped_too():
    r = await rig()
    await r.draft(500)
    await r.say("हाँ")  # still in the buffer when the amend lands
    await r.amend(400)

    out = await r.call("hisaab_confirm", draft_id="d1")

    assert out["status"] == "needs_farmer_yes"


async def test_tap_on_the_shown_version_saves_without_any_words():
    r = await rig()
    await r.draft(500)

    await r.tap(version=1)

    assert [e.amount_paise for e in await r.entries()] == [50000]
    assert ("hisaab", "done") in r.sink.status
    assert r.sink.cards[-1].card_type == "entry_saved"
    assert r.sink.texts[-1].startswith("[farmer tapped confirm]")


async def test_tap_on_a_stale_version_is_rejected():
    r = await rig()
    await r.draft(500)
    await r.amend(400)

    await r.tap(version=1)

    assert await r.entries() == []
    draft = await r.store.get_draft(FARMER, "d1")
    assert draft.status == "open"


async def test_voice_then_tap_or_double_confirm_makes_one_entry():
    r = await rig()
    await r.draft()
    await r.say("हाँ")
    await r.call("hisaab_confirm", draft_id="d1")
    await r.call("hisaab_confirm", draft_id="d1")
    await r.tap(version=1)

    assert len(await r.entries()) == 1


async def test_no_transcript_within_the_wait_is_a_soft_needs_farmer_yes():
    r = await rig()
    await r.draft()

    out = await r.call("hisaab_confirm", draft_id="d1")

    assert out["status"] == "needs_farmer_yes"
    draft = await r.store.get_draft(FARMER, "d1")
    assert draft.status == "open"  # the tap is still available


async def test_expired_draft_cannot_be_confirmed():
    r = await rig()
    await r.draft()
    await r.say("हाँ")
    r.clock.t += timedelta(minutes=20)

    out = await r.call("hisaab_confirm", draft_id="d1")

    assert out["status"] == "not_open"
    assert await r.entries() == []


async def test_unknown_draft_is_not_found():
    r = await rig()
    await r.draft()

    out = await r.call("hisaab_confirm", draft_id="someone-elses")

    assert out["status"] == "not_found"


async def test_invalid_args_give_a_typed_error_with_hindi_speak():
    r = await rig()

    out = await r.call("hisaab_draft", rupees="lots")

    assert out["error"] == "invalid_args"
    assert out["fields"] == ["rupees"]
    assert out["speak"] == "यह समझ नहीं आया, फिर से बताइए"


async def test_unknown_tool_is_a_typed_error_not_an_exception():
    r = await rig()

    out = await r.call("nope")

    assert out["error"] == "unknown_tool"
    assert r.sink.status[-1] == ("sarathi", "done")


async def test_open_screen_emits_navigate_and_rejects_unknown_screens():
    r = await rig()
    s = await Coordinator(r.store, default_agents(), now=r.clock).open_session(
        farmer_id=FARMER, session_id="s2", locale="hi", mode="talk"
    )
    sink = Sink()
    await s.start(sink)

    await s.run("open_screen", {"screen": "price_analysis", "params": {"crop": "soybean"}})
    await s.run("open_screen", {"screen": "worker_ledger", "params": {"party": "रामू"}})
    bad = await s.run("open_screen", {"screen": "settings"})

    assert sink.navs == [
        ("price_analysis", {"crop": "soybean"}),
        ("worker_ledger", {"party": "रामू"}),
    ]
    assert bad["error"] == "invalid_args"


async def test_tool_that_changes_the_profile_sends_a_context_update_turn():
    r = await rig()

    await r.call("add_worker", draft_id="x")

    assert r.sink.texts == ["[context update] new worker: Gopal"]


async def test_slow_read_times_out_with_a_typed_error():
    r = await rig(deadlines=Deadlines(read=0.05))

    out = await r.call("slow_read", seconds=1)

    assert out == {"error": "timeout", "speak": "अभी जवाब नहीं मिल रहा, फिर से पूछिए"}


async def test_slow_write_is_not_cancelled_and_commits_once_with_the_card_following():
    r = await rig(deadlines=Deadlines(write=0.05))
    await r.draft()
    await r.say("हाँ")
    Hooks.write_delay = 0.2
    try:
        out = await r.call("slow_confirm", draft_id="d1")
        assert out["status"] == "saving"
        assert out["speak"] == "सेव हो रहा है, स्क्रीन देखिए"
        await asyncio.sleep(0.4)
    finally:
        Hooks.write_delay = 0.0

    assert len(await r.entries()) == 1
    assert r.sink.cards[-1].card_type == "entry_saved"


async def test_amend_racing_a_pending_voice_confirm_never_saves_the_amended_amount():
    r = await rig(confirm_wait_s=0.5, confirm_settle_s=0.05)
    await r.draft(400)
    confirm = asyncio.create_task(r.call("hisaab_confirm", draft_id="d1"))
    await asyncio.sleep(0.05)  # confirm now holds the gate, waiting for the transcript
    amend = asyncio.create_task(r.amend(5000))
    await asyncio.sleep(0.05)
    await r.say("हाँ")  # said to the Card that showed 400

    out, _ = await asyncio.gather(confirm, amend)

    assert out["status"] == "stale"
    assert await r.entries() == []
    draft = await r.store.get_draft(FARMER, "d1")
    assert (draft.card_version, draft.spoken_ok_at) == (2, None)


async def test_amend_landing_between_tap_check_and_commit_is_refused_by_the_store():
    r = await rig()
    await r.draft(400)
    original = r.store.get_draft
    raced = False

    async def get_then_amend(farmer_id, draft_id):
        nonlocal raced
        d = await original(farmer_id, draft_id)
        if not raced:
            raced = True
            await r.store.put_draft(
                d.model_copy(
                    update={"card_version": 2, "fields": {**d.fields, "amount_paise": 500000}}
                ),
                r.clock(),
            )
        return d

    r.store.get_draft = get_then_amend
    await r.tap(version=1)

    assert await r.entries() == []


async def test_a_late_chunk_of_the_request_turn_is_not_a_yes():
    r = await rig()
    await r.call("hisaab_draft", draft_id="d1", rupees=500)  # no read-back yet
    await r.say("...हाँ लिख दो")  # tail of "रामू को 500 पेशगी लिख दो" arriving after the Card

    out = await r.call("hisaab_confirm", draft_id="d1")

    assert out["status"] == "needs_farmer_yes"
    assert await r.entries() == []
