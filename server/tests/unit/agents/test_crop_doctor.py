"""Crop doctor: Tools through the registry, then photo -> Cards through the gateway.

Expected remedy text is copied by hand from the Crop KB (soybean_girdle_beetle.yaml), not rebuilt.
"""

import asyncio
import time
from datetime import date, datetime, timedelta
from pathlib import Path

import pytest
from starlette.testclient import TestClient

from sarathi.agents.crop_doctor import make_agent
from sarathi.agents.crop_doctor.kb import crop_from_text, load_kb
from sarathi.coordinator.coordinator import Coordinator
from sarathi.coordinator.registry import ToolContext, ToolRegistry
from sarathi.coordinator.roundup import agent as roundup_agent
from sarathi.coordinator.summary import SummaryContext
from sarathi.gateway.protocol import ImageAttached
from sarathi.gateway.results import IST
from sarathi.integrations.diag_model import FakeDiagModel, RawCandidate
from sarathi.integrations.photos import FakePhotoStore
from sarathi.store.memory import memory_store
from sarathi.store.models import Crop, Diagnosis, Farmer, FollowUp, Plot
from sarathi.voice import ToolCall
from sarathi.voice.fake import FakeVoiceProvider
from tests.unit.agents.test_mandi import card_errors
from tests.unit.agents.test_mandi_e2e import END, START
from tests.unit.coordinator.support import Clock, app_for

NOW = datetime(2026, 12, 5, 6, 30, tzinfo=IST)
PHOTO = "uploads/f1/ph-01.jpg"
GIRDLE = "soybean_girdle_beetle"


async def make_store(farmer_id="f1"):
    store = memory_store()
    await store.put_farmer(Farmer(id=farmer_id, name="रमेश", main_crop="soybean"))
    await store.put_crop(
        Crop(id="soybean", names={"hi": "सोयाबीन", "en": "Soybean"}, agmarknet_commodity="Soyabean")
    )
    await store.put_plot(farmer_id, Plot(id="plot_2", name="प्लॉट 2", area_acres=2))
    return store


def cand(pid, confidence="high", symptoms=(1, 2)):
    return RawCandidate(problem_id=pid, confidence=confidence, matched_symptoms=list(symptoms))


async def call(store, candidates, args=None, locale="hi", photos=True, by_crop=None, delays=None):
    diag = FakeDiagModel(candidates, by_crop=by_crop, delays=delays)
    reg = ToolRegistry([make_agent(diag, FakePhotoStore({PHOTO: b"jpeg"}))])
    ctx = ToolContext("f1", "s1", locale, NOW, store, None, {"ph-01": PHOTO} if photos else {})  # type: ignore[arg-type]

    async def late(_):
        raise AssertionError

    base = {"photo_id": "ph-01", "crop": "soybean", "plot": "plot_2"}
    return await reg.call(ctx, "diagnose_crop", {**base, **(args or {})}, late), diag


