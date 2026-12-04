from datetime import datetime
from pathlib import Path

import pytest
from pydantic import BaseModel
from starlette.testclient import TestClient
from starlette.websockets import WebSocketDisconnect

from sarathi.coordinator.coordinator import Coordinator
from sarathi.coordinator.registry import Agent, ToolDef
from sarathi.gateway.auth import AuthError
from sarathi.gateway.live import WS_AUTH_FAILED, LiveDeps
from sarathi.gateway.protocol import parse_server_message
from sarathi.gateway.results import IST, Card, ToolResult
from sarathi.main import create_app
from sarathi.store.memory import memory_store
from sarathi.voice import AudioOut, Caption, Interrupted, ToolCall, TurnComplete
from sarathi.voice.fake import FakeVoiceProvider

END = {"type": "session.end", "id": "c-099", "ts": "2026-11-20T06:31:00+05:30"}
START = {
    "type": "session.start", "id": "c-001", "ts": "2026-11-20T06:30:00+05:30",
    "mode": "talk", "client_version": "0.1.0+1", "screen": "home", "locale": "hi",
}  # fmt: skip
URL = "/v1/live"
AUTH = {"Authorization": "Bearer good"}


class FakeVerifier:
    async def verify(self, token: str) -> str:
        if token != "good":
            raise AuthError("bad token")
        return "demo_ramesh"


def finish(ws) -> None:
    """End from our side: TestClient cancels the app the moment the client just leaves."""
    ws.send_json(END)
    assert ws.receive_json()["type"] == "session.closed"


def client(provider, **deps) -> TestClient:
    deps.setdefault("tools", Coordinator(memory_store()))
    return TestClient(create_app(LiveDeps(verifier=FakeVerifier(), provider=provider, **deps)))


def test_scripted_turn_comes_out_in_order_with_tool_roundtrip():
    def clock():
        return datetime(2026, 11, 20, 6, 30, tzinfo=IST)

    provider = FakeVoiceProvider(
        [
            Caption("farmer", "समय क्या हुआ", True),
            ToolCall("call-1", "get_time", {}),
            AudioOut(b"\x01\x02" * 4),
            Caption("sarathi", "अभी 06:30 बजे हैं", True),
            TurnComplete(),
        ]
    )
    with client(
        provider, tools=Coordinator(memory_store(), now=clock), now=clock
    ).websocket_connect(URL, headers=AUTH) as ws:
        ws.send_json(START)
        assert parse_server_message(ws.receive_json()).type == "session.ready"
        ws.send_bytes(b"\x00" * 1280)

        msgs = [ws.receive_json() for _ in range(3)]
        audio = ws.receive_bytes()
        msgs += [ws.receive_json() for _ in range(2)]
        finish(ws)

    parsed = [parse_server_message(m) for m in msgs]
    assert [(m.type, getattr(m, "state", None)) for m in parsed] == [
        ("caption", None), ("agent.status", "working"), ("agent.status", "done"),
        ("caption", None), ("turn.complete", None),
    ]  # fmt: skip
    assert audio == b"\x01\x02" * 4
    session = provider.sessions[0]
    assert session.audio == [b"\x00" * 1280]
    assert session.config.farmer_id == "demo_ramesh"
    assert session.tool_results == [
        ("call-1", "get_time", {"time": "06:30", "speak": "अभी समय 06:30 है"})
    ]


@pytest.mark.parametrize(
    "headers", [{}, {"Authorization": "Bearer bad"}, {"Authorization": "Basic x"}]
)
def test_missing_or_invalid_token_gets_auth_error_and_close(headers):
    with client(FakeVoiceProvider()).websocket_connect(URL, headers=headers) as ws:
        err = parse_server_message(ws.receive_json())
        assert (err.type, err.code, err.recoverable) == ("error", "unauthenticated", False)
        with pytest.raises(WebSocketDisconnect) as closed:
            ws.receive_json()
        assert closed.value.code == WS_AUTH_FAILED


def test_token_in_query_string_is_not_accepted():
    # Cloud Run logs full URLs, so a query token would leak into logs.
    with client(FakeVoiceProvider()).websocket_connect("/v1/live?token=good") as ws:
        assert ws.receive_json()["code"] == "unauthenticated"


def test_bearer_header_is_accepted():
    with client(FakeVoiceProvider()).websocket_connect(URL, headers=AUTH) as ws:
        ws.send_json(START)
        assert ws.receive_json()["type"] == "session.ready"
        finish(ws)


