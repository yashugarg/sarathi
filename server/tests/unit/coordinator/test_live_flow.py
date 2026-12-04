"""Gateway WebSocket + coordinator + confirm gate, driven by FakeVoiceProvider scripts."""

import pytest
from starlette.testclient import TestClient

from sarathi.gateway.live import _Sink
from sarathi.gateway.results import Card
from sarathi.voice import Caption, ToolCall, TurnComplete
from sarathi.voice.fake import FakeVoiceProvider, Sleep, Unawaited
from tests.unit.coordinator.support import Clock, app_for, coordinator, seeded_store

URL = "/v1/live"
AUTH = {"Authorization": "Bearer good"}
START = {
    "type": "session.start", "id": "c-001", "ts": "2026-11-20T06:30:00+05:30",
    "mode": "talk", "client_version": "0.1.0+1", "screen": "home", "locale": "hi",
}  # fmt: skip
END = {"type": "session.end", "id": "c-099", "ts": "2026-11-20T06:31:00+05:30"}
FARMER = "demo_ramesh"


def tap(card_id: str, version: int) -> dict:
    return {
        "type": "ui.action", "id": "c-050", "ts": "2026-11-20T06:30:30+05:30",
        "card_id": card_id, "action": "confirm", "card_version": version,
    }  # fmt: skip


def draft(rupees: int, call_id="c1") -> ToolCall:
    return ToolCall(call_id, "hisaab_draft", {"draft_id": "d1", "rupees": rupees})


def confirm(call_id="c2") -> ToolCall:
    return ToolCall(call_id, "hisaab_confirm", {"draft_id": "d1"})


class Env:
    def __init__(self, store, clock, coord):
        self.store, self.clock, self.coord = store, clock, coord

    def client(self, provider) -> TestClient:
        return TestClient(app_for(provider, self.coord, self.clock))

    async def entries(self):
        return await self.store.list_entries(FARMER)


@pytest.fixture
async def env():
    store, clock = await seeded_store(), Clock()
    return Env(store, clock, coordinator(store, clock))


def open_ws(client, ws_ctx=None):
    return client.websocket_connect(URL, headers=AUTH)


def recv(ws, n):
    return [ws.receive_json() for _ in range(n)]


def kinds(msgs):
    return [(m["type"], m.get("card_type") or m.get("state") or m.get("role")) for m in msgs]


def finish(ws):
    ws.send_json(END)
    assert ws.receive_json()["type"] == "session.closed"


async def test_tool_call_sends_card_to_app_and_compact_for_model_to_provider(env):
    provider = FakeVoiceProvider([draft(500)])
    with open_ws(env.client(provider)) as ws:
        ws.send_json(START)
        assert ws.receive_json()["type"] == "session.ready"
        ws.send_bytes(b"\x00" * 1280)
        msgs = recv(ws, 3)
        finish(ws)

    assert kinds(msgs) == [
        ("agent.status", "working"), ("card", "entry_confirm"), ("agent.status", "done"),
    ]  # fmt: skip
    assert msgs[1]["payload"]["total_paise"] == 50000
    assert provider.sessions[0].tool_results == [
        ("c1", "hisaab_draft", {"draft_id": "d1", "speak": "पूछिए"})
    ]


async def test_invalid_args_reach_the_model_as_a_typed_error_and_the_session_survives(env):
    provider = FakeVoiceProvider(
        [ToolCall("c1", "hisaab_draft", {"rupees": "x"}), ToolCall("c2", "nope", {})]
    )
    with open_ws(env.client(provider)) as ws:
        ws.send_json(START)
        ws.receive_json()
        ws.send_bytes(b"\x00" * 1280)
        recv(ws, 4)  # working/done around each call
        finish(ws)

    (_, _, first), (_, _, second) = provider.sessions[0].tool_results
    assert first["error"] == "invalid_args" and first["speak"]
    assert second["error"] == "unknown_tool"


async def test_confirm_arriving_800ms_before_the_haan_transcript_is_accepted(env):
    provider = FakeVoiceProvider(
        [
            draft(500),
            Caption("sarathi", "रामू को पेशगी, सही है?", True),
            TurnComplete(),
            Unawaited(confirm()),
            Sleep(0.8),
            Caption("farmer", "हाँ", True),
        ]
    )
    with open_ws(env.client(provider)) as ws:
        ws.send_json(START)
        ws.receive_json()
        ws.send_bytes(b"\x00" * 1280)
        msgs = recv(ws, 3 + 2 + 4)
        finish(ws)

    assert ("card", "entry_saved") in kinds(msgs)
    assert len(await env.entries()) == 1


