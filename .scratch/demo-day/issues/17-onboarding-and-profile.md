# 17: Onboarding and profile

**What to build:**

- Session mode `onboarding`, with its own prompt section. It collects, in order: language (Hindi / English; default Hindi) → name → village/district → crops with area (bigha or acre) → Plots → Mandis (suggested from the district) → regular Workers → main Dealer. Each answer is saved immediately with `update_profile(patch)`, and every step is skippable.
- Bigha conversion via `domain/units.py`; ask for the factor if the district is unknown.
- Basic consent: a spoken-and-shown notice that discloses US processing, recorded on the farmer doc (O-4 basic).
- `notice` Cards that ask the app to request mic, camera and notification permissions in context (O-3).

**Blocked by:** 10, 04 (bigha conversion)

**Status:** done

**Owns:** `server/sarathi/agents/profile/`

**Refs:** PRD O-2, O-3, O-4 (basic), O-8, V-7; HLD §10.4

- [x] E2e (`FakeVoiceProvider`): a scripted onboarding conversation produces the expected farmer doc literal, including acres converted from "5 बीघा" in Dewas
- [x] Dropping the Session mid-way keeps everything answered so far; restarting resumes at the first missing field
- [x] The consent notice is shown and recorded before any other data is saved

## Comments

Built `agents/profile/` (onboarding_next, record_consent, update_profile, request_permission) with a mode-specific prompt loaded only for `session.start mode=onboarding`. Consent gates all saves; resume derives from `Farmer.onboarding_done`.
Left: permission cards use notice{notice_kind:info, params.permission} (schema has no permission field, no protocol change), so the app must render it; no tap-to-accept consent button (voice yes only).
