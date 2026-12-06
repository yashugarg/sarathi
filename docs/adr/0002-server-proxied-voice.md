# The app streams voice to our server, never to Gemini directly

The app sends PCM audio and JSON events over our own WebSocket protocol (`protocol/`). The server holds the Gemini Live session through ADK, runs the Tools, and streams audio and Cards back. This keeps model credentials off the phone, runs Tools next to the data with server-side validation, and lets us swap the model or move to a cascaded STT→LLM→TTS stack without an app release (PRD NF-15). The latency cost is negligible because the server and Vertex share us-central1; the India→US leg exists either way.

**Considered options:** direct client→Gemini Live with ephemeral tokens, possibly via Firebase AI Logic. It was rejected because Tools would run on the device, the app would be coupled to the vendor SDK, and Firebase AI Logic doesn't reach the newest Live model.

**Note (6 Dec 2026):** the server does not use ADK. It holds the Live session through the `google-genai` Live API directly (`server/sarathi/voice/adk_live.py`), because the coordinator runs the Tools itself. The decision above is unchanged.
