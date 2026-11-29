# 24: Demo hardening

**What to build:** everything from HLD §19:

- `make reset-demo`, which calls `/admin/demo/reset` and checks the result;
- the demo flavour build pinned to `MANDI_SOURCE=snapshot`;
- `min_instances = 1` from 5 Dec;
- two phones bound and pre-warmed;
- **judge install path:** a QR code → APK download page (public bucket object or Firebase Hosting) with "install unknown apps" steps in `hi` and `en`, tested on a phone that has never seen the app;
- the Vertex Live concurrent-session quota checked, and raised if it is below ~20;
- a one-page log-based dashboard: sessions, p50/p90 time to first audio, Tool errors, cost per Session;
- the failure-matrix switches tested: model fallback via env var, hold-to-talk, hotspot;
- the rehearsal checklist (`docs/DEMO_SCRIPT.md`) with the exact utterances;
- the backup video, recorded.

**Blocked by:** 16, 21, 22, 23, 25

**Status:** ready-for-human

**Owns:** `docs/DEMO_SCRIPT.md`, the demo-ops parts of `Makefile` and `infra/`

**Refs:** PRD §8; HLD §17.1, §19; NF-3, NF-21

- [ ] The demo script passes 3 times in a row on each phone, with `make reset-demo` between runs
- [ ] Each failure-matrix switch has been exercised once on the demo network
- [ ] The dashboard shows real numbers from rehearsals; Rishi's "10-minute session cost" question answered with measured data
- [ ] A never-used phone goes QR → install → OTP → sample farm → first voice answer in under 3 minutes
- [ ] 5 simultaneous sessions (team phones + emulators) all get answers
- [ ] Backup video recorded; owner named
