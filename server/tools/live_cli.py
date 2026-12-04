"""Spike: talk to the real Gemini Live model through our adapter (ticket 09b). For a human to run.

  cd server
  # AI Studio (synthetic data only):  put GOOGLE_API_KEY in .env.local, then
  GOOGLE_GENAI_USE_VERTEXAI=FALSE uv run python tools/live_cli.py --wav ../evals/audio/x.wav
  # Vertex (after `gcloud auth application-default login`):
  GOOGLE_GENAI_USE_VERTEXAI=TRUE uv run python tools/live_cli.py
  # Mic needs: uv run --with sounddevice python tools/live_cli.py
  # Add LIVE_MODEL=... to try another model; --hold-to-talk to test manual activity.

Prints captions, tool calls and the time to first audio. Replies are saved to reply.wav
(PCM16 24 kHz mono) or played if sounddevice is available. Audio is never logged.
"""

import argparse
import asyncio
import time
import wave
from datetime import datetime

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


async def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--wav", help="16 kHz mono PCM16 WAV; default is the microphone")
    ap.add_argument("--text", help="send a text turn instead of audio")
    ap.add_argument("--hold-to-talk", action="store_true")
    args = ap.parse_args()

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
