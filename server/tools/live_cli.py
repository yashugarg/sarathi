"""Spike: talk to the real Gemini Live model through our adapter (ticket 09b). For a human to run.

  cd server
  # AI Studio (synthetic data only):  put GOOGLE_API_KEY in .env.local, then
  GOOGLE_GENAI_USE_VERTEXAI=FALSE uv run python tools/live_cli.py --wav ../evals/audio/x.wav
  # Vertex (after `gcloud auth application-default login`):
  GOOGLE_GENAI_USE_VERTEXAI=TRUE uv run python tools/live_cli.py
  # Mic needs: uv run --with sounddevice python tools/live_cli.py
  # Add LIVE_MODEL=... to try another model; --hold-to-talk to test manual activity.

Server mode (through our /v1/live WebSocket, protocol/ messages; use for Cloud Run):
  uv run python tools/live_cli.py --ws wss://HOST/v1/live --token "$ID_TOKEN" --wav x.wav
  # or locally: --ws ws://127.0.0.1:8080/v1/live (make dev with the Auth emulator)
  ID_TOKEN is a Firebase ID token whose farmer_id claim is bound (HLD section 9). Obtain one for
  a test user: Auth emulator (:9099) accounts:signInWithPassword REST call, or on the real
  project the Firebase Auth REST API with the web API key. SARATHI_ID_TOKEN is read when
  --token is omitted. Activity start/end frames are sent around WAV/mic audio.

Prints captions, tool calls and the time to first audio. Replies are saved to reply.wav
(PCM16 24 kHz mono) or played if sounddevice is available. Audio is never logged.
"""

import argparse
import asyncio
import json
import os
import time
import uuid
import wave
from datetime import datetime, timedelta, timezone

from sarathi.settings import Settings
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

CHUNK = 1280  # 40 ms at 16 kHz PCM16


