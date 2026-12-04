"""GeminiLiveProvider with the google-genai client faked at its seam (no network)."""

import asyncio
import pathlib
import re
from contextlib import asynccontextmanager
from typing import Any

import pytest
from google.genai import types

from sarathi.voice.adk_live import GeminiLiveProvider
from sarathi.voice.provider import (
    AudioOut,
    Caption,
    Interrupted,
    ToolCall,
    ToolSpec,
    TurnComplete,
    VoiceConfig,
)


def msg(**kw: Any) -> types.LiveServerMessage:
    return types.LiveServerMessage(**kw)


def content(**kw: Any) -> types.LiveServerMessage:
    return msg(server_content=types.LiveServerContent(**kw))


class FakeLive:
    """One connection: `receive()` yields scripted messages, then blocks like a socket."""

    def __init__(self, script: list[Any]):
        self.script = list(script)
        self.sent: list[tuple[str, dict[str, Any]]] = []
        self.dead = False  # sends raise, like a closed websocket
        self.gate: asyncio.Event | None = None  # hold the script until set

    async def receive(self):
        while self.script:
            if self.gate is not None:
                await self.gate.wait()
            item = self.script.pop(0)
            if isinstance(item, Exception):
                raise item
            yield item
            if isinstance(item, types.LiveServerMessage) and item.server_content:
                if item.server_content.turn_complete:
                    return  # genai's receive() ends a pass at turn_complete
        await asyncio.Event().wait()

    async def send_realtime_input(self, **kw: Any) -> None:
        if self.dead:
            raise ConnectionError("socket closed")
        self.sent.append(("realtime", kw))

    async def send_tool_response(self, **kw: Any) -> None:
        if self.dead:
            raise ConnectionError("socket closed")
        self.sent.append(("tool", kw))


class FakeClient:
    def __init__(self, connections: list[FakeLive | Exception]):
        self.connections = list(connections)
        self.connects: list[types.LiveConnectConfig] = []
        self.aio = self
        self.live = self

    @asynccontextmanager
    async def connect(self, *, model: str, config: types.LiveConnectConfig):
        self.model = model
        self.connects.append(config)
        conn = self.connections.pop(0)
        if isinstance(conn, Exception):
            raise conn
        yield conn


CONFIG = VoiceConfig(
    session_id="s1",
    farmer_id="f1",
    mode="talk",
    locale="hi",
    system_instruction="तुम सारथी हो",
    tools=(ToolSpec("get_time", "Current time", {"type": "object", "properties": {}}),),
)


def provider(client: FakeClient, **kw: Any) -> GeminiLiveProvider:
    return GeminiLiveProvider(
        lambda: client, model="m-live", voice="Despina", backoff=(0, 0, 0), **kw
    )


async def take(session, n: int) -> list[Any]:
    out = []
    async with asyncio.timeout(2):
        async for ev in session.events():
            out.append(ev)
            if len(out) == n:
                break
    return out


async def test_config_enables_both_transcriptions_and_voice():
    client = FakeClient([FakeLive([])])
    session = await provider(client).open(CONFIG)
    cfg = client.connects[0]
    assert client.model == "m-live"
    assert cfg.input_audio_transcription is not None
    assert cfg.output_audio_transcription is not None
    assert cfg.session_resumption is not None
    assert cfg.context_window_compression is not None
    assert cfg.speech_config.voice_config.prebuilt_voice_config.voice_name == "Despina"
    assert cfg.system_instruction == "तुम सारथी हो"
    assert cfg.tools[0].function_declarations[0].name == "get_time"
    assert cfg.realtime_input_config is None
    await session.close()


async def test_hold_to_talk_disables_vad_and_sends_activity():
    live = FakeLive([])
    client = FakeClient([live])
    session = await provider(client, hold_to_talk=True).open(CONFIG)
    assert client.connects[0].realtime_input_config.automatic_activity_detection.disabled
    await session.send_activity(True)
    await session.send_activity(False)
    kinds = [list(kw)[0] for _, kw in live.sent]
    assert kinds == ["activity_start", "activity_end"]
    await session.close()


