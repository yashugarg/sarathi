"""Onboarding (ticket 17): scripted conversation through the gateway, plus registry-level cases."""

import pytest
from starlette.testclient import TestClient

from sarathi.agents import profile
from sarathi.coordinator.coordinator import Coordinator
from sarathi.coordinator.gate import ConfirmGate
from sarathi.coordinator.prompt import build_system_instruction
from sarathi.coordinator.registry import ToolContext, ToolRegistry
from sarathi.gateway.live import LiveDeps
from sarathi.main import create_app
from sarathi.store.memory import memory_store
from sarathi.store.models import Farmer, Mandi
from sarathi.voice import ToolCall
from sarathi.voice.fake import FakeVoiceProvider
from tests.unit.coordinator.support import Clock, FakeVerifier

FARMER = "demo_ramesh"
START = {
    "type": "session.start", "id": "c-001", "ts": "2026-11-20T06:30:00+05:30",
    "mode": "onboarding", "client_version": "0.1.0+1", "screen": "onboarding", "locale": "hi",
}  # fmt: skip
END = {"type": "session.end", "id": "c-099", "ts": "2026-11-20T06:31:00+05:30"}


async def make_store():
    store = memory_store()
    await store.put_farmer(Farmer(id=FARMER, name=""))
    for mid, hi, en, district in (
        ("dewas", "देवास", "Dewas", "Dewas"),
        ("indore", "इंदौर", "Indore", "Indore"),
    ):
        await store.put_mandi(
            Mandi(id=mid, names={"hi": hi, "en": en}, district=district, state="MP",
                  agmarknet_market=en)
        )  # fmt: skip
    return store


class Env:
    def __init__(self, store):
        self.store, self.clock = store, Clock()
        self.registry = ToolRegistry([profile.AGENT])
        self.gate = ConfirmGate(store, FARMER, "hi", self.clock)

    async def call(self, name, args=None):
        ctx = ToolContext(FARMER, "s1", "hi", self.clock(), self.store, self.gate)

        async def late(_):
            raise AssertionError("late delivery")

        return await self.registry.call(ctx, name, args or {}, late)


@pytest.fixture
async def env():
    return Env(await make_store())


def tc(cid, tool, /, **args):
    return ToolCall(cid, tool, args)


async def test_scripted_onboarding_through_gateway_saves_the_farmer_doc(env):
    script = [
        tc("c1", "onboarding_next"),
        tc("c2", "record_consent"),
        tc("c3", "update_profile", name="रमेश", locale="hi"),
        tc("c4", "update_profile", village="सोनकच्छ", district="Dewas"),
        tc("c5", "update_profile", crops=[{"crop": "soybean", "area": 5, "unit": "bigha"}]),
        tc("c6", "update_profile", skip=["plots"], mandi_ids=["dewas", "nowhere"]),
        tc("c7", "update_profile", workers=["रामू"], dealer="शर्मा खाद भंडार"),
    ]
    provider = FakeVoiceProvider(script)
    coord = Coordinator(env.store, [profile.AGENT], now=env.clock)
    app = create_app(
        LiveDeps(verifier=FakeVerifier(), provider=provider, tools=coord, now=env.clock)
    )
    with TestClient(app) as client:
        with client.websocket_connect("/v1/live", headers={"Authorization": "Bearer good"}) as ws:
            ws.send_json(START)
            ws.receive_json()
            ws.send_bytes(b"\x00" * 1280)
            msgs = []
            # card frames can trail the last tool result, so read until both have arrived
            for _ in range(60):
                if sum(m["type"] == "card" for m in msgs) >= 2:
                    break
                msgs.append(ws.receive_json())
            ws.send_json(END)

    results = {cid: r for cid, _, r in provider.sessions[0].tool_results}
    assert results["c1"]["step"] == "consent"
    assert results["c5"]["crops_saved"] == [{"crop": "soybean", "acres": 1.25}]  # 5 bigha, Dewas
    assert results["c6"]["unknown_mandis"] == ["nowhere"]
    assert results["c7"]["step"] == "done"

    farmer = await env.store.get_farmer(FARMER)
    assert (farmer.name, farmer.village, farmer.district) == ("रमेश", "सोनकच्छ", "Dewas")
    assert (farmer.main_crop, farmer.mandi_ids) == ("soybean", ["dewas"])
    assert farmer.consent is not None and farmer.consent.version
    plots = await env.store.list_plots(FARMER)
    assert [(p.area_acres, p.crop_by_season) for p in plots] == [(1.25, {"current": "soybean"})]
    parties = sorted(p.name for p in await env.store.list_parties(FARMER))
    assert parties == ["रामू", "शर्मा खाद भंडार"]
    cards = [m for m in msgs if m["type"] == "card"]
    assert [m["card_type"] for m in cards] == ["notice", "profile"]


async def test_nothing_is_saved_before_consent(env):
    r = await env.call("update_profile", {"name": "रमेश"})
    assert r.for_model["error"] == "consent_needed"
    assert r.card.payload["notice_kind"] == "consent"
    assert (await env.store.get_farmer(FARMER)).name == ""


async def test_restart_resumes_at_first_missing_step(env):
    await env.call("record_consent")
    await env.call("update_profile", {"name": "रमेश", "locale": "hi"})
    again = Env(env.store)  # a new Session on the same store
    assert (await again.call("onboarding_next")).for_model["step"] == "location"
    await again.call("update_profile", {"skip": ["location"]})
    assert (await again.call("onboarding_next")).for_model["step"] == "crops"


async def test_bigha_in_unknown_district_asks_for_the_factor_then_converts(env):
    await env.call("record_consent")
    crops = [{"crop": "wheat", "area": 3, "unit": "bigha"}]
    r = await env.call("update_profile", {"district": "Bhopal", "crops": crops})
    assert r.for_model["error"] == "need_bigha_factor"
    assert await env.store.list_plots(FARMER) == []
    r = await env.call("update_profile", {"crops": crops, "bigha_acres_factor": 0.5})
    assert r.for_model["crops_saved"] == [{"crop": "wheat", "acres": 1.5}]


async def test_permission_notice_card(env):
    r = await env.call("request_permission", {"permission": "camera"})
    assert r.card.payload["params"] == {"permission": "camera"}


def test_onboarding_prompt_only_in_onboarding_mode():
    on = build_system_instruction("hi", {}, [profile.AGENT], "onboarding")
    talk = build_system_instruction("hi", {}, [profile.AGENT], "talk")
    assert "onboarding_next" in on and "onboarding_next" not in talk
