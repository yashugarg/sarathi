# 01: Voice session limits

**What to build:** limits on `/v1/live`, so one APK can't run up the Vertex bill or lock out real farmers.

Today anyone with the APK can mint anonymous accounts, and `/v1/live` has no limit. The idle timer resets on every audio frame (`gateway/live.py`), so a client that streams silence keeps a session open. The Cloud Run timeout is 3600 s, and the pool is at most 3 instances × 20 concurrency = 60 sessions. The worst case is about $60–180 an hour of Gemini Live, and those 60 sessions also lock out real users.

Pick this up after Demo Day (6 Dec 2026).

**Blocked by:** none

**Status:** ready-for-agent

**Owns:** `server/sarathi/gateway/`, `server/sarathi/settings.py`, `server/sarathi/store/` (live-minutes counter), `server/tests/`, `protocol/` (if close codes or messages change), `docs/HLD.md` §7.2, §8, §16, §22

**Refs:** HLD §7.2, §8, §16, §17; NF-8; ADR-0002

- [ ] At most 1 concurrent live session per uid. Either a second one is refused with a Hindi message, or it replaces the old one. Pick one and justify it in the PR (a farmer whose phone dropped the socket should get back in without waiting for a timeout).
- [ ] A hard maximum session length, 10 minutes by default, configurable in `settings.py`. The farmer hears a short Hindi goodbye before the close.
- [ ] A per-uid daily cap on live minutes, kept in Firestore and configurable. Over the cap, the session is refused with a Hindi message.
- [ ] A global concurrent-session cap per instance, below the Cloud Run concurrency (20), configurable.
- [ ] Tests at the gateway seam with `FakeVoiceProvider` for each limit.
- [ ] HLD and `protocol/` docs, schemas and fixtures updated if close codes or messages change.

**Follow-ups** (not needed to close this ticket; split them out when picked up):

- [ ] Firebase App Check with Play Integrity: the app sends a token, and the gateway and REST routes verify it.
- [ ] Restrict the Firebase Android API key to package `in.sarathi.app` plus the registered SHA fingerprints.
- [ ] Firebase Auth SMS region policy: India only (check it is still set).
- [ ] GitHub settings after going public: secret scanning, push protection, Dependabot, a ruleset on `main`, approval for fork PR workflows.
- [x] A CI job on tag push that builds the signed release APK and attaches it to the GitHub Release (needs the keystore and passwords as repo secrets). Done: `.github/workflows/release.yml` (PR ci/release-on-tag).
- [ ] `min_instances` back to 0 after the demo (`infra/terraform/terraform.tfvars`, plan + apply).

## Comments
