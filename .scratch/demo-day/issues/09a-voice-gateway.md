# 09a: Voice gateway

**What to build:** the real-time path, without the real model:

- the `VoiceProvider` interface and `FakeVoiceProvider` (scripted audio, captions, Tool calls, `interrupted`);
- the WebSocket endpoint `/v1/live`: Firebase ID-token auth, binary audio relay, JSON events per `protocol/`, `interrupted` passthrough, and 60 s idle close;
- one dummy Tool `get_time`, wired so the path is testable end to end.

Split from the old ticket 09 on 2 Dec. This half needs no GCP credentials or Gemini billing, so it can run as an agent; ticket 10 builds on it. The ADK adapter and the spike are **09b**.

**Blocked by:** 03

**Status:** done

**Owns:** `server/sarathi/gateway/` (WebSocket), `server/sarathi/voice/__init__.py`, `server/sarathi/voice/provider.py`, `server/sarathi/voice/fake.py`

**Refs:** HLD §7.2, §8; ADR-0002; PRD V-1, V-2, V-8; NF-3

- [x] Integration test with `FakeVoiceProvider`: audio frames in → scripted audio, captions and a Tool call out, in protocol order
- [x] A missing or invalid Firebase ID token → the socket closes with the protocol's auth error
- [x] `interrupted` from the provider reaches the client, and 60 s without audio closes the Session with `session.end`
- [x] The `VoiceProvider` interface is documented in one docstring: what 09b's adapter must implement

## Comments

Built VoiceProvider/FakeVoiceProvider and /v1/live (auth via injected TokenVerifier; real FirebaseTokenVerifier in integrations/, added google-auth, pyyaml). Idle = 60 s without audio frames.
Not done: real provider wiring (09b; main.py passes provider=None, giving a recoverable error); ui.*/image.attached are ignored until ticket 10.