async def test_high_confidence_gives_diagnosis_remedy_and_disclaimer_from_the_kb():
    store = await make_store()
    r, diag = await call(
        store,
        [cand(GIRDLE), cand("soybean_stem_fly", "low")],
        {"stage_days": 40, "days_since_spray": 10, "farmer_words": "पत्ते सूख रहे हैं"},
    )

    cards = [r.card, *r.extra_cards]
    assert [c.card_type for c in cards] == ["diagnosis", "remedy", "notice"]
    assert all(card_errors(c) == [] for c in cards)
    remedy = cards[1].payload
    assert remedy["actions"][0] == {
        "hi": "Chlorantraniliprole 18.5% SC का छिड़काव करें",
        "en": "Spray Chlorantraniliprole 18.5% SC",
    }
    assert remedy["dose"]["hi"] == (
        "मात्रा: लगभग 60 मिली प्रति एकड़, 0.3 मिली प्रति लीटर पानी, 200 लीटर पानी प्रति एकड़"
    )
    assert remedy["dose"]["en"] == (
        "Dose: about 60 ml per acre, 0.3 ml per litre of water, in 200 litres of water per acre"
    )
    assert remedy["phi_days"] == 22
    assert remedy["ppe"][1]["hi"] == "दवा के साथ काम करते समय खाना, पीना या धूम्रपान न करें।"
    assert remedy["watch_for"][0]["hi"].startswith("फूल आते समय 100 में से लगभग 10")
    assert "22 दिन" in r.for_model["speak"] and "लेबल" in r.for_model["speak"]
    assert diag.requests[0].answers == {"crop_age_days": 40, "days_since_last_spray": 10}
    assert diag.requests[0].image == b"jpeg"
    assert GIRDLE in diag.requests[0].problems_text

    saved = (await store.list_diagnoses("f1"))[0]
    assert saved.plot_id == "plot_2" and saved.escalate is False
    assert saved.answers == {"crop_age_days": 40, "days_since_last_spray": 10}
    assert "पत्ते सूख रहे हैं" not in saved.model_dump_json()  # NF-9: no utterance text
    assert saved.remedy == {"problem_id": GIRDLE, "kb_version": 1}
    assert saved.follow_up == FollowUp(status="open", due=date(2026, 12, 8), ask="plot_photo")
    assert [f.kind for f in await store.list_feed("f1")] == ["diagnosis"]


async def test_unknown_problem_id_is_dropped_and_never_shown():
    store = await make_store()
    r, _ = await call(store, [cand("invented_blight"), cand(GIRDLE, "medium"), cand(GIRDLE)])

    top = r.card.payload["candidates"]
    assert [c["problem_id"] for c in top] == [GIRDLE]  # unknown dropped, duplicate merged
    assert top[0]["matched"] == ["symptom_1", "symptom_2"]
    assert r.extra_cards[0].payload["problem_id"] == GIRDLE


async def test_only_an_unknown_id_means_escalate_not_a_made_up_remedy():
    r, _ = await call(await make_store(), [cand("invented_blight")])
    assert r.card.card_type == "escalate" and r.extra_cards == ()


async def test_low_confidence_escalates_to_kcc_and_asks_for_another_photo():
    store = await make_store()
    r, _ = await call(store, [cand(GIRDLE, "low")])

    assert [c.card_type for c in (r.card, *r.extra_cards)] == ["diagnosis", "escalate"]
    esc = r.extra_cards[0]
    assert esc.payload["helpline"]["phone"] == "18001801551"
    assert esc.payload["reason"] == "low_confidence"
    assert card_errors(esc) == [] and card_errors(r.card) == []
    assert r.card.payload["escalate"] is True
    assert "एक और फोटो" in r.for_model["speak"] and "1800-180-1551" in r.for_model["speak"]
    assert r.for_model["escalate"] is True
    saved = (await store.list_diagnoses("f1"))[0]
    assert saved.escalate and saved.remedy is None and saved.follow_up is None


async def test_medium_confidence_says_maybe_and_lists_candidates():
    r, _ = await call(
        await make_store(), [cand(GIRDLE, "medium"), cand("soybean_stem_fly", "medium")]
    )
    assert r.for_model["speak"].startswith("सोयाबीन: शायद गर्डल बीटल या तना मक्खी हो सकता है")
    assert len(r.card.payload["candidates"]) == 2


async def test_english_locale_uses_english_kb_text():
    r, _ = await call(await make_store(), [cand(GIRDLE)], locale="en")
    assert r.for_model["speak"].startswith("Soybean: the most likely cause is Girdle beetle.")
    assert r.extra_cards[0].payload["ppe"][0]["en"].startswith("Full-sleeve clothes")


async def test_wheat_has_no_hindi_text_so_hindi_card_omits_it_instead_of_translating():
    r, _ = await call(await make_store(), [cand("wheat_yellow_rust")], {"crop": "wheat"})
    remedy = r.extra_cards[0].payload
    assert remedy["ppe"] == [] and remedy["organic"] == [] and remedy["watch_for"] == []
    assert card_errors(r.extra_cards[0]) == []


