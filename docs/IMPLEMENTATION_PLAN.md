# Sarathi — Implementation Plan (Demo Day)

|            |                                                                                              |
| ---------- | -------------------------------------------------------------------------------------------- |
| **Date**   | 29 Nov 2026 (Part A and B status updated 30 Nov; Part C re-planned for two devs 2 Dec; all statuses updated 5 Dec) |
| **Target** | Demo Day, 6 Dec 2026                                                                         |
| **Inputs** | [`PRD.md`](./PRD.md), [`HLD.md`](./HLD.md), [`../GLOSSARY.md`](../GLOSSARY.md), [`adr/`](./adr/) |
| **Tickets**| [`../.scratch/demo-day/issues/`](../.scratch/demo-day/issues/): one file per ticket, with blocking edges |

The plan has three parts:

- **Part A** is what only a human can do: accounts, billing, consoles, devices.
- **Part B** is what Claude does from the CLI and Terraform once Part A is done.
- **Part C** is the ticket graph that two devs, Yashu and Rishi, work through with parallel Claude agents (Sonnet).

---

## 0. Do we need a per-service LLD?

**No.** There is one server and one app (ADR-0001), and the HLD already pins the parts that need precision:

- the WebSocket protocol (§8);
- the Firestore schema and ledger rules (§9);
- the tool catalog (§7.4);
- the pipelines (§11–13).

The rest of the low-level design lives in two places that can't drift from the code:

1. **Contracts as code.** Ticket 03 turns HLD §8 into `protocol/*.schema.json` plus fixtures that both the app and the server test against. Ticket 05 turns §9 into tested pure functions. Agents build against these, not against prose.
2. **Tickets with acceptance criteria.** Each ticket is a small spec for one vertical slice. It names the HLD sections it implements and the seams it tests (see `CLAUDE.md` → Testing).

If a ticket turns out to be underspecified, the agent runs `/grill-with-docs` on it first and records the result in the ticket, `GLOSSARY.md` or an ADR. It doesn't invent a design.

---

## 1. Money: do we need to spend, and are there credits?

**Short answer: the $300 free-trial credit covers everything except Gemini.** The console states that the Welcome credit no longer applies to Gemini platform (Vertex AI Gemini) usage (seen 29 Nov). So: **upgrade the billing account to paid**. The remaining credit still pays for Cloud Run, Firestore, Storage, TTS and the rest, while Gemini usage (≈ $15–30 for demo week) is billed to the card. *(Corrected 29 Nov: earlier text said the trial covered Gemini.)*

| Item                                                    | Est. cost to 6 Dec                     | Notes                                                                                                                                                             |
| ------------------------------------------------------- | -------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Gemini Live on Vertex (dev testing + rehearsals)        | ~$10–25                                | About 10–15 h of two-way audio at roughly $0.023/min. ⚠ Vertex rates are unverified; check after the first spike.                                                |
| Gemini multimodal (diagnoses, text evals)               | ~$5                                    | Evals run in text mode and are cheap                                                                                                                              |
| Cloud Run                                               | ~$5–15                                 | Keep **min instances = 0** while developing and set it to 1 only from 5 Dec. An always-on instance is about $1.5–2 per day.                                       |
| Firestore, Storage, FCM, Scheduler, Secret Manager, TTS | ~$0–3                                  | Mostly inside free tiers at demo scale                                                                                                                            |
| **Total**                                               | **≈ $25–50**                           | Gemini (~$15–30) is billed to the card; the rest comes out of the trial credit                                                                                     |

**What is available:**

- **Google Cloud Free Trial: $300 credit for 90 days, for new customers.** It needs a card, but you aren't charged unless you upgrade to a paid account. It does **not** cover Gemini usage on Vertex AI (per the console banner) or the Gemini API in AI Studio. Upgrading to paid keeps the remaining credit for other services. The AI Studio free tier is not a substitute: its data may be used for training (PRD NF-12), and it is a different API. The trial is one per customer; don't create extra accounts to collect more credit, because that breaks the trial terms.
- **Hackathon credits:** Rishi's list mentions $100 if shortlisted. Claim them on the same billing account, and ask the organisers whether they apply to Gemini usage.
- **After the demo:** the Google for Startups Cloud Program (from about $2k up to $350k over 2 years, depending on stage and funding) is the route for the pilot. Apply once there's a working MVP. The free trial closes after 90 days unless you upgrade to a paid account; remaining credit carries over when you upgrade.
- **Firebase:** Storage on new projects needs the **Blaze** (pay-as-you-go) plan. Link Blaze to the same trial billing account, so it also draws on the credit.