async def test_events_map_audio_captions_interrupt_turn_complete():
    audio = types.Content(
        parts=[types.Part(inline_data=types.Blob(data=b"\x01\x02", mime_type="audio/pcm"))]
    )
    script = [
        content(input_transcription=types.Transcription(text="हाँ", finished=True)),
        content(model_turn=audio),
        content(output_transcription=types.Transcription(text="ठीक है")),
        content(interrupted=True),
        content(output_transcription=types.Transcription(text="दोबारा", finished=False)),
        content(turn_complete=True),
    ]
    session = await provider(FakeClient([FakeLive(script)])).open(CONFIG)
    events = await take(session, 8)
    assert events == [
        Caption("farmer", "हाँ", True),
        AudioOut(b"\x01\x02"),
        Caption("sarathi", "ठीक है", False),
        Caption("sarathi", "", True),  # closed by the interruption
        Interrupted(),
        Caption("sarathi", "दोबारा", False),
        Caption("sarathi", "", True),
        TurnComplete(),
    ]
    await session.close()


async def test_open_farmer_caption_closes_when_model_starts_speaking():
    audio = types.Content(parts=[types.Part(inline_data=types.Blob(data=b"x"))])
    script = [
        content(input_transcription=types.Transcription(text="कितना")),
        content(model_turn=audio),
    ]
    session = await provider(FakeClient([FakeLive(script)])).open(CONFIG)
    assert await take(session, 3) == [
        Caption("farmer", "कितना", False),
        Caption("farmer", "", True),
        AudioOut(b"x"),
    ]
    await session.close()


async def test_tool_call_round_trip():
    live = FakeLive(
        [
            msg(
                tool_call=types.LiveServerToolCall(
                    function_calls=[
                        types.FunctionCall(id="c1", name="get_time", args={"tz": "IST"})
                    ]
                )
            )
        ]
    )
    session = await provider(FakeClient([live])).open(CONFIG)
    (call,) = await take(session, 1)
    assert call == ToolCall("c1", "get_time", {"tz": "IST"})
    await session.send_tool_result("c1", "get_time", {"speak": "तीन बजे हैं"})
    kind, kw = live.sent[0]
    (resp,) = kw["function_responses"]
    assert (kind, resp.id, resp.name, resp.response) == (
        "tool", "c1", "get_time", {"speak": "तीन बजे हैं"},
    )  # fmt: skip
    await session.close()


async def test_send_audio_text_use_expected_mime():
    live = FakeLive([])
    session = await provider(FakeClient([live])).open(CONFIG)
    await session.send_audio(b"\x00" * 4)
    await session.send_text("[context update] x")
    assert live.sent[0][1]["audio"].mime_type == "audio/pcm;rate=16000"
    assert live.sent[1][1] == {"text": "[context update] x"}
    await session.close()


async def test_go_away_reconnects_with_resumption_handle():
    first = FakeLive(
        [
            msg(session_resumption_update=types.LiveServerSessionResumptionUpdate(
                new_handle="h1", resumable=True)),
            msg(go_away=types.LiveServerGoAway(time_left="5s")),
        ]
    )  # fmt: skip
    second = FakeLive([content(turn_complete=True)])
    client = FakeClient([first, second])
    session = await provider(client).open(CONFIG)
    assert await take(session, 1) == [TurnComplete()]
    assert client.connects[1].session_resumption.handle == "h1"
    await session.close()


async def test_send_on_dead_socket_reconnects_and_session_continues():
    first, second = FakeLive([]), FakeLive([content(turn_complete=True)])
    client = FakeClient([first, second])
    session = await provider(client).open(CONFIG)
    first.dead = True
    await session.send_audio(b"\x00" * 4)  # frame dropped, no exception
    await session.send_text("hello")  # waits for the reconnect, retries once
    assert len(client.connects) == 2
    assert second.sent == [("realtime", {"text": "hello"})]
    await session.send_audio(b"\x01" * 4)  # audio flows again
    assert second.sent[-1][1]["audio"].data == b"\x01" * 4
    assert await take(session, 1) == [TurnComplete()]
    await session.close()


async def test_go_away_mid_reply_waits_for_turn_boundary():
    audio = types.Content(parts=[types.Part(inline_data=types.Blob(data=b"a"))])
    first = FakeLive(
        [
            content(model_turn=audio),
            msg(go_away=types.LiveServerGoAway(time_left="5s")),
            content(model_turn=audio),
            content(turn_complete=True),
        ]
    )
    client = FakeClient([first, FakeLive([])])
    session = await provider(client).open(CONFIG)
    assert await take(session, 3) == [AudioOut(b"a"), AudioOut(b"a"), TurnComplete()]
    for _ in range(50):
        if len(client.connects) == 2:
            break
        await asyncio.sleep(0.01)
    assert len(client.connects) == 2  # recycled only after the reply finished
    await session.close()