async def test_unsupported_crop_escalates():
    r, _ = await call(await make_store(), [], {"crop": "chana"})
    assert r.card.card_type == "escalate" and r.card.payload["reason"] == "unsupported_crop"


async def test_unknown_photo_id_asks_to_resend():
    r, _ = await call(await make_store(), [cand(GIRDLE)], photos=False)
    assert r.for_model["error"] == "no_photo" and r.card is None


async def test_notice_only_when_chemical_or_first_diagnosis():
    store = await make_store()
    await store.put_diagnosis(
        "f1", Diagnosis(id="old", crop="soybean", candidates=[{"x": 1}], created_at=NOW)
    )
    # organic-only remedy and not the first diagnosis: no notice
    r, _ = await call(store, [cand("soybean_yellow_mosaic")])
    chem = any(load_kb("soybean")["soybean_yellow_mosaic"].usable_chemicals())
    assert (len(r.extra_cards) == 2) == chem


async def test_escalate_to_expert_tool_shows_kcc():
    reg = ToolRegistry([make_agent(FakeDiagModel(), FakePhotoStore())])
    ctx = ToolContext("f1", "s1", "hi", NOW, await make_store(), None)  # type: ignore[arg-type]
    r = await reg.call(ctx, "escalate_to_expert", {}, lambda _: None)  # type: ignore[arg-type,return-value]
    assert r.card.card_type == "escalate" and r.card.payload["helpline"]["phone"] == "18001801551"


# --- follow-ups (ticket 16 reads them for the Briefing) ---


async def test_open_follow_up_comes_due_and_a_new_plot_photo_closes_it():
    store = await make_store()
    await store.put_diagnosis(
        "f1",
        Diagnosis(
            id="d0",
            crop="soybean",
            plot_id="plot_2",
            created_at=NOW - timedelta(days=3),
            follow_up=FollowUp(status="open", due=date(2026, 12, 5), ask="plot_photo"),
        ),
    )
    agent = make_agent(FakeDiagModel(), FakePhotoStore())
    ctx = SummaryContext(await store.get_farmer("f1"), store, NOW)
    assert [(f.kind, f.plot_name) for f in (await agent.summary_today(ctx)).follow_ups] == [
        ("photo", "प्लॉट 2")
    ]
    early = SummaryContext(await store.get_farmer("f1"), store, NOW - timedelta(days=2))
    assert (await agent.summary_today(early)).follow_ups == []

    await call(store, [cand(GIRDLE)])
    old = await store.get_diagnosis("f1", "d0")
    assert old.follow_up.status == "done"
    assert [f.plot_name for f in (await agent.summary_today(ctx)).follow_ups] == []


async def test_roundup_lists_the_follow_up_as_a_todo():
    store = await make_store()
    await store.put_diagnosis(
        "f1",
        Diagnosis(
            id="d0",
            crop="soybean",
            plot_id="plot_2",
            created_at=NOW,
            follow_up=FollowUp(status="open", due=date(2026, 12, 5)),
        ),
    )
    agent = make_agent(FakeDiagModel(), FakePhotoStore())
    ctx = ToolContext("f1", "s1", "hi", NOW, store, None)  # type: ignore[arg-type]
    r = await ToolRegistry([agent, roundup_agent(lambda: [agent])]).call(
        ctx,
        "get_daily_roundup",
        {},
        lambda _: None,  # type: ignore[arg-type,return-value]
    )
    assert r.card.payload["todos"] == [{"code": "send_plot_photo", "params": {"plot": "प्लॉट 2"}}]


# --- e2e through the gateway ---

IMAGE = {
    "type": "image.attached", "id": "c-008", "ts": "2026-11-20T06:30:00+05:30",
    "photo_id": "ph-01", "storage_path": "uploads/demo_ramesh/ph-01.jpg", "crop_hint": "soybean",
}  # fmt: skip


