"""HLD 15.1 end to end: gateway WebSocket, coordinator and Hisaab, scripted by FakeVoiceProvider."""

from datetime import datetime, timedelta

import pytest
from starlette.testclient import TestClient

from sarathi.agents import hisaab
from sarathi.coordinator.coordinator import Coordinator, Timing
from sarathi.gateway.live import LiveDeps
from sarathi.main import create_app
from sarathi.voice import Caption, ToolCall, TurnComplete
from sarathi.voice.fake import FakeVoiceProvider
from tests.unit.agents.hisaab.support import FARMER, seeded_store
from tests.unit.coordinator.support import Clock, FakeVerifier

AUTH = {"Authorization": "Bearer good"}
START = {
    "type": "session.start", "id": "c-001", "ts": "2026-11-20T06:30:00+05:30",
    "mode": "talk", "client_version": "0.1.0+1", "screen": "home", "locale": "hi",
}  # fmt: skip
END = {"type": "session.end", "id": "c-099", "ts": "2026-11-20T06:31:00+05:30"}


class Env:
    def __init__(self, store):
        self.store, self.clock = store, Clock()

    def _with(self, provider):
        coord = Coordinator(
            self.store, [hisaab.AGENT], now=self.clock,
            timing=Timing(confirm_wait_s=0.1, confirm_settle_s=0.01),
        )  # fmt: skip
        return create_app(
            LiveDeps(verifier=FakeVerifier(), provider=provider, tools=coord, now=self.clock)
        )


@pytest.fixture
async def env():
    return Env(await seeded_store())


def recv(ws, n):
    return [ws.receive_json() for _ in range(n)]


READBACK = [Caption("sarathi", "रामू को चार सौ रुपये पेशगी, सही है?", True), TurnComplete()]


def call(cid, name, **args):
    return ToolCall(cid, name, args)


def run(env, script, n_msgs):
    provider = FakeVoiceProvider(script)
    with TestClient(env._with(provider)) as client:
        with client.websocket_connect("/v1/live", headers=AUTH) as ws:
            ws.send_json(START)
            ws.receive_json()
            ws.send_bytes(b"\x00" * 1280)
            msgs = recv(ws, n_msgs)
            ws.send_json(END)
    return provider.sessions[0], msgs


async def test_draft_clarify_amend_amend_400_confirm_makes_one_entry_of_400(env):
    script = [
        call("c1", "hisaab_draft", party="रामू", amount_rupees=500),  # kind missing
        call("c2", "hisaab_amend", kind="labour_advance"),
        Caption("farmer", "नहीं, 400 था", True),
        call("c3", "hisaab_amend", amount_rupees=400),
        *READBACK,
        Caption("farmer", "हाँ", True),
        call("c4", "hisaab_confirm"),
    ]
    session, msgs = run(env, script, 3 + 3 + 1 + 3 + 2 + 1 + 3)

    results = {cid: r for cid, _, r in session.tool_results}
    assert results["c1"]["missing"] == ["kind"] and results["c1"]["speak"] == "पेशगी या मजदूरी?"
    assert [results[c]["card_version"] for c in ("c1", "c2", "c3")] == [1, 2, 3]
    assert results["c4"]["numbers"] == [40000, 200000]

    cards = [m for m in msgs if m["type"] == "card"]
    assert [c["card_type"] for c in cards] == ["entry_confirm"] * 3 + ["entry_saved"]
    assert cards[1]["replaces"] == cards[0]["card_id"] == cards[2]["replaces"]
    saved = cards[3]["payload"]
    assert (saved["amount_paise"], saved["balance_paise"]) == (40000, 200000)
    window = datetime.fromisoformat(saved["undo_until"]) - datetime.fromisoformat(saved["as_of"])
    assert window == timedelta(seconds=10)  # H-3

    entries = await env.store.list_entries(FARMER)
    assert [e.amount_paise for e in entries] == [40000]  # one Entry, of ₹400
    assert (await env.store.get_balance(FARMER, "ramu")).balance_paise == 200000