async def test_tool_result_after_reconnect_goes_as_text_not_stale_response():
    call = msg(
        tool_call=types.LiveServerToolCall(
            function_calls=[types.FunctionCall(id="c1", name="draft_entry", args={})]
        )
    )
    first = FakeLive([call, msg(go_away=types.LiveServerGoAway(time_left="5s"))])
    second = FakeLive([])
    client = FakeClient([first, second])
    session = await provider(client).open(CONFIG)
    (ev,) = await take(session, 1)
    assert isinstance(ev, ToolCall)
    for _ in range(50):
        if len(client.connects) == 2:
            break
        await asyncio.sleep(0.01)
    await session.send_tool_result("c1", "draft_entry", {"speak": "ड्राफ्ट बन गया"})
    kinds = [k for k, _ in second.sent]
    assert kinds == ["realtime"]  # no tool response with an unknown call id
    text = second.sent[0][1]["text"]
    assert "draft_entry" in text and "ड्राफ्ट बन गया" in text
    await session.close()


async def test_tool_result_send_that_hits_a_drop_goes_as_text_to_new_session():
    call = msg(
        tool_call=types.LiveServerToolCall(
            function_calls=[types.FunctionCall(id="c1", name="draft_entry", args={})]
        )
    )
    first, second = FakeLive([call]), FakeLive([])
    client = FakeClient([first, second])
    session = await provider(client).open(CONFIG)
    await take(session, 1)
    first.dead = True
    await session.send_tool_result("c1", "draft_entry", {"speak": "ड्राफ्ट बन गया"})
    assert [k for k, _ in second.sent] == ["realtime"]
    assert "draft_entry" in second.sent[0][1]["text"]
    await session.close()


async def test_cancelled_tool_call_result_is_dropped():
    first = FakeLive(
        [
            msg(
                tool_call=types.LiveServerToolCall(
                    function_calls=[types.FunctionCall(id="c1", name="t", args={})]
                )
            ),
            msg(tool_call_cancellation=types.LiveServerToolCallCancellation(ids=["c1"])),
        ]
    )
    session = await provider(FakeClient([first])).open(CONFIG)
    await take(session, 1)
    await asyncio.sleep(0.02)
    await session.send_tool_result("c1", "t", {"speak": "x"})
    assert first.sent == []
    await session.close()


async def test_dropped_socket_resumes_then_gives_up_loudly():
    first = FakeLive([ConnectionError("boom")])
    client = FakeClient([first, OSError("a"), OSError("b"), OSError("c")])
    session = await provider(client).open(CONFIG)
    with pytest.raises(ConnectionError, match="could not be resumed"):
        await take(session, 1)


async def test_open_failure_raises():
    with pytest.raises(OSError):
        await provider(FakeClient([OSError("no route")])).open(CONFIG)


async def test_close_ends_events_and_is_idempotent():
    session = await provider(FakeClient([FakeLive([])])).open(CONFIG)
    await session.close()
    await session.close()
    assert await take(session, 1) == []


def test_only_voice_and_integrations_import_genai_or_adk():
    root = pathlib.Path(__file__).parents[3] / "sarathi"
    pat = re.compile(
        r"^\s*(from|import)\s+google\.(genai|adk)|^\s*from\s+google\s+import\s+genai", re.M
    )
    offenders = [
        str(p.relative_to(root))
        for p in root.rglob("*.py")
        if p.relative_to(root).parts[0] not in ("voice", "integrations")
        and pat.search(p.read_text())
    ]
    assert offenders == []


@pytest.mark.live
async def test_live_hindi_round_trip_calls_get_time():
    """Needs GOOGLE_API_KEY (+ GOOGLE_GENAI_USE_VERTEXAI=FALSE) or Vertex ADC; pytest -m live."""
    from sarathi.settings import Settings

    p = GeminiLiveProvider.from_settings(Settings())
    session = await p.open(CONFIG)
    called, audio, captions = [], 0, []
    try:
        await session.send_text("नमस्ते! अभी समय क्या हुआ है? get_time टूल से देखो।")
        async with asyncio.timeout(30):
            async for ev in session.events():
                if isinstance(ev, ToolCall):
                    called.append(ev.name)
                    await session.send_tool_result(ev.call_id, ev.name, {"speak": "तीन बजे हैं"})
                elif isinstance(ev, AudioOut):
                    audio += len(ev.pcm)
                elif isinstance(ev, Caption) and ev.role == "sarathi":
                    captions.append(ev.text)
                elif isinstance(ev, TurnComplete) and called:
                    break
    finally:
        await session.close()
    assert called == ["get_time"]
    assert audio > 0
    assert "".join(captions).strip()
