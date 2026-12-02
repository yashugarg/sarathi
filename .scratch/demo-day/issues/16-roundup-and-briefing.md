# 16: Roundup and briefing

**What to build:**

- The `get_daily_roundup` Tool. It calls each Agent's `summary_today()` concurrently and merges them into a `roundup` Card ("आज का हाल बताओ", V-6).
- The Briefing job `POST /internal/jobs/briefing`: Roundup facts → `domain/briefing.py` text → Cloud TTS with the voice for the farmer's locale (`VOICES[locale]`: `hi-IN` / `en-IN` Chirp 3 HD, the same voice name as the Live voice where it exists) → MP3 in Storage → `briefings/{date}` + Feed item → FCM notification to `farmer_{id}`.
- `POST /admin/briefing/run?farmer=&push=` for on-stage use.
- `POST /v1/briefings/today` (get or generate).
- FCM data message `prices_updated` after mandi ingest (for widgets).

**Blocked by:** 10, 06. Build and test the Roundup against fake `summary_today()` providers; 12, 14 and 15 each register their real one with one line. The "real run" criterion waits on them and on ticket 21 for the phone side.

**Status:** ready-for-agent

**Owns:** `server/sarathi/jobs/briefing.py`, `server/sarathi/integrations/tts.py`, `server/sarathi/integrations/fcm.py`, the roundup Tool in `server/sarathi/coordinator/`

**Refs:** PRD P-1, P-2, P-3, V-6; PRD §8 journey 1; HLD §13

- [ ] Unit: the Roundup merges three summaries; one Agent failing still yields the other two plus a short notice
- [ ] Integration (fakes for TTS and FCM): the job writes the Briefing doc with the expected text literal for the demo seed and sends one notification
- [ ] Real run: `/admin/briefing/run?push=true` delivers a notification to a phone within 10 s, and the MP3 plays
- [ ] Comments record which TTS voice was used (HLD §21 item 7)
