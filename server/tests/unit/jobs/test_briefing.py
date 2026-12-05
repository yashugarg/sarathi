"""Briefing job, admin run and app endpoint, with fakes at the TTS / Storage / FCM seams."""

from datetime import datetime

import pytest
from fastapi.testclient import TestClient
from pydantic import SecretStr

from sarathi.admin.auth import require_scheduler
from sarathi.gateway.auth import AuthError
from sarathi.gateway.results import IST
from sarathi.integrations.fcm import FakePush
from sarathi.integrations.storage import FakeAudioStore
from sarathi.integrations.tts import FakeTts
from sarathi.jobs.briefing import BriefingDeps
from sarathi.main import create_app
from sarathi.settings import Settings, get_settings
from tests.unit.summaries import NOW, fake_agents, seeded_store

# The demo seed's Briefing at 06:00 on 3 Dec: price, insight, Ramu's dues, a pending photo.
BRIEFING_HI = (
    "सुप्रभात रमेश जी। सोयाबीन का भाव ₹4,850, इंदौर सबसे ऊपर। सोयाबीन एक हफ़्ते में 6% ऊपर। "
    "Ramu को ₹2,400 देना बाक़ी है। Plot 2 की फ़ोटो भेजनी है।"
)


class Verifier:
    async def verify(self, token: str) -> str:
        if token != "good":
            raise AuthError("bad")
        return "demo_ramesh"


class Env:
    def __init__(self, store, now=NOW):
        self.tts, self.audio, self.push = FakeTts(), FakeAudioStore(), FakePush()
        self.store = store
        self.now = now
        agents = fake_agents()
        self.deps = deps = BriefingDeps(
            store, lambda: agents, self.tts, self.audio, self.push, Verifier(), lambda: self.now
        )
        self.app = create_app(briefing=deps)
        self.app.dependency_overrides[require_scheduler] = lambda: None
        self.app.dependency_overrides[get_settings] = lambda: Settings(
            admin_token=SecretStr("tok"), demo_farmer_id="demo_ramesh"
        )
        self.client = TestClient(self.app)


@pytest.fixture
async def env():
    return Env(await seeded_store())


ADMIN = {"X-Admin-Token": "tok"}


async def test_job_writes_the_briefing_and_sends_one_notification(env):
    r = env.client.post("/internal/jobs/briefing")
    assert r.json() == {"farmers": ["demo_ramesh"]}

    b = await env.store.get_briefing("demo_ramesh", "2026-12-03")
    assert b.text == BRIEFING_HI
    assert b.locale == "hi"
    assert b.audio_path == "briefings/demo_ramesh/2026-12-03.mp3"
    assert b.facts["price"]["modal_paise"] == 485000
    assert b.facts["dues"] == [{"party_name": "Ramu", "balance_paise": 240000}]
    assert env.tts.calls == [(BRIEFING_HI, "hi")]
    assert env.audio.files == {"briefings/demo_ramesh/2026-12-03.mp3": BRIEFING_HI.encode()}
    assert env.push.notifications == [
        (
            "demo_ramesh",
            "सुप्रभात — आज का हाल",
            "सुनने के लिए टैप कीजिए",
            {"briefing_date": "2026-12-03"},
        )
    ]
    feed = await env.store.list_feed("demo_ramesh")
    assert [(f.kind, f.card_type, f.params) for f in feed] == [
        ("briefing", "briefing", {"date": "2026-12-03"})
    ]


async def test_job_skips_farmers_outside_the_window_and_scheduler_retries(env):
    env.now = datetime(2026, 12, 3, 9, 0, tzinfo=IST)
    assert env.client.post("/internal/jobs/briefing").json() == {"farmers": []}
    env.now = datetime(2026, 12, 3, 5, 55, tzinfo=IST)
    assert env.client.post("/internal/jobs/briefing").json() == {"farmers": ["demo_ramesh"]}
    assert env.client.post("/internal/jobs/briefing").json() == {"farmers": []}
    assert len(env.push.notifications) == 1


def test_job_rejects_a_caller_that_is_not_the_scheduler(env):
    del env.app.dependency_overrides[require_scheduler]
    assert env.client.post("/internal/jobs/briefing").status_code == 401


async def test_admin_run_pushes_only_when_asked(env):
    r = env.client.post("/admin/briefing/run", headers=ADMIN)
    assert r.status_code == 200 and env.push.notifications == []
    card = r.json()["card"]
    assert card["briefing_id"] == "2026-12-03" and card["speak"] == BRIEFING_HI

    env.client.post("/admin/briefing/run?farmer=demo_ramesh&push=true", headers=ADMIN)
    assert len(env.push.notifications) == 1
    assert env.client.post("/admin/briefing/run").status_code == 401
    assert env.client.post("/admin/briefing/run?farmer=nobody", headers=ADMIN).status_code == 404


async def test_today_generates_once_then_returns_the_stored_briefing(env):
    h = {"Authorization": "Bearer good"}
    first = env.client.post("/v1/briefings/today", headers=h).json()
    assert first["card"]["speak"] == BRIEFING_HI
    assert first["audio_path"] == "briefings/demo_ramesh/2026-12-03.mp3"
    assert env.client.post("/v1/briefings/today", headers=h).json() == first
    assert len(env.tts.calls) == 1 and env.push.notifications == []
    assert env.client.post("/v1/briefings/today").status_code == 401
    bad = {"Authorization": "Bearer bad"}
    assert env.client.post("/v1/briefings/today", headers=bad).status_code == 401


async def test_briefing_card_validates_against_the_protocol_schema(env):
    import json
    from pathlib import Path

    import jsonschema

    env.client.post("/internal/jobs/briefing")
    card = env.client.post("/v1/briefings/today", headers={"Authorization": "Bearer good"}).json()[
        "card"
    ]
    schema = json.loads((Path(__file__).parents[4] / "protocol/cards.schema.json").read_text())
    jsonschema.validate(card, {"$ref": "#/$defs/briefing", "$defs": schema["$defs"]})


class BrokenTts:
    async def synthesize(self, text, locale):
        raise RuntimeError("tts quota")


class BrokenAudio:
    async def put(self, path, data):
        raise RuntimeError("bucket gone")


@pytest.mark.parametrize("broken", ["tts", "audio"])
async def test_tts_or_storage_failure_degrades_to_a_text_only_briefing(env, broken):
    if broken == "tts":
        env.deps.tts = BrokenTts()
    else:
        env.deps.audio = BrokenAudio()
    assert env.client.post("/internal/jobs/briefing").json() == {"farmers": ["demo_ramesh"]}
    b = await env.store.get_briefing("demo_ramesh", "2026-12-03")
    assert b.text == BRIEFING_HI and b.audio_path is None
    assert len(await env.store.list_feed("demo_ramesh")) == 1
    assert len(env.push.notifications) == 1


def test_briefing_card_as_of_is_ist_when_the_store_returns_utc():
    # Firestore hands generated_at back in UTC; the protocol wants +05:30 (found in emulator QA).
    from datetime import UTC, date

    from sarathi.jobs.briefing import briefing_card
    from sarathi.store.models import Briefing

    b = Briefing(date=date(2026, 12, 6), generated_at=datetime(2026, 12, 6, 0, 30, tzinfo=UTC))

    assert briefing_card(b)["as_of"] == "2026-12-06T06:00:00+05:30"
