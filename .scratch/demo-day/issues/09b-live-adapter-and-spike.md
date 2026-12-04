# 09b: Live adapter and spike ★

**What to build:**

- the ADK `run_live` adapter for Vertex Gemini Live behind 09a's `VoiceProvider`: Hindi persona stub, transcription in and out, session resumption, context compression, and a voice from config;
- `server/tools/live_cli.py`, which streams laptop mic audio to the WebSocket and plays the replies.

Run the spike and record the results in this ticket's Comments:

- D-1: which model works;
- latency to first audio from India;
- Hindi quality;
- the event that marks a finished user turn, and **how far input transcription lags a function call** (feeds the 1.5 s wait in HLD §9.2);
- how output transcription renders Hindi numbers, as digits or as words (HLD §9.4);
- whether hold-to-talk works (automatic VAD off plus activity start/end).

**Blocked by:** 09a, 08, Part A12 (Gemini billing). *If billing is still stuck, run the spike on the Gemini Developer API free tier with synthetic data only (`GOOGLE_GENAI_USE_VERTEXAI=FALSE`).*

**Status:** ready-for-human (code done; real-model acceptance and the spike need credentials and a human listening)

**Owns:** `server/sarathi/voice/adk_live.py` (and any other `voice/` module except the 09a files), `server/tools/live_cli.py`

**Refs:** HLD §7.2, §8, §15.2, §21 items 1–3 and 5; ADR-0002; PRD V-1, V-2, V-8, V-12; NF-3

- [ ] Live test (`-m live`): Hindi "नमस्ते" round trip via Cloud Run; the dummy Tool `get_time` is called and its answer spoken
- [ ] Barge-in: speaking over the reply yields `interrupted` within 500 ms (manual check, noted)
- [ ] Median time to first audio recorded over 10 tries from India (target ≤ 1.5 s)
- [ ] Model choice written to settings and to Comments; hold-to-talk feasibility noted
- [x] The 09a integration tests still pass unchanged (the adapter fits the interface, not the other way round)

## Comments

Built `voice/adk_live.py` (`GeminiLiveProvider`, google-genai Live directly, since the coordinator runs Tools itself; input AND output transcription on, resumption + compression on, reconnect on GoAway/drop with the handle, raises after 3 failed reconnects), settings, main.py wiring (Firestore store unless `STORE_BACKEND=memory`, honours `FIRESTORE_EMULATOR_HOST`; `VOICE_PROVIDER=none` disables the provider), `server/tools/live_cli.py` (talks to the provider directly, not through the WebSocket), unit tests with a faked client, and an AST test that only `voice/` imports google.genai/adk (import-linter squashes `google`, so it cannot be a contract).
Left for a human: the four unticked criteria and all spike measurements (D-1 model, latency, Hindi quality, transcription lag, number rendering, hold-to-talk via `LIVE_HOLD_TO_TALK=true`). Run from `server/`: AI Studio (synthetic data only) `GOOGLE_GENAI_USE_VERTEXAI=FALSE GOOGLE_API_KEY=... uv run python tools/live_cli.py --text "नमस्ते, समय बताओ"` (or `--wav`, mic needs `uv run --with sounddevice`); Vertex `GOOGLE_GENAI_USE_VERTEXAI=TRUE uv run python tools/live_cli.py`; contract test `uv run pytest -m live tests/unit/voice`. New settings for tfvars (infra not touched): `LIVE_HOLD_TO_TALK`, `VOICE_PROVIDER` (default gemini), `STORE_BACKEND` (default firestore), `GOOGLE_GENAI_USE_VERTEXAI` (default TRUE), `GOOGLE_API_KEY` (secret, only for AI Studio).

Review round: `send_*` now survive a dropped socket (audio frames dropped during the reconnect, text/tool results wait and retry once); GoAway recycles at the turn boundary so speech is not cut off; a tool result for a call from before a reconnect goes to the model as a `[context update]` text turn (the Card was already delivered by the coordinator before the result, and open Draft cards are re-sent at Session start), and cancelled calls are dropped. Firestore client is now created lazily (`/health` works without credentials; first store use fails with a clear message). `live_cli.py --ws URL --token ID_TOKEN` (or `SARATHI_ID_TOKEN`) drives our `/v1/live` over the protocol (session.start, binary PCM16, activity.start/end, prints captions/cards/agent.status), which is the "via Cloud Run" check. Test token: with the Auth emulator (:9099) call `accounts:signInWithPassword` for a user whose `farmer_id` claim is bound; on the real project use the Firebase Auth REST `signInWithPassword` with the web API key for the demo user, then pass `idToken`.
