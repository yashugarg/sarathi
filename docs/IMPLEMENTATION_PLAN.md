# Sarathi — Implementation Plan (Demo Day)

|             |                                                                                                          |
| ----------- | -------------------------------------------------------------------------------------------------------- |
| **Target**  | Demo Day, 6 Dec 2026                                                                                     |
| **Inputs**  | [`PRD.md`](./PRD.md), [`HLD.md`](./HLD.md), [`../GLOSSARY.md`](../GLOSSARY.md), [`adr/`](./adr/)         |
| **Tickets** | [`../.scratch/demo-day/issues/`](../.scratch/demo-day/issues/): one file per ticket, with blocking edges |

This document describes the **current state**: what is set up, what is live, which tickets are done, and what is left. History lives in git and the PRs.

- **Part A**: human-only setup (accounts, billing, consoles, devices).
- **Part B**: cloud infrastructure, owned by Claude through the CLI and Terraform.
- **Part C**: the tickets, their status and the rules for working on them.

---

## Where we are

**All code tickets are merged except 24 (demo hardening).** The server is deployed with all of them. What's left is running the app on a phone, fixing what that turns up, and the human checks.

| Area             | State                                                                                                                                                                                                                          |
| ---------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Server           | Every agent and route is built (Mandi, Hisaab, Crop doctor, Profile/onboarding, Roundup/Briefing, `/v1/me/*`). 662 tests, ruff and import contracts clean.                                                                     |
| App              | Orb with live voice, all cards, Home, Farm books, Worker ledger, Price analysis, crop photo → Diagnosis, Briefing player, push, Android widgets, phone login and "try sample farm". 154 tests, analyze clean, demo APK builds. |
| Evals            | Text evals pass on the real model: intent 93%, amounts 100%, slots 82% (thresholds 85/90). Audio smoke is built but needs recorded clips.                                                                                      |
| Live service     | Cloud Run on `main` at `50a2705`, on Firestore and Vertex Gemini.                                                                                                                                                              |
| Not yet verified | Anything that needs a real phone: voice round trip and echo, barge-in, photo → diagnosis, briefing push → audio, widgets, offline banner.                                                                                      |

**Critical path:** phone QA → fixes → 24 → rehearsals → demo.

### Open work