**Guardrail:** Part B creates a **budget alert at $50 and $100** so nothing surprises you.

Sources: [Google Cloud free trial](https://cloud.google.com/free), [free trial details](https://docs.cloud.google.com/free), [Google for Startups Cloud Program](https://cloud.google.com/startup).

---

## Part A — You: console and machine setup

**Status 5 Dec:** done, apart from the hand-made budget (A13). A12 closed on 5 Dec. Details:

- Project: **`sarathi-516213`**.
- Billing account: `018A3B-791E76-CFB148`, a free trial with ₹28,569 credit for 90 days. Its owner is `bhaaratnext@gmail.com`.
- Repo: `github.com/yashugarg/sarathi`.

| #   | Step                                                        | Status (30 Nov, checked from the CLI)                                                                                                     |
| --- | ----------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------- |
| A1  | Free trial                                                  | ✅                                                                                                                                         |
| A2  | Project, owners                                             | ✅ `sarathi-516213`                                                                                                                         |
| A3  | Firebase, Blaze, no hand-made Firestore DB                  | ✅                                                                                                                                         |
| A4  | Anonymous + Phone sign-in, SMS region India, test numbers   | ✅                                                                                                                                         |
| A5  | Vertex AI APIs; Gemini Live tested in Hindi                 | ✅ 5 Dec: `gemini-3.8-live` answers Hindi audio on `us-central1` as `sarathi-api` (`infra/smoke.sh`)                                     |
| A6  | CLI login                                                   | ✅ gcloud, ADC and the Firebase CLI as `garg.y2001@gmail.com`, with owner-level permissions on the project (verified with `testIamPermissions`) |
| A7  | data.gov.in API key                                         | ✅ 5 Dec: `datagov-api-key` v2 added by hand and wired as `DATAGOV_API_KEY` on Cloud Run (applied). The data.gov.in API itself was down on 5 Dec, so the demo stays on `MANDI_SOURCE=snapshot` |
| A8  | Mobile toolchain                                            | ✅ Flutter 3.50.1, Android SDK 35.0.1, licences accepted, single `adb`. `adb` is no longer on `PATH`; add `export PATH="$HOME/Library/Android/sdk/platform-tools:$PATH"` to `~/.zshrc` for `adb devices` |
| A9  | GitHub repo                                                 | ✅                                                                                                                                         |
| A10 | mattpocock skills plugin                                    | ✅                                                                                                                                         |
| A11 | Demo phones                                                 | ✅                                                                                                                                         |
| A13 | CLI account access                                          | ✅ for the project. The CLI account has no billing-account access, so **the budget is made by hand** (decided 30 Nov): as bhaaratnext, *Billing → Budgets & alerts → Create*, $100 for project `sarathi-516213`, thresholds 50% and 100% |

### Open items

Only the hand-made budget (A13). Check *Billing → Reports* once to confirm Vertex AI cost is offset by the credits.

**A12. Gemini billing ✅ (closed 5 Dec).** Yashu moved the billing account to a paid plan and added the $100 competition credit. Vertex still returned 404 for a while afterwards. The cause was **location, not billing** (PR #23, ADR-0006 note):

| Model | `us-central1` | `global` |
|---|---|---|
| `gemini-3.8-live` (voice, `LIVE_MODEL`) | ✅ | ❌ 404 |
| `gemini-3.8-flash` (`DIAG_MODEL`) | ❌ 404 | ✅ |

`settings.gcp_location` stays `us-central1` for Live; `settings.diag_location = "global"` is for the text/diagnosis model (ticket 15 must build its client with it). `infra/smoke.sh` now checks both models and a Live audio round trip as `sarathi-api`, and passes. The AI Studio fallback is not needed.

---

## Part B — Claude: CLI and Terraform (✅ applied 30 Nov; rules, seed, key and today's code deployed 5 Dec)

Claude runs this from the main session, not from parallel agents, because it needs your credentials and your approval before each `terraform apply`. It is ticket **08**.

**Live now (5 Dec):**

- Cloud Run `sarathi-api`: `https://sarathi-api-330634260595.us-central1.run.app`, revision `sarathi-api-00007-ktx`, image `ee55f1a` (all server tickets through #23). `/health` → 200. Without credentials, `/v1/live` closes with 4401 and `/admin/*`, `/internal/jobs/*` return 401. The service now runs on **Firestore and Vertex Gemini by default** (`STORE_BACKEND=firestore`, `VOICE_PROVIDER=gemini`).
- Firestore `(default)` in us-central1 (ADR-0006 accepted). Rules, indexes (with the `drafts.expires_at` TTL) and Storage rules released 5 Dec.
- Seed: `farmers/demo_ramesh` (48 docs) loaded with `seed/load.py`. Mandi prices loaded from `seed/mandi_snapshot/` with `make mandi-snapshot-load` (77 days per series; **synthetic placeholder ending 3 Dec** until a real backfill).
- Secrets on Cloud Run: `ADMIN_TOKEN`, `DATAGOV_API_KEY`.
- Firebase Android app `in.sarathi.app` with `apps/mobile/lib/firebase_options.dart`.
- `terraform plan` shows no drift after the 5 Dec apply.
- Local runs of `seed/load.py` and the mandi CLI may need `GRPC_DNS_RESOLVER=native` (gRPC's own DNS lookup failed on Yashu's Mac).

**B1. Bootstrap ✅** `infra/setup.sh` turns on the APIs Terraform needs and creates the versioned state bucket `gs://sarathi-516213-tfstate`.

**B2. Terraform ✅** (`infra/terraform/`, one `demo` environment, state prefix `demo`). Claude edits, runs `terraform plan -out=tfplan`, shows the diff, and applies only after your OK.

| File           | Resources |
| -------------- | --------- |
| `apis.tf`      | Run, Cloud Build, Artifact Registry, Vertex AI, Firestore, Firebase, Firebase Storage, Firebase Rules, Storage, Secret Manager, Cloud Scheduler, Text-to-Speech, FCM, IAM Credentials, Identity Toolkit, Logging, Monitoring, Cloud Trace, App Distribution |
| `iam.tf`       | Service account `sarathi-api` with Vertex AI User, Datastore User, Firebase Auth Admin (custom claims), FCM Admin, Log Writer, Metric Writer and Trace Agent. Service account `scheduler-invoker`. The `developers` list may impersonate `sarathi-api` (local dev, `infra/smoke.sh`). |
| `firestore.tf` | The `(default)` database, native mode, us-central1, delete-protected. Indexes and the drafts TTL live in `infra/firestore.indexes.json` (ticket 07b). |
| `storage.tf`   | Bucket `sarathi-516213-media` (uniform access, public access blocked, 30-day expiry on `uploads/`), linked to Firebase Storage; `sarathi-api` has Object Admin on it only |
| `secrets.tf`   | `admin-token` (generated by Terraform), `datagov-api-key` and `weather-api-key` (values added with `gcloud`, never in `.tf`); `sarathi-api` may read each |
| `registry.tf`  | Artifact Registry Docker repo `sarathi`, keeping the 10 newest images |
| `build.tf`     | Service account `cloud-build` and bucket `sarathi-516213-build` for `make deploy`. The default compute account has no roles in this project. |
| `run.tf`       | Cloud Run v2 `sarathi-api` as in HLD §17: timeout 3600 s, session affinity, concurrency 20, `min_instances` (0 now, 1 from 5 Dec), max 3, CPU always on, env from `app_env`, secrets from `secret_env`, public invoker. The image is ignored, because deploys own it. |
| `scheduler.tf` | `mandi-ingest-morning` (05:15), `mandi-ingest-evening` (20:30) and `briefing` (05:55) IST, with OIDC as `scheduler-invoker`, audience = the service URL. Created **paused** (`jobs_paused = true`) until tickets 11 and 16 ship the endpoints. |

Budget: by hand (A13), not in Terraform.

**B3. Firebase.**

1. ✅ `flutterfire configure` registered `in.sarathi.app` (`1:330634260595:android:0ef4b16af8873d09703a06`).
2. ✅ `firebase.json` and `.firebaserc` sit at the repo root. The emulator ports are auth 9099, firestore 8081 (8080 is the server) and storage 9199.
3. ✅ 5 Dec: `firebase deploy --only firestore:rules,firestore:indexes,storage` released the rules and indexes from `infra/`. Re-run it after any rules change.
4. Before phone login works on a device, add the SHA-1 and SHA-256 fingerprints to the Firebase Android app (ticket 25 comment).

**B4. First deploy ✅** `make deploy` runs `infra/deploy.sh`: Cloud Build runs as `cloud-build`, the image is tagged with the git SHA, then `gcloud run deploy --image` and a `/health` check. It is `/health`, not `/healthz`, because Cloud Run reserves paths ending in `z`.

**B5. Ongoing.**

- Every infra change goes through `terraform plan` → your OK → `apply`.
- Deploys are `make deploy` from `main`.
- **Open:** on 5 Dec evening, set `min_instances = 1` (plan → OK → apply).
- **Open:** 11 and 16 are live, so `jobs_paused = false` can go in the same apply if the scheduled ingest and 05:55 Briefing should run. Ingest runs against data.gov.in, which was down on 5 Dec; with `MANDI_SOURCE=snapshot` it uses the snapshot.
- **Open:** when data.gov.in is back, `make mandi-backfill && make mandi-snapshot-refresh` to replace the synthetic snapshot with real prices.
- ✅ `infra/smoke.sh` passes (5 Dec): `gemini-3.8-flash` on `global`, `gemini-3.8-live` audio on `us-central1`, secret readable, all as `sarathi-api`.

---

## Part C — Parallel agent work (two devs, 2–4 Dec)

**Status 5 Dec:**

- **Server lane (Yashu): done except 24.** Merged 4–5 Dec as PRs #4–#23: 03, 04, 05, 07a, 07b, 09a, 09b, 10, 11, 12, 13, 14, 16, plus follow-ups (mobile CI fix #7, Briefing text-only fallback #16, 09b reconnect fix #20, trend-card fix #22, Vertex location fix #23). Every PR had an automated review. Reviews caught, before merge, among others: the confirm-gate race that could save ₹5,000 after the farmer saw ₹400 (#11), undo-"last" voiding two entries (#15), non-atomic attendance undo (#17/#18), mandi trends mixing varieties (#12/#13), ingest dropping min-₹0 rows (#13), and a Firebase token in the WebSocket URL (#8).
- **Rishi's lane:** 06, 15a and 23a merged (#1, #2, #3, #21). 06 (#21) and 15a/23a were merged by their author without a clean review: #21 got a post-merge review (its one bug fixed in #22); **#2 (15a) was merged with changes still requested** (see open items below). **No PRs yet for 15, 17, 18, 19, 20, 21, 22, 23, 25** — the whole app lane and the crop doctor.
- **Sync points:** S1 (contract) ✅ 4 Dec. S2 (rules and seed live) ✅ 5 Dec. **S3 (spoken price question → `price_today` Card on the phone) waits on 18 and 19.** S4 (full PRD §8 script) waits on the app lane and 15.
- Ticket files with `Status: ready-for-human`: 09b (spike — the voice round trip is verified by `infra/smoke.sh`, but barge-in timing and time-to-first-audio over `/v1/live` still need a human with a token or the app), 11 (real backfill once data.gov.in is back), 24.

**Open items, 5 Dec (owner in brackets):**

1. **App lane: 18 → 19 → 20 → 25, then 21, 22** (Rishi). Nothing reaches the phone without them. Contract notes from 03: a confirm tap must send `card_version`; `price_today` rows carry `change_paise`; unknown card/message types are ignored, not fatal.
2. **15 crop doctor** (Rishi). Build the diagnosis client with `settings.diag_location` (`global`). The KB from 15a has English-only `timing`, `ppe`, `organic_ipm.options`, `escalate.when` and `symptoms`, and no `watch_for`, while the merged `remedy` Card needs `{hi,en}` for them — fix the KB or ticket 15 must not show those fields for `hi` (NF-24; never model-translated, invariant 6). Agronomist sign-off is still outstanding (all entries `review.status: draft`).
3. **Screen ids** (Yashu + Rishi). `protocol/fixtures/ws/navigate.json` uses `hisaab` + `party_id`; evals r05–r08 expect `worker_ledger` / `farm_books` + party name. Decide before 20/21.
4. **23a open questions** (Yashu): `hisaab_draft` credit/deductions argument; price questions about a past date. Malwi lines h15–h18, m04 need a native-speaker read.
5. **End-to-end voice on Cloud Run** (Yashu): `cd server && uv run python tools/live_cli.py --ws wss://sarathi-api-330634260595.us-central1.run.app/v1/live --token <Firebase ID token with farmer_id=demo_ramesh>`. Needs a test user from 25, or the app.
6. **Infra** (Yashu): `min_instances = 1` on 5 Dec evening; decide `jobs_paused`; real backfill when data.gov.in is back (Part B5).
7. **Known gaps, not in the §8 script:** worker/attendance Drafts can't be amended (say it again instead); an unknown worker name in attendance asks by voice only; undoing one line of an attendance Entry undoes the whole Entry.

The schedule in C.2 is the 2 Dec plan; server work ran about a day late, and the app lane is now the critical path.

Part C is now split between **two humans**, Yashu and Rishi. Each runs several Sonnet agents in parallel.

**Target:**

- **Feature-complete by the 3 Dec night sync.** 4 Dec morning is buffer.
- **4 Dec:** demo hardening (24).
- **5 Dec:** rehearsals.

### C.1 Who owns what

The split is by **lane**, so the two of you rarely touch the same files and only meet at the contract (`protocol/`) and at sync points.

| Lane | Person | Tickets | Why this person |
| ---- | ------ | ------- | --------------- |
| **Server spine and infra** | **Yashu** (main Opus session + up to 3 Sonnet agents) | 03★, 04, 05, 07a, 07b, 09a, 09b★, 10, 11, 12, 13, 14, 16, then 24★ | The critical path, plus everything that needs GCP credentials: the 09b spike, rules deploy, seed load, backfill, `make deploy`, `terraform apply` |
| **App, content and edge agents** | **Rishi** (up to 4 Sonnet agents) | 15a, 23a, 06, 18, 19, 20, 21, 22, 25, then 15, 17, 23 | The app is one codebase and needs a phone in hand. The server tickets here hang off his content (15a→15, 23a→23) or off the app's first run (25→17), and don't sit on the spine |

★ = Yashu's main session, not an agent.

**Splits made 2 Dec to shorten the critical path:**

- **07 → 07a + 07b.** 07a is the store and save transaction, which 10 needs. 07b is the rules, seed and admin routes, which the app needs. 07b starts right after 03 and merges after 07a.
- **09 → 09a + 09b.** 09a is the `VoiceProvider` interface, `FakeVoiceProvider` and the WebSocket gateway. It's agent work with no credentials. 09b is the ADK adapter and the human spike. **10 now waits on 09a, not on Gemini billing.**
- **Relaxed edges:**
  - 05 starts alongside 04;
  - 12 needs only 10 (11 only for its live smoke);
  - 14 needs only 13;
  - 16 needs 10 and 06, and builds against fake `summary_today()` providers;
  - 18 starts `core/audio/` before 03;
  - 20 starts against the emulator once 19 is in.

### C.2 Schedule

Each block is about half a day. A ticket starts when its blockers are merged. Merge as soon as a PR is green and reviewed, not at the end of a block.

| Block | Yashu: main session | Yashu: agents | Rishi: agents | Sync / exit check |
| ----- | ------------------- | ------------- | ------------- | ----------------- |
| **2 Dec PM** | **03★** (contract) · A12 billing · data.gov.in key · give Rishi access (C.5) | 04, 05 | 15a, 23a, 06 · 18 starts `core/audio/` and the playback spike on a phone | **S1, 03 merged = contract freeze.** Rishi reviews the Dart half of 03 before merge |
| **2 Dec night** | 09b★ spike, if A12 is through (else AI Studio fallback) | 09a, 07a, 07b | 19, 18 (`core/live/`) | 04, 05 and 06 merged; overnight agents may run, and their PRs are reviewed in the morning |
| **3 Dec AM** | Merge 07a/07b → `firebase deploy --only firestore,storage` → load seed into `demo_ramesh` → `make deploy` | **10** (the biggest ticket; watch it), 11 | 20 (against the emulator, then real data), 15a/23a wrap-up | **S2: rules and seed live.** Rishi's app reads real Firestore; 09a and 07a merged |
| **3 Dec PM** | 09b on Cloud Run · `make deploy` after each server merge | 12, 13 | 15, 17, 23 (after 10) · 18 on the phone against Cloud Run | **S3:** "आज सोयाबीन का भाव?" spoken on the phone → `price_today` Card |
| **3 Dec night** | Review and merge · run the PRD §8 script | 14, 16 | 21, 22, 25 | **S4, feature-complete:** the full script runs on one phone, rough edges allowed. Decide cuts (C.4) |
| **4 Dec** | **24★** · `jobs_paused = false` once 11 and 16 are live | bug fixes | bug fixes · judge install path test (24) | Script passes on both phones |
| **5 Dec** | `min_instances = 1` in the evening · rehearsals ×2 | — | — | Script passes 3 times in a row; backup video recorded |
| **6 Dec** | `make reset-demo`, pre-warm, go | | | |

**Critical path (2 Dec):** 03 → 05 → 07a → 10 → 13 → 14 → full script. All of it merged by 5 Dec.

**Critical path (5 Dec):** 18 → 19 → 20 → 25 → S3/S4 on the phone → 24 → rehearsals. If the app lane can't finish 21/22 in time, use the C.4 cuts (22 first) and demo the §8 script from the orb, cards and Hisaab screens.

### C.3 How to run agents

- **One ticket, one worktree, one branch, one PR.**
  - Start an agent with `claude --worktree t-19-cards --model sonnet`, then `/implement .scratch/demo-day/issues/19-app-cards.md`.
  - `/implement` drives `/tdd` at the seams in `CLAUDE.md` and runs `/code-review` before the PR.
- **About 3–4 agents per person** is the most you can review. Content tickets (15a, 23a) need little review, so Rishi can run four early on.
- **Review:**
  - Each person reviews their own lane's PRs, in an Opus session with `/code-review main` if needed.
  - Server PRs from Rishi's lane (06, 15, 17, 23) also get a quick look from Yashu, who owns the server spine.
  - Any `protocol/` change after S1 needs **both** of you.
- **Merging:** rebase on `main`, `make test` green, then squash-merge. Update the ticket's `Status:` and `## Comments` in the same PR.
- **What actually ran (4–5 Dec):** Yashu's main session acted as orchestrator. Each ticket was a background Sonnet agent in its own worktree, which opened a PR with Rishi as reviewer. A PR watcher (`gh pr list` every 60 s) started a reviewer agent on each new head. Reviews on Yashu's PRs are COMMENT reviews marked CLEAN/BLOCKING, because GitHub forbids approving your own PR. A PR merges (squash) when its review is clean and CI is green; stacked PRs are rebased with `git rebase --onto origin/main <old base>`. Please wait for the automated review before merging your own PRs.
- **Deploys:**
  - Both of you can deploy. Run `make deploy` only from an up-to-date `main`, and say so in chat first, so the two of you don't deploy over each other mid-rehearsal.
  - Yashu owns `terraform apply` and `firebase deploy`. Rishi asks in chat when he needs an infra change.
  - Rishi develops the app against `make dev` on his laptop (dev flavour, through `adb reverse tcp:8080 tcp:8080`) or against Cloud Run (demo flavour).
- **Syncs:** a 10-minute call at S1–S4. Bring what merged, what's blocked and what's next.

### C.4 Shared files and cuts

**Rules for files several tickets touch:**

- **`server/sarathi/main.py`:** one `include_router` line per ticket.
- **Registries:** the tool registry, card registry, router and `Makefile` targets get one-line additions only.
- **Lock files:**
  - `uv.lock` conflict: take `main`'s version, then run `uv lock`.
  - `pubspec.lock` conflict: take `main`'s version, then run `flutter pub get`.
- **ARB files:**
  - 19 sets the layout. Every other app ticket adds keys with its own prefix (`orb…`, `home…`, `crop…`, `login…`).
  - On a conflict, keep both sides and run `flutter gen-l10n`.
- **`settings.py`:**
  - A new setting needs a default that works for the demo.
  - If Cloud Run needs a different value, say so in the PR. Yashu updates `terraform.tfvars` and applies.
- **`infra/`:** Yashu only, except 07b's rules and index files.

**Cut candidates, decided at S4 if needed:**

Cheapest first. Check each against PRD §7 before cutting.

1. 22 price widget (keep the mic widget).
2. 23 audio smoke (keep the text eval).
3. 11 live ingest (demo on `MANDI_SOURCE=snapshot`).
4. 17 voice onboarding (judges use the sample farm from 25).

Never cut:

- the confirm gate (10, 13);
- 25's sample farm;
- anything in the PRD §8 script.

### C.5 Rishi's setup

1. ✅ **Access (2 Dec).** Yashu granted Firebase, GCP and GitHub access in the consoles. If impersonating `sarathi-api` fails for him (the live tests in 15 and 23, `infra/smoke.sh`), add his account to `developers` in `terraform.tfvars` and apply.
2. **Phone login.** Rishi adds his debug keystore SHA-1 and SHA-256 to the Firebase Android app `in.sarathi.app` (`cd apps/mobile/android && ./gradlew signingReport`). Ticket 25 needs it.
3. **Rishi's machine:**
   - clone, then `cd server && uv sync`, then `cd apps/mobile && flutter pub get`;
   - `firebase login` and `gcloud auth application-default login`;
   - Claude Code with the mattpocock skills plugin (A10);
   - `make test` green;
   - `make emulators` runs.
4. **Reading.** `CLAUDE.md`, `apps/mobile/CLAUDE.md`, HLD §6 and §8, and this Part C.

### C.6 Ticket graph

```mermaid
flowchart LR
  classDef done fill:#ddd,stroke:#999,color:#555
  classDef yashu fill:#dbeafe,stroke:#2563eb
  classDef rishi fill:#dcfce7,stroke:#16a34a
  T01[01 server scaffold]:::done --> T03[03 protocol ★]:::done
  T02[02 mobile scaffold]:::done --> T03
  T01 --> T04[04 money & units]:::done
  T01 --> T06[06 price analytics]:::done
  T04 -. merge after .-> T05[05 ledger core]:::done
  T03 --> T07a[07a store & save txn]:::done
  T05 --> T07a
  T03 --> T07b[07b rules, seed, admin]:::done
  T07a -. merge after .-> T07b
  T03 --> T09a[09a voice gateway]:::done
  T09a --> T09b[09b live adapter & spike ★]:::done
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
  T15a[15a crop KB]:::done --> T15[15 crop doctor]:::rishi
  T10 --> T15
  T10 --> T17[17 onboarding]:::rishi
  T03 --> T18[18 app audio & live]:::rishi
  T03 --> T19[19 app cards]:::rishi
  T19 --> T20[20 app data & reports]:::rishi
  T07b --> T20
  T18 --> T21[21 photo, briefing, push]:::rishi
  T20 --> T21
  T18 --> T22[22 widgets]:::rishi
  T20 --> T22
  T23a[23a eval datasets]:::done --> T23[23 eval runners]:::rishi
  T10 --> T23
  T07b --> T25[25 phone login & sample farm]:::rishi
  T20 --> T25
  T09b --> T24[24 demo hardening ★]:::yashu
  T16 --> T24
  T21 --> T24
  T22 --> T24
  T23 --> T24
  T25 --> T24
```

Blue = Yashu, green = Rishi, grey = done (5 Dec). Dotted = may start in parallel, merge in order.

### C.7 Ticket index

| #   | Ticket                                       | Lane  | Blocked by                  | Owns (paths)                                                  |
| --- | -------------------------------------------- | ----- | --------------------------- | ------------------------------------------------------------- |
| 01  | Server scaffold and CI ✅                    | —     | —                           | `server/` skeleton, `Makefile`, `.github/`                    |
| 02  | Mobile scaffold ✅                           | —     | —                           | `apps/mobile/` skeleton                                       |
| 03  | Protocol contracts ★ ✅                      | Yashu | 01, 02                      | `protocol/`, `server/sarathi/gateway/protocol.py`, `apps/mobile/lib/core/protocol/` |
| 04  | Money and units ✅                           | Yashu | 01                          | `server/sarathi/domain/{money,units}.py`                      |
| 05  | Ledger core ✅                               | Yashu | 04 (merge only)             | `server/sarathi/domain/{ledger,workers}.py`                   |
| 06  | Price analytics and briefing text ✅         | Rishi | 01                          | `server/sarathi/domain/{prices,briefing}.py`, `server/sarathi/i18n/*/briefing.yaml` |
| 07a | Store and save transaction ✅                | Yashu | 03, 05                      | `server/sarathi/store/`                                       |
| 07b | Rules, demo seed and admin routes ✅         | Yashu | 03 (merge after 07a)        | `server/sarathi/admin/`, `seed/demo_farmer.yaml`, `seed/load.py`, `infra/*.rules`, `infra/firestore.indexes.json` |
| 08  | Infra and deploy ★ ✅                        | Yashu | 01 (+ Part A)               | `infra/terraform/`, `infra/*.sh`, `firebase.json`, `.firebaserc` |
| 09a | Voice gateway ✅                             | Yashu | 03                          | `server/sarathi/gateway/` (WebSocket), `server/sarathi/voice/{provider,fake}.py` |
| 09b | Live adapter and spike ★ ✅                  | Yashu | 09a, 08, A12                | `server/sarathi/voice/adk_live.py`, `server/tools/live_cli.py` |
| 10  | Coordinator and confirm gate ✅              | Yashu | 07a, 09a                    | `server/sarathi/coordinator/`, `server/sarathi/domain/confirm.py` |
| 11  | Mandi ingest and backfill ✅                 | Yashu | 06, 07a                     | `server/sarathi/integrations/agmarknet.py`, `server/sarathi/jobs/mandi_*`, `server/sarathi/content/mandis_mp.yaml`, `seed/mandi_snapshot/` |
| 12  | Mandi agent ✅                               | Yashu | 10 (11 for live smoke)      | `server/sarathi/agents/mandi/`                                |
| 13  | Hisaab: money entries ✅                     | Yashu | 10                          | `server/sarathi/agents/hisaab/` (entries, parties), REST tap routes |
| 14  | Hisaab: workers, attendance, totals ✅       | Yashu | 13                          | `server/sarathi/agents/hisaab/` (workers, queries)            |
| 15a | Crop KB content ✅                           | Rishi | —                           | `server/sarathi/content/crop_kb/`, `evals/crop_photos/`       |
| 15  | Crop doctor                                  | Rishi | 10, 15a                     | `server/sarathi/agents/crop_doctor/`, `server/sarathi/integrations/diag_model.py` |
| 16  | Roundup and briefing ✅                      | Yashu | 10, 06                      | `server/sarathi/jobs/briefing.py`, `server/sarathi/integrations/{tts,fcm}.py`, coordinator roundup tool |
| 17  | Onboarding and profile                       | Rishi | 10, 04                      | `server/sarathi/agents/profile/`                              |
| 18  | App: audio and live session                  | Rishi | 03 (`core/live/` only)      | `apps/mobile/lib/core/{audio,live}/`, `apps/mobile/lib/features/orb/` |
| 19  | App: cards                                   | Rishi | 03                          | `apps/mobile/lib/features/cards/`, `apps/mobile/lib/core/format/`, l10n layout |
| 20  | App: data and reports                        | Rishi | 19, 07b                     | `apps/mobile/lib/core/data/`, `features/{home,hisaab,mandi}/` |
| 21  | App: photo, briefing, push, navigation       | Rishi | 18, 20                      | `features/{crop,briefing}/`, `platform/notifications/`, router deep links |
| 22  | Android widgets                              | Rishi | 18, 20                      | `platform/widgets/`, `android/…/widgets/`                     |
| 23a | Eval datasets ✅                             | Rishi | —                           | `evals/*.yaml`                                                |
| 23  | Eval runners                                 | Rishi | 10, 23a                     | `evals/*.py`, `make evals`                                    |
| 25  | Phone login and sample farm                  | Rishi | 07b, 20                     | `features/auth/`, `/v1/me/*` routes, sample-farm copy         |
| 24  | Demo hardening ★                             | Yashu (+ Rishi on 5 Dec) | 09b, 16, 21, 22, 23, 25 | cross-cutting; human-led                          |

---

## Questions for you

1. **Which HLD recommendations do you disagree with?** This plan assumes all of D-1 to D-12. ADR-0006 is now accepted; the Firestore database exists in us-central1.
2. **Tickets: local files or GitHub Issues?** They are local files in `.scratch/` now. Claude can publish them as GitHub Issues with native blocking links, which gives both of you one board.

*Resolved 30 Nov:* the Android package is `in.sarathi.app` (registered in Firebase); billing is owned by bhaaratnext, who also creates the budget.
