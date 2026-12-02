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

**Status:** ready-for-human (Yashu's main session; needs GCP credentials and a human listening)

**Owns:** `server/sarathi/voice/adk_live.py` (and any other `voice/` module except the 09a files), `server/tools/live_cli.py`

**Refs:** HLD §7.2, §8, §15.2, §21 items 1–3 and 5; ADR-0002; PRD V-1, V-2, V-8, V-12; NF-3

- [ ] Live test (`-m live`): Hindi "नमस्ते" round trip via Cloud Run; the dummy Tool `get_time` is called and its answer spoken
- [ ] Barge-in: speaking over the reply yields `interrupted` within 500 ms (manual check, noted)
- [ ] Median time to first audio recorded over 10 tries from India (target ≤ 1.5 s)
- [ ] Model choice written to settings and to Comments; hold-to-talk feasibility noted
- [ ] The 09a integration tests still pass unchanged (the adapter fits the interface, not the other way round)