@pytest.mark.parametrize(
    "path,accepted", [("uploads/demo_ramesh/ph-01.jpg", True), ("uploads/other/x.jpg", False)]
)
async def test_photo_attached_then_diagnose_sends_cards_in_order_and_saves(path, accepted):
    store = await make_store("demo_ramesh")
    clock = Clock()
    agent = make_agent(
        FakeDiagModel([cand(GIRDLE)]),
        FakePhotoStore({"uploads/demo_ramesh/ph-01.jpg": b"jpeg"}),
    )
    coord = Coordinator(store, [agent], now=clock)
    provider = FakeVoiceProvider(
        [ToolCall("c1", "diagnose_crop", {"photo_id": "ph-01", "crop": "soybean"})]
    )
    with TestClient(app_for(provider, coord, clock)).websocket_connect(
        "/v1/live", headers={"Authorization": "Bearer good"}
    ) as ws:
        ws.send_json(START)
        assert ws.receive_json()["type"] == "session.ready"
        ws.send_json({**IMAGE, "storage_path": path})
        if accepted:
            msgs = [ws.receive_json() for _ in range(5)]
        else:  # not the farmer's folder: nothing is injected; the model's call finds no photo
            ws.send_bytes(b"\x00" * 1280)
            msgs = [ws.receive_json() for _ in range(2)]
        ws.send_json(END)
        assert ws.receive_json()["type"] == "session.closed"

    session = provider.sessions[0]
    if accepted:
        assert [m["card_type"] for m in msgs if m["type"] == "card"] == [
            "diagnosis",
            "remedy",
            "notice",
        ]
        assert "photo_id=ph-01" in session.texts[0] and "soybean" in session.texts[0]
        assert len(await store.list_diagnoses("demo_ramesh")) == 1
    else:
        assert session.texts == [] and not [m for m in msgs if m["type"] == "card"]
        assert await store.list_diagnoses("demo_ramesh") == []


YELLOW_RUST = "wheat_yellow_rust"


async def test_crop_the_farmer_named_beats_the_models_crop():
    store = await make_store()
    r, diag = await call(
        store,
        [cand(YELLOW_RUST)],
        {"crop": "soybean", "farmer_words": "गेहूँ है, पत्तों पर पीली धारियाँ हैं"},
    )

    assert [d.crop for d in diag.requests] == ["wheat"]
    assert r.for_model["escalate"] is False
    assert r.card.payload["crop"]["id"] == "wheat"
    assert (await store.list_diagnoses("f1"))[0].crop == "wheat"


@pytest.mark.parametrize("words", ["गेहूं", "gehun", "Wheat"])
async def test_wheat_spellings_resolve_to_wheat(words):
    _, diag = await call(await make_store(), [cand(YELLOW_RUST)], {"farmer_words": words})
    assert diag.requests[0].crop == "wheat"


async def test_empty_crop_falls_back_to_the_other_crop_and_reports_the_match():
    store = await make_store()
    r, diag = await call(
        store, None, {"crop": "soybean"}, by_crop={"soybean": [], "wheat": [cand(YELLOW_RUST)]}
    )

    assert [d.crop for d in diag.requests] == ["soybean", "wheat"]
    assert r.for_model["escalate"] is False
    assert r.for_model["candidates"][0]["problem_id"] == YELLOW_RUST
    assert r.card.payload["crop"]["id"] == "wheat"
    assert (await store.list_diagnoses("f1"))[0].crop == "wheat"


async def test_no_fallback_when_the_first_crop_hits():
    _, diag = await call(
        await make_store(), None, by_crop={"soybean": [cand(GIRDLE)], "wheat": [cand(YELLOW_RUST)]}
    )
    assert [d.crop for d in diag.requests] == ["soybean"]


async def test_every_crop_empty_escalates_after_one_call_per_crop():
    r, diag = await call(await make_store(), None, by_crop={})

    assert sorted(d.crop for d in diag.requests) == ["soybean", "wheat"]
    assert r.for_model["escalate"] is True


