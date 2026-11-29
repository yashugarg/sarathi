# Sarathi — Implementation Plan (Demo Day)

|            |                                                                                              |
| ---------- | -------------------------------------------------------------------------------------------- |
| **Date**   | 29 Nov 2026 (Part A status updated 30 Nov)                                                                                  |
| **Target** | Demo Day, 6 Dec 2026                                                                         |
| **Inputs** | [`PRD.md`](./PRD.md), [`HLD.md`](./HLD.md), [`../GLOSSARY.md`](../GLOSSARY.md), [`adr/`](./adr/) |
| **Tickets**| [`../.scratch/demo-day/issues/`](../.scratch/demo-day/issues/): one file per ticket, with blocking edges |

The plan has three parts:

- **Part A** is what only a human can do: accounts, billing, consoles, devices.
- **Part B** is what Claude does from the CLI and Terraform once Part A is done.
- **Part C** is the ticket graph that parallel Claude agents (Sonnet) work through.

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

**Status 30 Nov:** done, apart from **A12 (Gemini billing)**. Details:

- Project: **`sarathi-516213`**.
- Billing account: `018A3B-791E76-CFB148`, a free trial with ₹28,569 credit for 90 days. Its owner is `bhaaratnext@gmail.com`.
- Repo: `github.com/yashugarg/sarathi`.

| #   | Step                                                        | Status (30 Nov, checked from the CLI)                                                                                                     |
| --- | ----------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------- |
| A1  | Free trial                                                  | ✅                                                                                                                                         |
| A2  | Project, owners                                             | ✅ `sarathi-516213`                                                                                                                         |
| A3  | Firebase, Blaze, no hand-made Firestore DB                  | ✅                                                                                                                                         |
| A4  | Anonymous + Phone sign-in, SMS region India, test numbers   | ✅                                                                                                                                         |
| A5  | Vertex AI APIs; Gemini Live tested in Hindi                 | ⛔ APIs are on (`aiplatform.googleapis.com` enabled), but Gemini is blocked on a trial billing account → **A12**                          |
| A6  | CLI login                                                   | ✅ gcloud, ADC and the Firebase CLI as `garg.y2001@gmail.com`, with owner-level permissions on the project (verified with `testIamPermissions`) |
| A7  | data.gov.in API key                                         | ✅ (hand it over in Part B; it goes straight into Secret Manager)                                                                          |
| A8  | Mobile toolchain                                            | ✅ Flutter 3.50.1, Android SDK 35.0.1, licences accepted, single `adb` (A14 closed). `adb` is no longer on `PATH`; add `export PATH="$HOME/Library/Android/sdk/platform-tools:$PATH"` to `~/.zshrc` for `adb devices` |
| A9  | GitHub repo                                                 | ✅                                                                                                                                         |
| A10 | mattpocock skills plugin                                    | ✅                                                                                                                                         |
| A11 | Demo phones                                                 | ✅                                                                                                                                         |
| A13 | CLI account access                                          | ✅ for the project. The CLI account has **no access to the billing account**, so Part B can't create the budget alert. Either grant `garg.y2001@gmail.com` *Billing Account Costs Manager* on `018A3B-791E76-CFB148`, or create the $50/$100 budget by hand in *Billing → Budgets & alerts* as bhaaratnext. |

### Open items

**A12. Get Gemini billed (blocks the voice spike, ticket 09).** The console says it plainly: *"Free Trial Welcome credit no longer applies to Gemini platform usage. Upgrade to a paid billing account."* While the project sits on a **trial** billing account, Gemini on Vertex won't run, whatever credits are attached. So the hackathon $100 only helps once it sits on a **non-trial** account. Signed in as `bhaaratnext@gmail.com`:

1. **Redeem the hackathon coupon** (the organisers' link, or *Billing → Credits → Redeem credit*).
   - **If it creates its own billing account** (common for event coupons), and that account doesn't show the "Welcome credit no longer applies" banner: link the project to it (*Billing → Account management → My projects → ⋮ on `sarathi-516213` → Change billing*). Done; skip step 2. $100 covers the demo estimate ($25–50). The cost is that the trial credit goes unused, which is fine.
   - **If it lands on the trial account** `018A3B-…`: go to step 2.
2. **Upgrade the trial account to paid** (the *Upgrade* button on the banner). Upgrading costs nothing by itself. The remaining ₹28,569 trial credit and the $100 coupon stay and are used first, and the card is charged only beyond them. It can't be undone. The $50/$100 budget alerts (A13) are the guardrail.
3. **Check what the coupon pays for:** *Billing → Credits* → the coupon's *Applies to* should be "All services" or include Vertex AI. The next day, check *Billing → Reports* (service = Vertex AI, credits shown) to confirm Gemini cost is being offset.
4. **Finish A5:** *Gemini platform → Studio → Live*, region **us-central1**: try `gemini-3.8-live` in Hindi and note any allowlist error (D-1).

*If billing is stuck for more than a day:* the ticket 09 spike can run on the **Gemini Developer API free tier** with an AI Studio key (`GOOGLE_GENAI_USE_VERTEXAI=FALSE`, no code change), using **synthetic data only**, because free-tier data may be used for training (NF-12). Everything farmer-facing stays on Vertex.

---

## Part B — Claude: CLI and Terraform (can start now; Vertex smoke checks wait for A12)

Claude runs this from the main session, not from parallel agents, because it needs your credentials and your approval before each `terraform apply`. It is ticket **08**.

**B1. Bootstrap (gcloud).** Create the Terraform state bucket `gs://<project>-tfstate` (versioned, us-central1) and turn on the minimum APIs Terraform needs (serviceusage, cloudresourcemanager, iam).

**B2. Terraform (`infra/terraform/`, a single `demo` environment).** Claude writes this, runs `terraform plan`, shows you the diff, and applies after your OK.

| File           | Resources                                                                                                                                                                                                                                                                                                        |
| -------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `apis.tf`      | Turns on Run, Cloud Build, Artifact Registry, Vertex AI, Firestore, Firebase, Firebase Storage, Storage, Secret Manager, Cloud Scheduler, Text-to-Speech, FCM, IAM Credentials, Identity Toolkit, Logging, Monitoring, Billing Budgets, App Distribution                                                           |
| `iam.tf`       | Service account `sarathi-api` with Vertex AI User, Datastore User, Storage Object Admin (bucket-scoped), Secret Accessor, Firebase Messaging Admin, Firebase Auth Admin (custom claims), Log Writer, Trace Agent. Service account `scheduler-invoker` with Run Invoker on the service.                              |
| `firestore.tf` | The `(default)` Firestore database in native mode, in the location from ADR-0006, plus composite indexes from HLD §9.1                                                                                                                                                                                         |
| `storage.tf`   | Bucket `<project>-media` (us-central1, uniform access, 30-day lifecycle on `uploads/`), linked to Firebase Storage                                                                                                                                                                                              |
| `secrets.tf`   | Secrets `datagov-api-key`, `weather-api-key` and `admin-token`. `admin-token` is generated by Terraform; Claude adds the other values with `gcloud secrets versions add`, so they never sit in `.tf` files.              |
| `registry.tf`  | Artifact Registry Docker repo `sarathi`                                                                                                                                                                                                                                                                         |
| `run.tf`       | Cloud Run v2 service `sarathi-api`, configured as in HLD §17: timeout 3600 s, session affinity, `min_instances` variable (0 now, 1 on demo day), env vars and secret refs, public invoker (the app authenticates with Firebase tokens). `lifecycle.ignore_changes = [image]`, because deploys go through `gcloud run deploy --source`. |
| `scheduler.tf` | Jobs `mandi-ingest` (05:15 and 20:30) and `briefing` (05:55), time zone Asia/Kolkata, OIDC with `scheduler-invoker`                                                                                                                                                                                            |
| `budget.tf`    | Billing budget with alerts at $50 and $100 to the owner's email                                                                                                                                                                                                                                                 |

**B3. Firebase (CLI).**

1. `flutterfire configure` registers the Android app (`in.sarathi.app` ⚠ see Questions) and writes `firebase_options.dart`.
2. `firebase deploy --only firestore:rules,storage` deploys the rules from `infra/` (ticket 07 writes them; Claude deploys).

**B4. First deploy.** Run `make deploy` to ship ticket 01's hello-world server. `curl /healthz` returns 200, which proves the pipeline end to end.

**B5. Ongoing.** Every infra change goes through `terraform plan` → your OK → `apply`. Deploys are `make deploy` from `main` only. Set `min_instances = 1` on 5 Dec evening.

---

## Part C — Parallel agent work

### C.1 How to run agents

- **One ticket per agent per git worktree.** For example: `claude --worktree t-05-ledger --model sonnet` and then `/implement .scratch/demo-day/issues/05-ledger-core.md`. `/implement` drives `/tdd` at the seams agreed in `CLAUDE.md` and runs `/code-review` before committing.
- **Or let one session fan out.** In a main Opus session, `/implement-spec .scratch/demo-day/spec.md` works through the ticket graph and runs implementer subagents on every ready ticket. Use this when you want hands-off; use per-worktree sessions when you want to watch each one.
- **The frontier** is the set of tickets whose `Blocked by` tickets are all `done`. Start every frontier ticket you have capacity for. 4–5 agents at once is the practical ceiling for two humans reviewing.
- **Merging.** Each agent opens a PR from `t/NN-slug`. A human, or an Opus review session running `/code-review main`, reviews it. Merge in number order when several land together. Shared registries (tool registry, router, card registry) only ever get one-line additions, so conflicts stay trivial.
- **Main session (Opus, with you):** tickets 03 (contracts), 08 (infra) and 09 (voice spike) touch credentials or the contract everyone depends on, so keep them close.

### C.2 Ticket graph

```mermaid
flowchart LR
  T01[01 server scaffold] --> T03[03 protocol contracts]
  T02[02 mobile scaffold] --> T03
  T01 --> T04[04 money & units]
  T04 --> T05[05 ledger core]
  T01 --> T06[06 price analytics & briefing text]
  T01 --> T08[08 infra & deploy ★]
  T03 --> T09[09 voice gateway & spike ★]
  T08 --> T09
  T05 --> T07[07 store, rules & demo seed]
  T03 --> T07
  T09 --> T10[10 coordinator & confirm gate]
  T07 --> T10
  T06 --> T11[11 mandi ingest & backfill]
  T07 --> T11
  T10 --> T12[12 mandi agent]
  T11 --> T12
  T10 --> T13[13 hisaab: money entries]
  T13 --> T14[14 hisaab: workers & totals]
  T12 --> T14
  T15a[15a crop KB content] --> T15[15 crop doctor]
  T10 --> T15
  T10 --> T17[17 onboarding & profile]
  T12 --> T16[16 roundup & briefing]
  T14 --> T16
  T15 --> T16
  T03 --> T18[18 app: audio & live session]
  T02 --> T18
  T03 --> T19[19 app: cards]
  T07 --> T20[20 app: data & reports]
  T19 --> T20
  T18 --> T21[21 app: photo, briefing, push]
  T20 --> T21
  T18 --> T22[22 android widgets]
  T20 --> T22
  T23a[23a eval datasets] --> T23[23 eval runners]
  T10 --> T23
  T16 --> T24[24 demo hardening ★]
  T21 --> T24
  T22 --> T24
  T23 --> T24
  T07 --> T25[25 phone login & sample farm]
  T20 --> T25
  T25 --> T24
```

★ = main session with a human. 15a and 23a are content tickets with no code blockers; start them on day 1.

### C.3 Waves (target dates)

| Wave | Dates            | Tickets (parallel within a wave)                                                       | Exit check                                                                                    |
| ---- | ---------------- | -------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------- |
| 0    | 29 Nov           | Part A; **01**, **02**; start **15a**, **23a**                                         | `make test` green on empty server; `flutter run` shows a blank app on the emulator             |
| 1    | 29–30 Nov        | **03★**, **04**, **06**, **08★**, then **05**                                          | Fixtures validate on both sides; ledger golden tests pass; `/healthz` live on Cloud Run        |
| 2    | 30 Nov–1 Dec     | **09★**, **07**, **11**, **18**, **19**                                                | Hindi talk round trip from laptop CLI via Cloud Run; app plays audio from a fake server; 90 days of prices in Firestore |
| 3    | 1–3 Dec          | **10**, then **12**, **13**, **15**, **17**, **20**                                    | Voice: "आज सोयाबीन का भाव?" → `price_today` card; "रामू को 500 दिए" → confirm → saved           |
| 4    | 3–4 Dec          | **14**, **16**, **21**, **22**, **23**, **25**                                          | Full PRD §8 script runs on the demo phone, rough edges allowed                                 |
| 5    | 4–5 Dec          | **24★**, bug fixes, evals, rehearsals ×2 a day                                         | Script passes 3 times in a row on both phones; backup video recorded                           |
| Demo | 6 Dec            | `make reset-demo`, pre-warm, go                                                        | —                                                                                             |

### C.4 Ticket index

| #   | Ticket                                       | Blocked by       | Owns (paths)                                                  |
| --- | -------------------------------------------- | ---------------- | ------------------------------------------------------------- |
| 01  | Server scaffold and CI                       | —                | `server/` skeleton, `Makefile`, `.github/`                    |
| 02  | Mobile scaffold                              | — (needs A8)     | `apps/mobile/` skeleton                                       |
| 03  | Protocol contracts ★                         | 01, 02           | `protocol/`, `server/sarathi/gateway/protocol.py`, `apps/mobile/lib/core/protocol/` |
| 04  | Money and units                              | 01               | `server/sarathi/domain/{money,units}.py`                      |
| 05  | Ledger core                                  | 04               | `server/sarathi/domain/{ledger,workers}.py`                   |
| 06  | Price analytics and briefing text            | 01               | `server/sarathi/domain/{prices,briefing}.py`                  |
| 07  | Store, rules and demo seed                   | 03, 05           | `server/sarathi/store/`, `server/sarathi/admin/`, `seed/`, `infra/*.rules`, `infra/firestore.indexes.json` |
| 08  | Infra and deploy ★                           | 01 (+ Part A)    | `infra/terraform/`, `infra/*.sh`, `server/Dockerfile`         |
| 09  | Voice gateway and spike ★                    | 03, 08           | `server/sarathi/{gateway,voice}/`, `server/tools/live_cli.py` |
| 10  | Coordinator and confirm gate                 | 07, 09           | `server/sarathi/coordinator/`                                 |
| 11  | Mandi ingest and backfill                    | 06, 07           | `server/sarathi/integrations/agmarknet.py`, `server/sarathi/jobs/mandi_*`, `server/sarathi/content/mandis_mp.yaml`, `seed/mandi_snapshot/` |
| 12  | Mandi agent                                  | 10, 11           | `server/sarathi/agents/mandi/`                                |
| 13  | Hisaab: money entries                        | 10               | `server/sarathi/agents/hisaab/` (entries, parties), REST tap routes |
| 14  | Hisaab: workers, attendance, totals          | 12, 13           | `server/sarathi/agents/hisaab/` (workers, queries)            |
| 15a | Crop KB content                              | —                | `server/sarathi/content/crop_kb/`, `evals/crop_photos/`       |
| 15  | Crop doctor                                  | 10, 15a          | `server/sarathi/agents/crop_doctor/`, `server/sarathi/integrations/diag_model.py` |
| 16  | Roundup and briefing                         | 12, 14, 15       | `server/sarathi/jobs/briefing.py`, `server/sarathi/integrations/{tts,fcm}.py`, coordinator roundup tool |
| 17  | Onboarding and profile                       | 10               | `server/sarathi/agents/profile/`                              |
| 18  | App: audio and live session                  | 02, 03           | `apps/mobile/lib/core/{audio,live}/`, `apps/mobile/lib/features/orb/` |
| 19  | App: cards                                   | 03               | `apps/mobile/lib/features/cards/`, `apps/mobile/lib/core/format/`, l10n |
| 20  | App: data and reports                        | 07, 19           | `apps/mobile/lib/core/data/`, `features/{home,hisaab,mandi}/` |
| 21  | App: photo, briefing, push, navigation       | 18, 20           | `features/{crop,briefing}/`, `platform/notifications/`, router deep links |
| 22  | Android widgets                              | 18, 20           | `platform/widgets/`, `android/…/widgets/`                     |
| 23a | Eval datasets                                | —                | `evals/*.yaml`                                                |
| 23  | Eval runners                                 | 10, 23a          | `evals/*.py`, `make evals`                                    |
| 25  | Phone login and sample farm                  | 07, 20           | `features/auth/`, `/v1/me/*` routes, sample-farm copy         |
| 24  | Demo hardening ★                             | 16, 21, 22, 23, 25 | cross-cutting; human-led                                      |

---

## Questions for you

1. **Which HLD recommendations do you disagree with?** You said "most". This plan assumes all of D-1 to D-12. ADR-0006 (Firestore in us-central1) is marked *proposed* until you confirm, because it is the one that's hard to undo.
2. **Tickets: local files or GitHub Issues?** They are local files in `.scratch/` now. Once A9 is done, Claude can publish them as GitHub Issues with native blocking links, which gives both of you one board.
3. **Android package name.** The default is `in.sarathi.app`. It is permanent once registered in Firebase and the Play Store.
4. **Who owns billing (A1)?** That person receives the budget alerts.