async def test_no_transcript_within_1_5s_is_a_soft_needs_farmer_yes_and_tap_still_works(env):
    provider = FakeVoiceProvider([draft(500), Unawaited(confirm())])
    with open_ws(env.client(provider)) as ws:
        ws.send_json(START)
        ws.receive_json()
        ws.send_bytes(b"\x00" * 1280)
        recv(ws, 3 + 2)  # the confirm call answers after 1.5 s
        assert await env.entries() == []
        ws.send_json(tap("card-d1", 1))
        saved = recv(ws, 3)
        finish(ws)

    (_, _, _), (_, _, result) = provider.sessions[0].tool_results
    assert result["status"] == "needs_farmer_yes"
    assert ("card", "entry_saved") in kinds(saved)
    assert len(await env.entries()) == 1


async def test_reconnect_resends_the_card_then_haan_makes_one_entry(env):
    first = FakeVoiceProvider([draft(500)])
    with open_ws(env.client(first)) as ws:
        ws.send_json(START)
        ws.receive_json()
        ws.send_bytes(b"\x00" * 1280)
        recv(ws, 3)
        ws.close()  # connection dropped, no session.end

    second = FakeVoiceProvider([Caption("farmer", "हाँ जी", True), confirm()])
    with open_ws(env.client(second)) as ws:
        ws.send_json(START)
        ready, resent = recv(ws, 2)
        assert ready["type"] == "session.ready"
        assert (resent["type"], resent["card_type"], resent["card_id"]) == (
            "card", "entry_confirm", "card-d1",
        )  # fmt: skip
        ws.send_bytes(b"\x00" * 1280)
        msgs = recv(ws, 4)
        finish(ws)

    assert ("card", "entry_saved") in kinds(msgs)
    assert len(await env.entries()) == 1


async def test_wrong_spoken_number_triggers_correction_and_blocks_voice_confirm_but_not_tap(env):
    provider = FakeVoiceProvider(
        [
            draft(400),
            Caption("sarathi", "रामू को ₹500 लिखूँ?", True),
            TurnComplete(),
            Caption("farmer", "हाँ", True),
            confirm(),
        ]
    )
    with open_ws(env.client(provider)) as ws:
        ws.send_json(START)
        ws.receive_json()
        ws.send_bytes(b"\x00" * 1280)
        recv(ws, 3 + 2 + 1 + 2)  # draft, sarathi caption + turn.complete, farmer caption, confirm
        assert await env.entries() == []
        ws.send_json(tap("card-d1", 1))
        saved = recv(ws, 3)
        finish(ws)

    session = provider.sessions[0]
    assert session.texts[0].startswith("[correction] आपने ₹500 कहा")
    assert "₹400" in session.texts[0]
    assert session.tool_results[1][2]["status"] == "readback_failed"
    assert ("card", "entry_saved") in kinds(saved)
    assert [e.amount_paise for e in await env.entries()] == [40000]


async def test_correct_spoken_number_needs_no_correction(env):
    provider = FakeVoiceProvider(
        [draft(400), Caption("sarathi", "रामू को चार सौ रुपये लिखूँ?", True), TurnComplete()]
    )
    with open_ws(env.client(provider)) as ws:
        ws.send_json(START)
        ws.receive_json()
        ws.send_bytes(b"\x00" * 1280)
        recv(ws, 3 + 2)
        finish(ws)

    assert provider.sessions[0].texts == []


async def test_ui_speak_asks_the_model_to_read_the_card(env):
    provider = FakeVoiceProvider([draft(500)])
    with open_ws(env.client(provider)) as ws:
        ws.send_json(START)
        ws.receive_json()
        ws.send_bytes(b"\x00" * 1280)
        recv(ws, 3)
        ws.send_json(
            {
                "type": "ui.speak",
                "id": "c-060",
                "ts": "2026-11-20T06:30:30+05:30",
                "card_id": "card-d1",
            }
        )
        ws.send_json(
            {
                "type": "ui.speak",
                "id": "c-061",
                "ts": "2026-11-20T06:30:31+05:30",
                "card_id": "nope",
            }
        )
        err = ws.receive_json()
        finish(ws)

    assert provider.sessions[0].texts == ["[farmer asked to hear the card] Say this: रामू को पेशगी"]
    assert (err["type"], err["code"], err["recoverable"]) == ("error", "action_failed", True)


async def test_the_session_starts_with_the_prompt_and_registered_tools(env):
    provider = FakeVoiceProvider()
    with open_ws(env.client(provider)) as ws:
        ws.send_json(START)
        ws.receive_json()
        finish(ws)

    config = provider.sessions[0].config
    assert "Sarathi" in config.system_instruction and "रमेश ji" in config.system_instruction
    assert {t.name for t in config.tools} >= {"hisaab_draft", "hisaab_confirm"}


async def test_failed_card_send_is_not_a_tool_failure():
    class DeadConn:
        async def send(self, *a, **k):
            raise RuntimeError("socket gone")

    await _Sink(DeadConn(), None).card(Card("entry_cancelled", {}))  # must not raise