async def test_parallel_calls_for_one_photo_share_one_model_call():
    store = await make_store()
    diag = FakeDiagModel([cand(GIRDLE)], delays={"soybean": 0.05})
    reg = ToolRegistry([make_agent(diag, FakePhotoStore({PHOTO: b"jpeg"}))])
    shared: dict = {}

    def ctx():
        return ToolContext("f1", "s1", "hi", NOW, store, None, {"ph-01": PHOTO}, shared)  # type: ignore[arg-type]

    async def late(_):
        raise AssertionError

    args = {"photo_id": "ph-01", "crop": "soybean"}
    a, b = await asyncio.gather(
        reg.call(ctx(), "diagnose_crop", args, late), reg.call(ctx(), "diagnose_crop", args, late)
    )

    assert len(diag.requests) == 1
    assert a.for_model == b.for_model
    assert a.card is not None and (b.card, b.extra_cards) == (None, ())  # cards delivered once
    assert len(await store.list_diagnoses("f1")) == 1
    assert shared == {}


@pytest.mark.parametrize(
    ("locale", "question"), [("hi", "यह कौन सी फ़सल है?"), ("en", "Which crop is this?")]
)
def test_prompt_asks_which_crop_first_and_never_assumes_the_main_crop(locale, question):
    text = (Path(__file__).parents[3] / f"sarathi/agents/crop_doctor/prompt.{locale}.md").read_text(
        encoding="utf-8"
    )
    assert question in text
    assert text.index(question) < text.index("एक-एक" if locale == "hi" else "one at a time")


async def test_farmer_named_crop_is_overruled_only_by_a_high_confidence_match():
    words = {"farmer_words": "सोयाबीन है"}
    r, _ = await call(
        await make_store(), None, words, by_crop={"wheat": [cand(YELLOW_RUST, "medium")]}
    )
    assert r.for_model["escalate"] is True

    r, _ = await call(await make_store(), None, words, by_crop={"wheat": [cand(YELLOW_RUST)]})
    assert r.card.payload["crop"]["id"] == "wheat"


@pytest.mark.parametrize("words", ["buckwheat", "wheatgrass", "सोयाबीन और गेहूँ"])
def test_alias_matching_is_by_whole_word_and_ignores_ambiguity(words):
    assert crop_from_text(words) is None


def test_whole_word_aliases_still_match():
    assert crop_from_text("this is wheat.") == "wheat"
    assert crop_from_text("meri Soyabean ki") == "soybean"


async def test_slow_fallback_stays_inside_the_deadline_and_saves_once(monkeypatch):
    monkeypatch.setattr("sarathi.agents.crop_doctor.tools.DIAG_BUDGET_S", 0.2)
    store = await make_store()
    started = time.monotonic()
    r, _ = await call(
        store, None, by_crop={"wheat": [cand(YELLOW_RUST)]}, delays={"soybean": 0.05, "wheat": 5}
    )

    assert time.monotonic() - started < 1
    assert r.for_model["escalate"] is True
    assert len(await store.list_diagnoses("f1")) == 1


class _Sink:
    def __init__(self):
        self.cards = []

    async def card(self, card):
        self.cards.append(card)

    async def navigate(self, screen, params): ...

    async def agent_status(self, agent, state): ...

    async def model_text(self, text): ...


async def test_two_parallel_model_calls_for_one_photo_send_the_cards_once():
    store = await make_store("demo_ramesh")
    diag = FakeDiagModel([cand(GIRDLE)], delays={"soybean": 0.1})
    agent = make_agent(diag, FakePhotoStore({"uploads/demo_ramesh/ph-01.jpg": b"jpeg"}))
    session = await Coordinator(store, [agent], now=Clock()).open_session(
        farmer_id="demo_ramesh", session_id="s1", locale="hi", mode="talk"
    )
    sink = _Sink()
    await session.start(sink)
    await session.on_image_attached(ImageAttached.model_validate(IMAGE))

    call_args = {"photo_id": "ph-01", "crop": "soybean"}
    first, second = await asyncio.gather(
        session.run("diagnose_crop", call_args), session.run("diagnose_crop", call_args)
    )

    assert [c.card_type for c in sink.cards] == ["diagnosis", "remedy", "notice"]
    assert first == second
    assert len(diag.requests) == 1
    assert len(await store.list_diagnoses("demo_ramesh")) == 1