def test_binary_first_frame_is_a_bad_message_error():
    with client(FakeVoiceProvider()).websocket_connect(URL, headers=AUTH) as ws:
        ws.send_bytes(b"\x00" * 1280)
        assert parse_server_message(ws.receive_json()).code == "bad_message"


class NoArgs(BaseModel):
    pass


async def cancel(ctx, args):
    return ToolResult(
        {"speak": "ठीक है"},
        Card(
            "entry_cancelled",
            {
                "speak": "ठीक है, यह एंट्री रद्द कर दी।",
                "as_of": "2026-11-20T06:00:00+05:30",
                "source": "ledger",
                "draft_id": "draft-01",
            },
            card_id="card-1",
        ),
    )


async def boom(ctx, args):
    raise RuntimeError("db down")


class CardTools(Coordinator):
    def __init__(self):
        agent = Agent(
            "hisaab",
            Path("."),
            tools=(
                ToolDef("cancel", "c", NoArgs, cancel, "write"),
                ToolDef("boom", "b", NoArgs, boom),
            ),
        )
        super().__init__(memory_store(), [agent])


def test_tool_card_is_sent_between_agent_status_frames():
    provider = FakeVoiceProvider([ToolCall("c1", "cancel", {})])
    with client(provider, tools=CardTools()).websocket_connect(URL, headers=AUTH) as ws:
        ws.send_json(START)
        ws.receive_json()
        ws.send_bytes(b"\x00" * 1280)
        msgs = [parse_server_message(ws.receive_json()) for _ in range(3)]
        finish(ws)
    assert [(m.type, getattr(m, "agent", None), getattr(m, "state", None)) for m in msgs[::2]] == [
        ("agent.status", "hisaab", "working"),
        ("agent.status", "hisaab", "done"),
    ]
    assert (msgs[1].type, msgs[1].card_id, msgs[1].card_type) == (
        "card",
        "card-1",
        "entry_cancelled",
    )


def test_raising_tool_gives_the_model_an_error_and_keeps_the_session():
    provider = FakeVoiceProvider([ToolCall("c1", "boom", {}), Interrupted()])
    with client(provider, tools=CardTools()).websocket_connect(URL, headers=AUTH) as ws:
        ws.send_json(START)
        ws.receive_json()
        ws.send_bytes(b"\x00" * 1280)
        types = [ws.receive_json()["type"] for _ in range(3)]
        finish(ws)
    assert types == ["agent.status", "agent.status", "interrupted"]
    assert provider.sessions[0].tool_results == [
        ("c1", "boom", {"error": "tool_failed", "speak": "यह काम नहीं हो पाया, फिर से कहिए"})
    ]


def test_interrupted_reaches_the_client():
    with client(FakeVoiceProvider([Interrupted()])).websocket_connect(URL, headers=AUTH) as ws:
        ws.send_json(START)
        ws.receive_json()
        ws.send_bytes(b"\x00" * 1280)
        assert parse_server_message(ws.receive_json()).type == "interrupted"
        finish(ws)


def test_idle_without_audio_closes_the_session():
    provider = FakeVoiceProvider()
    with client(provider, idle_seconds=0.2).websocket_connect(URL, headers=AUTH) as ws:
        ws.send_json(START)
        ws.receive_json()
        closed = parse_server_message(ws.receive_json())
        assert (closed.type, closed.reason) == ("session.closed", "idle_timeout")
    assert provider.sessions[0].closed


def test_session_end_closes_with_session_closed():
    provider = FakeVoiceProvider()
    with client(provider).websocket_connect(URL, headers=AUTH) as ws:
        ws.send_json(START)
        ws.receive_json()
        ws.send_json(END)
        assert ws.receive_json()["reason"] == "client_end"
    assert provider.sessions[0].closed


def test_first_message_must_be_session_start():
    with client(FakeVoiceProvider()).websocket_connect(URL, headers=AUTH) as ws:
        ws.send_json({"type": "ping", "id": "c-001", "ts": "2026-11-20T06:30:00+05:30"})
        assert parse_server_message(ws.receive_json()).code == "bad_message"


def test_provider_open_failure_becomes_a_recoverable_hindi_error():
    with client(FakeVoiceProvider(fail_open=True)).websocket_connect(URL, headers=AUTH) as ws:
        ws.send_json(START)
        err = parse_server_message(ws.receive_json())
        assert (err.code, err.recoverable) == ("upstream_unavailable", True)
        assert err.message == "अभी जवाब नहीं मिल रहा, फिर से पूछिए"