1. **Phone QA** (Yashu + Rishi). Install the demo APK (`apps/mobile/build/app/outputs/flutter-apk/app-demo-debug.apk`, or the `main` CI artifact), log in with "try sample farm", then run the PRD §8 script. The mic is muted while Sarathi speaks (half-duplex) until echo cancellation is checked on the phone.
2. **Phone OTP.** Add the debug and release SHA-1/SHA-256 to the Firebase Android app (commands in PR #29). "Try sample farm" works without it.
3. **Human checks.**
   - Agronomist and native-speaker sign-off on the crop KB. All entries are `review.status: draft`; the soybean Hindi text is Claude-drafted, and wheat has no Hindi (those fields are hidden in Hindi).
   - Native-speaker read of Malwi eval lines h15–h18 and m04.
   - Two open eval questions: the `hisaab_draft` credit/deductions argument, and price questions about a past date. Evals skip these cases.
4. **Evals.** Re-run the text evals (the last run predates the prompt and tool fixes). Record the 28 audio clips and run `make evals-live` with a Firebase ID token. Run `evals/run_crop_evals.py` with photos; it is not part of `make evals`.
5. **Infra** (Yashu). Set `min_instances = 1` before the demo. Decide `jobs_paused`. Replace the synthetic mandi snapshot with real prices when data.gov.in is back (Part B).
6. **24 demo hardening** (Yashu's main session), after the first phone run.
7. **Small follow-ups.**
   - The price widget shows the crop id ("soybean") instead of its localized name.
   - Tap-to-call needs a `tel:` `<queries>` entry in the Android manifest.
   - `core/data` and `features/crop` import `currentFarmerIdProvider` from `features/auth`; move it into `core/`.
   - There is no settings screen for sign-out or resetting the sample farm (the controller has both).
   - Consent is by voice only; there is no tap-to-accept.
   - The `escalate` card's label is empty when the helpline has no name in the farmer's locale.

### Known gaps (not in the §8 script)

- Worker and attendance Drafts can't be amended; the farmer says it again instead.
- An unknown worker name in attendance is asked about by voice only.
- Undoing one line of an attendance Entry undoes the whole Entry.

---

## Design approach

There is no per-service LLD. There is one server and one app (ADR-0001), and the HLD pins the parts that need precision: the WebSocket protocol (§8), the Firestore schema and ledger rules (§9), the tool catalog (§7.4) and the pipelines (§11–13). The rest lives where it can't drift from the code:

1. **Contracts as code.** `protocol/*.schema.json` plus fixtures, which both the app and the server test against. The ledger rules are tested pure functions in `server/sarathi/domain/`.
2. **Tickets with acceptance criteria.** Each ticket names the HLD sections it implements and the seams it tests (`CLAUDE.md` → Testing). An underspecified ticket goes through `/grill-with-docs` first; agents don't invent designs.

**Decisions that hold across tickets:**

- **Screen ids:** `home`, `farm_books`, `worker_ledger`, `price_analysis`, `diagnosis`, `briefing_player`. Params are `party_id` or `party` (a name). Older ids still route.
- **Locales:** a remedy field missing in the farmer's locale is left off the card, never translated at runtime.
- **Vertex locations:** `gemini-3.8-live` is served only on `us-central1` (`settings.gcp_location`); `gemini-3.8-flash` only on `global` (`settings.diag_location`).
- **Demo mandi data** comes from the snapshot (`MANDI_SOURCE=snapshot`), which is synthetic until a real backfill.

---

## Cost

| Item                                                    | Estimate to 6 Dec | Notes                                |
| ------------------------------------------------------- | ----------------- | ------------------------------------ |
| Gemini Live on Vertex (testing, rehearsals)             | ~$10–25           | About 10–15 h of two-way audio       |
| Gemini multimodal (diagnoses, text evals)               | ~$5               |                                      |
| Cloud Run                                               | ~$5–15            | ~$1.5–2/day once `min_instances = 1` |
| Firestore, Storage, FCM, Scheduler, Secret Manager, TTS | ~$0–3             | Mostly free tier                     |
| **Total**                                               | **≈ $25–50**      |                                      |

- The billing account is on a paid plan. The free-trial credit covers everything except Gemini on Vertex. The $100 competition credit is added.
- **Budget alert:** to be created by hand (Part A, A13).
- **After the demo:** apply to the Google for Startups Cloud Program for the pilot.
- **GitHub Actions:** the repo is private on the free plan (2,000 min/month). Mobile CI on PRs runs analyze + test only (~2 min); the APK is built only on `main`.

---

## Part A — Human setup

- Project: **`sarathi-516213`**. Billing account `018A3B-791E76-CFB148`, owned by `bhaaratnext@gmail.com`.
- Repo: `github.com/yashugarg/sarathi` (private).
- Android package: `in.sarathi.app`.

| #   | Step                                                                                                                                                              | State                                                                   |
| --- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------- |
| A1  | Free trial                                                                                                                                                        | ✅                                                                      |
| A2  | Project, owners                                                                                                                                                   | ✅                                                                      |
| A3  | Firebase on Blaze                                                                                                                                                 | ✅                                                                      |
| A4  | Anonymous + Phone sign-in, SMS region India, test numbers                                                                                                         | ✅                                                                      |
| A5  | Vertex AI APIs; Gemini Live answers Hindi audio                                                                                                                   | ✅ checked by `infra/smoke.sh`                                          |
| A6  | CLI login (gcloud, ADC, Firebase CLI as `garg.y2001@gmail.com`, owner-level)                                                                                      | ✅                                                                      |
| A7  | data.gov.in API key (`datagov-api-key`, wired as `DATAGOV_API_KEY`)                                                                                               | ✅ The data.gov.in API itself is unreliable; the demo uses the snapshot |
| A8  | Mobile toolchain: Flutter 3.50.1, Android SDK. Add `export PATH="$HOME/Library/Android/sdk/platform-tools:$PATH"` for `adb`                                       | ✅                                                                      |
| A9  | GitHub repo                                                                                                                                                       | ✅                                                                      |
| A10 | mattpocock skills plugin                                                                                                                                          | ✅                                                                      |
| A11 | Demo phones                                                                                                                                                       | ✅                                                                      |
| A12 | Gemini billing (paid plan)                                                                                                                                        | ✅                                                                      |
| A13 | Budget: as bhaaratnext, _Billing → Budgets & alerts → Create_, $100 for `sarathi-516213`, thresholds 50% and 100%. The CLI account has no billing-account access. | ⬜ open                                                                 |

---

## Part B — Cloud infrastructure (ticket 08)

Claude runs this from the main session, because it needs credentials and your approval before each `terraform apply`.

### Live state

- **Cloud Run `sarathi-api`:** `https://sarathi-api-330634260595.us-central1.run.app`, image `50a2705` (current `main`). Runs on Firestore and Vertex Gemini (`STORE_BACKEND=firestore`, `VOICE_PROVIDER=gemini`). Without credentials, `/v1/live` closes with 4401, and `/v1/me/*`, `/admin/*` and `/internal/jobs/*` return 401.
- **Env:** `MANDI_SOURCE=snapshot`, `LIVE_MODEL=gemini-3.8-live`, `DIAG_MODEL=gemini-3.8-flash`. Secrets: `ADMIN_TOKEN`, `DATAGOV_API_KEY`.
- **Firestore `(default)`** in us-central1. Rules, indexes (with the `drafts.expires_at` TTL) and Storage rules are released from `infra/`.
- **Data:** `farmers/demo_ramesh` is seeded (`seed/load.py`). Mandi prices come from `seed/mandi_snapshot/` (77 days per series, **synthetic, ending 3 Dec**).
- **Storage:** bucket `sarathi-516213-media`. The app uploads crop photos to `uploads/{farmer_id}/`.
- **Scheduler:** mandi ingest 05:15 and 20:30, briefing 05:55 IST — **paused** (`jobs_paused = true`).
- **`min_instances = 0`.**
- `infra/smoke.sh` passes: flash on `global`, Live audio on `us-central1`, secret readable, all as `sarathi-api`.

### Terraform (`infra/terraform/`, one `demo` environment)

| File           | Resources                                                                                                                                                                                                                                                   |
| -------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `apis.tf`      | Run, Cloud Build, Artifact Registry, Vertex AI, Firestore, Firebase, Firebase Storage, Firebase Rules, Storage, Secret Manager, Cloud Scheduler, Text-to-Speech, FCM, IAM Credentials, Identity Toolkit, Logging, Monitoring, Cloud Trace, App Distribution |
| `iam.tf`       | Service account `sarathi-api` (Vertex AI User, Datastore User, Firebase Auth Admin, FCM Admin, Log Writer, Metric Writer, Trace Agent); `scheduler-invoker`. The `developers` list may impersonate `sarathi-api` (local dev, `infra/smoke.sh`).             |
| `firestore.tf` | `(default)` database, native mode, us-central1, delete-protected                                                                                                                                                                                            |
| `storage.tf`   | `sarathi-516213-media` (uniform access, no public access, 30-day expiry on `uploads/`), linked to Firebase Storage                                                                                                                                          |
| `secrets.tf`   | `admin-token` (generated), `datagov-api-key`, `weather-api-key` (values added with `gcloud`, never in `.tf`)                                                                                                                                                |
| `registry.tf`  | Artifact Registry repo `sarathi`, keeps the 10 newest images                                                                                                                                                                                                |
| `build.tf`     | Service account `cloud-build` and bucket `sarathi-516213-build` for `make deploy`                                                                                                                                                                           |
| `run.tf`       | Cloud Run v2 as in HLD §17: timeout 3600 s, session affinity, concurrency 20, `min_instances`, max 3, CPU always on, env from `app_env`, secrets from `secret_env`. Deploys own the image.                                                                  |
| `scheduler.tf` | The three jobs above, OIDC as `scheduler-invoker`                                                                                                                                                                                                           |

State: `gs://sarathi-516213-tfstate` (prefix `demo`), created by `infra/setup.sh`.

### Firebase

- Android app `in.sarathi.app` (`1:330634260595:android:0ef4b16af8873d09703a06`), config in `apps/mobile/lib/firebase_options.dart`.
- `firebase.json` and `.firebaserc` at the repo root bind the rules in `infra/`, including Storage rules on `sarathi-516213-media`. Emulators: auth 9099, firestore 8081, storage 9199.
- **Open:** the SHA-1/SHA-256 fingerprints for phone OTP (Open work, item 2).

### How to change things

- **Deploy:** `make deploy` from an up-to-date `main` (Cloud Build → image tagged with the git SHA → `gcloud run deploy` → `/health` check). Say so in chat first.
- **Infra:** edit Terraform → `terraform plan -out=tfplan` → your OK → `apply`. Yashu owns `terraform apply` and `firebase deploy`.
- **Rules change:** `firebase deploy --only firestore:rules,firestore:indexes,storage`.
- **Real mandi prices:** `make mandi-backfill && make mandi-snapshot-refresh`.
- **Local seed/mandi CLI:** may need `GRPC_DNS_RESOLVER=native`.

### Open infra items

- `min_instances = 1` before the demo (plan → OK → apply).
- `jobs_paused = false` if the scheduled ingest and the 05:55 briefing should run. With `MANDI_SOURCE=snapshot`, ingest reads the snapshot.
- Real backfill when data.gov.in is back.

---

## Part C — Tickets

### Status

| Ticket                         | State                                                                                                    |
| ------------------------------ | -------------------------------------------------------------------------------------------------------- |
| 01–14, 15a, 16, 23a            | ✅ done                                                                                                  |
| 15, 17, 19, 20, 21, 22, 23, 25 | ✅ merged; criteria that need a real phone, real credentials or a human are unticked in each ticket file |
| 18                             | ✅ merged; `in-review` until the real-phone voice round trip is checked                                  |
| 09b                            | ✅ merged; barge-in timing and time-to-first-audio over `/v1/live` need a human with the app             |
| 11                             | ✅ merged; real backfill waits on data.gov.in                                                            |
| 24                             | ⬜ demo hardening, after phone QA                                                                        |

**Sync points:** S1 contract ✅ · S2 rules and seed live ✅ · **S3** spoken price question → `price_today` card on the phone ⬜ · **S4** full PRD §8 script on one phone ⬜.

**Cut candidates, if phone QA runs out of time** (cheapest first; check PRD §7 before cutting): the price widget (keep the talk widget), the audio smoke (keep text evals), live ingest (stay on the snapshot), voice onboarding (use the sample farm). **Never cut** the confirm gate, the sample farm, or anything in the §8 script.

### How we work

- **One ticket, one worktree, one branch `t/NN-slug`, one PR.** Agents run `/implement .scratch/demo-day/issues/NN-*.md`, which drives `/tdd` at the seams in `CLAUDE.md`.
- **Orchestration:** Yashu's main session runs ticket agents (Sonnet) in parallel. A PR watcher starts a reviewer agent on every new PR head.
- **Review and merge:** a PR merges (squash) once its automated review is clean and CI is green. Reviews on PRs opened from Yashu's account are COMMENT reviews marked CLEAN/BLOCKING, because GitHub forbids approving your own PR. Please wait for the automated review before merging your own PRs. PRs that need a human check (agronomist, native speaker, open design question) are not "clean".
- **Reviewers build the APK locally** (`flutter build apk --debug --flavor dev`), because PR CI doesn't.
- **App development:** against `make dev` (dev flavour, `adb reverse tcp:8080 tcp:8080`) or Cloud Run (demo flavour).
- **Done** means: every acceptance criterion checked (or unticked with a reason), `make test` green, the ticket's `Status:` and `## Comments` updated, PR open.

### Shared files

- **`server/sarathi/main.py`, registries, router, `Makefile`:** one-line additions per ticket.
- **Lock files:** on a conflict, take `main`'s version, then `uv lock` or `flutter pub get`.
- **ARB files:** add keys at the end with your feature prefix; on a conflict keep both sides and run `flutter gen-l10n`.
- **`settings.py`:** a new setting needs a default that works for the demo; if Cloud Run needs another value, say so in the PR.
- **`infra/`:** Yashu only, except the rules and index files.
- **`protocol/`:** a change updates the schema, the fixtures and both sides in one PR, and needs both Yashu and Rishi.

### Lanes and setup

| Lane                        | Person                                    | Covers                                               |
| --------------------------- | ----------------------------------------- | ---------------------------------------------------- |
| Server spine and infra      | Yashu (main Opus session + Sonnet agents) | Server, infra, deploys, `terraform apply`, ticket 24 |
| App, content, phone testing | Rishi                                     | App on the phone, crop KB and eval content           |

Rishi's machine: clone, `cd server && uv sync`, `cd apps/mobile && flutter pub get`, `firebase login`, `gcloud auth application-default login`, Claude Code with the skills plugin, `make test` green, `make emulators` runs. For phone OTP he adds his debug SHA-1/SHA-256 (`cd apps/mobile/android && ./gradlew signingReport`). If impersonating `sarathi-api` fails for him, add his account to `developers` in `terraform.tfvars` and apply.

### Ticket graph

```mermaid
flowchart LR
  classDef done fill:#ddd,stroke:#999,color:#555
  classDef open fill:#dbeafe,stroke:#2563eb
  T01[01 server scaffold]:::done --> T03[03 protocol]:::done
  T02[02 mobile scaffold]:::done --> T03
  T01 --> T04[04 money & units]:::done
  T01 --> T06[06 price analytics]:::done
  T04 -.-> T05[05 ledger core]:::done
  T03 --> T07a[07a store & save txn]:::done
  T05 --> T07a
  T03 --> T07b[07b rules, seed, admin]:::done
  T07a -.-> T07b
  T03 --> T09a[09a voice gateway]:::done
  T09a --> T09b[09b live adapter]:::done
  T08[08 infra]:::done --> T09b
  T07a --> T10[10 coordinator & confirm gate]:::done
  T09a --> T10
  T06 --> T11[11 mandi ingest]:::done
  T07a --> T11
  T10 --> T12[12 mandi agent]:::done
  T10 --> T13[13 hisaab money]:::done
  T13 --> T14[14 hisaab workers & totals]:::done
  T10 --> T16[16 roundup & briefing]:::done
  T06 --> T16
  T15a[15a crop KB]:::done --> T15[15 crop doctor]:::done
  T10 --> T15
  T10 --> T17[17 onboarding]:::done
  T03 --> T18[18 app audio & live]:::done
  T03 --> T19[19 app cards]:::done
  T19 --> T20[20 app data & reports]:::done
  T07b --> T20
  T18 --> T21[21 photo, briefing, push]:::done
  T20 --> T21
  T18 --> T22[22 widgets]:::done
  T20 --> T22
  T23a[23a eval datasets]:::done --> T23[23 eval runners]:::done
  T10 --> T23
  T07b --> T25[25 phone login & sample farm]:::done
  T20 --> T25
  T09b --> T24[24 demo hardening]:::open
  T16 --> T24
  T21 --> T24
  T22 --> T24
  T23 --> T24
  T25 --> T24
```

Grey = done, blue = open. Dotted = may start in parallel, merge in order.

### Ticket index

| #   | Ticket                                 | Blocked by              | Owns (paths)                                                                                                                               |
| --- | -------------------------------------- | ----------------------- | ------------------------------------------------------------------------------------------------------------------------------------------ |
| 01  | Server scaffold and CI ✅              | —                       | `server/` skeleton, `Makefile`, `.github/`                                                                                                 |
| 02  | Mobile scaffold ✅                     | —                       | `apps/mobile/` skeleton                                                                                                                    |
| 03  | Protocol contracts ✅                  | 01, 02                  | `protocol/`, `server/sarathi/gateway/protocol.py`, `apps/mobile/lib/core/protocol/`                                                        |
| 04  | Money and units ✅                     | 01                      | `server/sarathi/domain/{money,units}.py`                                                                                                   |
| 05  | Ledger core ✅                         | 04 (merge only)         | `server/sarathi/domain/{ledger,workers}.py`                                                                                                |
| 06  | Price analytics and briefing text ✅   | 01                      | `server/sarathi/domain/{prices,briefing}.py`, `server/sarathi/i18n/*/briefing.yaml`                                                        |
| 07a | Store and save transaction ✅          | 03, 05                  | `server/sarathi/store/`                                                                                                                    |
| 07b | Rules, demo seed and admin routes ✅   | 03 (merge after 07a)    | `server/sarathi/admin/`, `seed/demo_farmer.yaml`, `seed/load.py`, `infra/*.rules`, `infra/firestore.indexes.json`                          |
| 08  | Infra and deploy ✅                    | 01 (+ Part A)           | `infra/terraform/`, `infra/*.sh`, `firebase.json`, `.firebaserc`                                                                           |
| 09a | Voice gateway ✅                       | 03                      | `server/sarathi/gateway/` (WebSocket), `server/sarathi/voice/{provider,fake}.py`                                                           |
| 09b | Live adapter ✅                        | 09a, 08                 | `server/sarathi/voice/adk_live.py`, `server/tools/live_cli.py`                                                                             |
| 10  | Coordinator and confirm gate ✅        | 07a, 09a                | `server/sarathi/coordinator/`, `server/sarathi/domain/confirm.py`                                                                          |
| 11  | Mandi ingest and backfill ✅           | 06, 07a                 | `server/sarathi/integrations/agmarknet.py`, `server/sarathi/jobs/mandi_*`, `server/sarathi/content/mandis_mp.yaml`, `seed/mandi_snapshot/` |
| 12  | Mandi agent ✅                         | 10                      | `server/sarathi/agents/mandi/`                                                                                                             |
| 13  | Hisaab: money entries ✅               | 10                      | `server/sarathi/agents/hisaab/` (entries, parties), REST tap routes                                                                        |
| 14  | Hisaab: workers, attendance, totals ✅ | 13                      | `server/sarathi/agents/hisaab/` (workers, queries)                                                                                         |
| 15a | Crop KB content ✅                     | —                       | `server/sarathi/content/crop_kb/`, `evals/crop_photos/`                                                                                    |
| 15  | Crop doctor ✅                         | 10, 15a                 | `server/sarathi/agents/crop_doctor/`, `server/sarathi/integrations/{diag_model,photos}.py`                                                 |
| 16  | Roundup and briefing ✅                | 10, 06                  | `server/sarathi/jobs/briefing.py`, `server/sarathi/integrations/{tts,fcm}.py`, coordinator roundup tool                                    |
| 17  | Onboarding and profile ✅              | 10, 04                  | `server/sarathi/agents/profile/`                                                                                                           |
| 18  | App: audio and live session ✅         | 03                      | `apps/mobile/lib/core/{audio,live}/`, `apps/mobile/lib/features/orb/`                                                                      |
| 19  | App: cards ✅                          | 03                      | `apps/mobile/lib/features/cards/`, `apps/mobile/lib/core/format/`                                                                          |
| 20  | App: data and reports ✅               | 19, 07b                 | `apps/mobile/lib/core/data/`, `features/{home,hisaab,mandi}/`                                                                              |
| 21  | App: photo, briefing, push ✅          | 18, 20                  | `features/{crop,briefing}/`, `platform/notifications/`                                                                                     |
| 22  | Android widgets ✅                     | 18, 20                  | `platform/widgets/`, `android/…/widgets/`                                                                                                  |
| 23a | Eval datasets ✅                       | —                       | `evals/*.yaml`                                                                                                                             |
| 23  | Eval runners ✅                        | 10, 23a                 | `evals/*.py`, `evals/audio/`, `make evals`, `make evals-live`                                                                              |
| 25  | Phone login and sample farm ✅         | 07b, 20                 | `features/auth/`, `server/sarathi/gateway/me.py`, `server/sarathi/admin/sample_farm.py`                                                    |
| 24  | Demo hardening ⬜                      | 09b, 16, 21, 22, 23, 25 | `docs/DEMO_SCRIPT.md`, demo-ops parts of `Makefile` and `infra/`                                                                           |
