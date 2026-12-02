# 18: App: audio and live session

**What to build:**

- **AudioCapture:** PCM16 16 kHz mono stream with AEC and noise suppression, voice-communication source.
- **AudioPlayer:** 24 kHz PCM streaming with instant flush.
- **LiveSession:** the WebSocket client and state machine from HLD §6.2, with reconnect and the degraded state; sends the Firebase ID token.
- **Orb overlay:** pulsing states, captions, Card stack placeholder, and the `agent.status` animation.
- **Hold-to-talk toggle:** sends `activity.start` / `activity.end`.
- **Half-duplex fallback:** mutes the mic while Sarathi is speaking.
- **`FakeLiveServer`** for tests.

Spike the playback package on a real phone first and record the pick in Comments.

**Blocked by:** 03 for `core/live/`. Start `core/audio/` and the playback spike on a real phone right away; they don't touch the protocol.

**Status:** ready-for-agent

**Owns:** `apps/mobile/lib/core/audio/`, `apps/mobile/lib/core/live/`, `apps/mobile/lib/features/orb/`, `apps/mobile/integration_test/fake_live_server.dart`

**Refs:** PRD V-1, V-2, V-3, V-9, NF-3, NF-5; HLD §6.2, §8

- [ ] Unit: the state machine covers every transition in HLD §6.2 (fake channel); `interrupted` flushes the player
- [ ] Integration (`FakeLiveServer`): orb tap → `session.start` → scripted audio plays → captions shown → `session.end` after 60 s of silence
- [ ] On a real phone against the dev server (tickets 09a/09b): talk round trip works on speakerphone without self-interruption, or the half-duplex fallback is on by default, with the finding in Comments
- [ ] WebSocket drop → reconnect up to 3 times → degraded state with the Hindi message