async def test_confirm_without_any_farmer_turn_is_refused_with_haan_bolie(env):
    script = [
        call("c1", "hisaab_draft", kind="labour_advance", party="रामू", amount_rupees=400),
        *READBACK,
        call("c2", "hisaab_confirm"),
    ]
    session, _ = run(env, script, 3 + 2 + 2)
    result = session.tool_results[1][2]
    assert result["status"] == "needs_farmer_yes"
    assert result["speak"] == "हाँ बोलिए या बटन दबाइए"
    assert await env.store.list_entries(FARMER) == []


async def test_confirm_after_nahin_is_refused(env):
    script = [
        call("c1", "hisaab_draft", kind="labour_advance", party="रामू", amount_rupees=400),
        *READBACK,
        Caption("farmer", "नहीं", True),
        call("c2", "hisaab_confirm"),
    ]
    session, _ = run(env, script, 3 + 2 + 1 + 2)
    assert session.tool_results[1][2]["status"] == "rejected"
    assert await env.store.list_entries(FARMER) == []


async def test_two_ramus_clarify_card_then_tap_choose_resolves_it():
    env = Env(await seeded_store(two_ramus=True))
    provider = FakeVoiceProvider(
        [call("c1", "hisaab_draft", kind="labour_advance", party="रामू", amount_rupees=400)]
    )
    with TestClient(env._with(provider)) as client:
        with client.websocket_connect("/v1/live", headers=AUTH) as ws:
            ws.send_json(START)
            ws.receive_json()
            ws.send_bytes(b"\x00" * 1280)
            _, clarify, _ = recv(ws, 3)
            assert clarify["card_type"] == "clarify"
            assert {o["value"] for o in clarify["payload"]["options"]} == {
                "ramu_patel",
                "ramu_yadav",
            }
            ws.send_json(
                {"type": "ui.action", "id": "c-006", "ts": "2026-11-20T06:30:05+05:30",
                 "card_id": clarify["card_id"], "action": "choose", "value": "ramu_yadav"}
            )  # fmt: skip
            _, confirm, _ = recv(ws, 3)
            ws.send_json(END)
    assert confirm["card_type"] == "entry_confirm" and confirm["replaces"] == clarify["card_id"]
    assert confirm["payload"]["lines"][0]["party_name"] == "रामू यादव"


async def test_rest_tap_routes_confirm_and_undo_without_a_session(env):
    client = TestClient(env._with(FakeVoiceProvider()))
    ctx_draft = await _draft(env)
    r = client.post(f"/v1/drafts/{ctx_draft.id}:confirm", json={"card_version": 1}, headers=AUTH)
    assert r.status_code == 200 and r.json()["card_type"] == "entry_saved"
    entry_id = r.json()["payload"]["entry_id"]
    assert (await env.store.get_balance(FARMER, "ramu")).balance_paise == 200000

    undone = client.post(f"/v1/entries/{entry_id}:undo", headers=AUTH)
    assert undone.json()["card_type"] == "entry_voided"
    assert (await env.store.get_balance(FARMER, "ramu")).balance_paise == 240000


async def test_rest_rejects_a_stale_version_a_missing_token_and_cancels(env):
    client = TestClient(env._with(FakeVoiceProvider()))
    d = await _draft(env)
    stale = client.post(f"/v1/drafts/{d.id}:confirm", json={"card_version": 2}, headers=AUTH)
    assert stale.status_code == 409 and stale.json()["error"] == "rejected"
    assert client.post(f"/v1/drafts/{d.id}:confirm", json={"card_version": 1}).status_code == 401
    cancelled = client.post(f"/v1/drafts/{d.id}:cancel", headers=AUTH)
    assert cancelled.json()["card_type"] == "entry_cancelled"
    assert await env.store.list_entries(FARMER) == []


async def _draft(env):
    from sarathi.coordinator.coordinator import Coordinator

    coord = Coordinator(env.store, [hisaab.AGENT], now=env.clock)
    session = await coord.open_session(farmer_id=FARMER, session_id="x", locale="hi", mode="talk")
    await session.run(
        "hisaab_draft", {"kind": "labour_advance", "party": "रामू", "amount_rupees": 400}
    )
    (d,) = await env.store.open_drafts(FARMER, env.clock())
    return d
