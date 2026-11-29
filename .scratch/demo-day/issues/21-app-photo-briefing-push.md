# 21: App: photo, briefing and push

**What to build:**

- **Crop photo flow from the orb:** camera, compress to ≤ 300 KB, strip EXIF location, upload to `uploads/{farmer}/{photoId}.jpg`, send `image.attached`, show the "जाँच रहे हैं…" state, then the Diagnosis screen.
- **Briefing player:** streams the MP3 from Storage, caches it, offers "और बताओ" to continue in a Session.
- **FCM:** permission in context, subscribe to `farmer_{id}`, and a notification tap that opens the Briefing.
- **Background data message `prices_updated`:** hands off to the widget bridge (ticket 22).
- **KCC tap-to-call.**

**Blocked by:** 18, 20

**Status:** ready-for-agent

**Owns:** `apps/mobile/lib/features/crop/`, `apps/mobile/lib/features/briefing/`, `apps/mobile/lib/platform/notifications/`

**Refs:** PRD C-1, C-5, C-9, P-1, P-2, NF-4; PRD §8 journeys 1 and 5; HLD §12, §13

- [ ] Unit: the compression output is ≤ 300 KB for a 4000×3000 test image, and EXIF GPS is removed
- [ ] Integration (`FakeLiveServer`): photo attached → scripted Diagnosis Cards → Diagnosis screen shows the KB Remedy literal
- [ ] Real phone: `/admin/briefing/run?push=true` → notification → tap → audio plays within 2 s on 4G