async def feed_wav(session, path: str) -> None:
    with wave.open(path) as w:
        assert (w.getframerate(), w.getnchannels(), w.getsampwidth()) == (16000, 1, 2), (
            "WAV must be 16 kHz mono PCM16"
        )
        while data := w.readframes(CHUNK // 2):
            await session.send_audio(data)
            await asyncio.sleep(0.04)
    await session.send_audio(b"\x00" * CHUNK * 25)  # trailing silence so VAD ends the turn


async def feed_mic(session, hold: bool) -> None:
    import sounddevice as sd  # optional dependency, spike only

    loop = asyncio.get_running_loop()
    q: asyncio.Queue[bytes] = asyncio.Queue()
    with sd.RawInputStream(
        samplerate=16000, channels=1, dtype="int16", blocksize=CHUNK // 2,
        callback=lambda d, *_: loop.call_soon_threadsafe(q.put_nowait, bytes(d)),
    ):  # fmt: skip
        if hold:
            await asyncio.to_thread(input, "Enter = start talking, Enter again = stop ")
            await session.send_activity(True)
            stopper = asyncio.create_task(asyncio.to_thread(input))
            while not stopper.done():
                await session.send_audio(await q.get())
            await session.send_activity(False)
        while True:
            await session.send_audio(await q.get())


def _msg(type_: str, **fields) -> str:
    ist = timezone(timedelta(hours=5, minutes=30))
    ts = datetime.now(ist).isoformat(timespec="seconds")
    return json.dumps({"type": type_, "id": uuid.uuid4().hex[:8], "ts": ts, **fields})


class WsSession:
    """Adapts a /v1/live socket to the send_audio/send_activity the feeders use."""

    def __init__(self, ws) -> None:
        self.ws = ws

    async def send_audio(self, pcm: bytes) -> None:
        await self.ws.send(pcm)

    async def send_activity(self, start: bool) -> None:
        await self.ws.send(_msg("activity.start" if start else "activity.end"))


async def ws_main(args) -> None:
    import websockets  # in the server's dependencies

    token = args.token or os.environ.get("SARATHI_ID_TOKEN")
    if not token:
        raise SystemExit("--token or SARATHI_ID_TOKEN required with --ws")
    sent_at = time.monotonic()
    first_audio: float | None = None
    headers = {"Authorization": f"Bearer {token}"}
    async with websockets.connect(args.ws, additional_headers=headers) as ws:
        start = _msg("session.start", mode="talk", client_version="cli", screen="home", locale="hi")
        await ws.send(start)
        session = WsSession(ws)
        feeder = None
        if args.text:
            print("--text is not part of the app protocol; use --wav or mic")
            await ws.send(_msg("session.end"))
            try:
                async with asyncio.timeout(5):
                    async for frame in ws:
                        if not isinstance(frame, bytes) and json.loads(frame).get("type") == (
                            "session.closed"
                        ):
                            break
            except TimeoutError:
                pass
            return
        elif args.wav:

            async def wav() -> None:
                await session.send_activity(True)
                await feed_wav(session, args.wav)
                await session.send_activity(False)

            feeder = asyncio.create_task(wav())
        else:
            feeder = asyncio.create_task(feed_mic(session, args.hold_to_talk))
        try:
            async for frame in ws:
                t = f"{time.monotonic() - sent_at:6.2f}s"
                if isinstance(frame, bytes):
                    if first_audio is None:
                        first_audio = time.monotonic() - sent_at
                        print(f"{t} first audio")
                    continue
                m = json.loads(frame)
                kind = m.get("type")
                if kind == "caption":
                    print(f"{t} caption[{m['role']}]{'*' if m['final'] else ''} {m['text']!r}")
                elif kind == "card":
                    body = json.dumps(m["payload"], ensure_ascii=False)
                    print(f"{t} card {m['card_type']} {body}")
                elif kind == "agent.status":
                    print(f"{t} agent.status {m.get('agent')} {m.get('state')}")
                else:
                    print(f"{t} {kind} {m.get('code', '')}")
                if kind == "turn.complete" and args.wav:
                    break
                if kind == "error" and not m.get("recoverable", True):
                    break
        finally:
            if feeder:
                feeder.cancel()
            await ws.send(_msg("session.end"))
            print(f"time to first audio: {first_audio}")


async def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--wav", help="16 kHz mono PCM16 WAV; default is the microphone")
    ap.add_argument("--text", help="send a text turn instead of audio")
    ap.add_argument("--hold-to-talk", action="store_true")
    ap.add_argument("--ws", help="our /v1/live URL: test the server, not the provider directly")
    ap.add_argument("--token", help="Firebase ID token for --ws")
    args = ap.parse_args()
    if args.ws:
        await ws_main(args)
        return

    settings = Settings(live_hold_to_talk=args.hold_to_talk)
    print(f"model={settings.live_model} vertex={settings.google_genai_use_vertexai}")
    provider = GeminiLiveProvider.from_settings(settings)
    config = VoiceConfig(
        session_id="spike",
        farmer_id="spike",
        mode="talk",
        locale="hi",
        system_instruction="तुम सारथी हो, किसानों की मदद करने वाला हिंदी सहायक। छोटे जवाब दो। "
        "समय पूछे तो get_time टूल बुलाओ।",
        tools=(ToolSpec("get_time", "Current time in India"),),
    )
    session = await provider.open(config)
    pcm = bytearray()
    sent_at = time.monotonic()
    first_audio: float | None = None
    feeder = None
    if args.text:
        await session.send_text(args.text)
    elif args.wav:
        feeder = asyncio.create_task(feed_wav(session, args.wav))
    else:
        feeder = asyncio.create_task(feed_mic(session, args.hold_to_talk))
    try:
        async for ev in session.events():
            t = f"{time.monotonic() - sent_at:6.2f}s"
            match ev:
                case AudioOut(pcm=data):
                    if first_audio is None:
                        first_audio = time.monotonic() - sent_at
                        print(f"{t} first audio")
                    pcm += data
                case Caption(role=role, text=text, final=final):
                    print(f"{t} caption[{role}]{'*' if final else ''} {text!r}")
                case ToolCall(call_id=cid, name=name, args=a):
                    print(f"{t} tool_call {name} {a}")
                    now = datetime.now().strftime("%H:%M")
                    await session.send_tool_result(cid, name, {"speak": f"अभी {now} बजे हैं"})
                case Interrupted():
                    print(f"{t} interrupted")
                case TurnComplete():
                    print(f"{t} turn_complete")
                    if args.wav or args.text:
                        break
    finally:
        if feeder:
            feeder.cancel()
        await session.close()
        if pcm:
            with wave.open("reply.wav", "wb") as w:
                w.setnchannels(1)
                w.setsampwidth(2)
                w.setframerate(24000)
                w.writeframes(bytes(pcm))
            print("reply saved to reply.wav")
        print(f"time to first audio: {first_audio}")


if __name__ == "__main__":
    asyncio.run(main())
