# Sarathi — High-Level Design (Demo Day)

|             |                                                                                                         |
| ----------- | ------------------------------------------------------------------------------------------------------- |
| **Status**  | v0.2 — describes the code on `main`                                                                     |
| **Date**    | 6 Dec 2026                                                                                              |
| **Target**  | Demo Day, **6 Dec 2026** (PRD phase P0)                                                                 |
| **Inputs**  | [`PRD.md`](./PRD.md) (approved), [`adr/`](./adr/), [`../GLOSSARY.md`](../GLOSSARY.md)                   |
| **Owners**  | Rishi Patidar, Yashu Garg                                                                               |

> This document describes **how** we build the P0 scope in the PRD: what runs where, which repos and services exist, and how the pieces talk to each other. Requirement IDs (V-, H-, M-, C-, P-, R-, W-, O-, X-, NF-) refer to the PRD. Items marked **⚠ verify** are facts not yet confirmed; §21 lists them. Items marked **🟡 decision** are listed in §20. Gaps between this design and the code are in §22.

---

## 1. TL;DR

For Demo Day we ship **three things we write** and **one cloud project** that holds everything else:

1. **`apps/mobile`**: Flutter Android app. It handles the Talk screen, cards, reports and two home-screen widgets. It **never talks to Gemini directly**.
2. **`server`**: one Python service (`sarathi-api`) on **Cloud Run, us-central1**. It runs:
   - **FastAPI**: a WebSocket for live voice, a small REST API, and internal job endpoints.
   - **One live coordinator** on the Gemini Live API, called through the `google-genai` SDK. The coordinator runs the Tools itself.
   - **Three domain agents** (Mandi, Hisaab, Crop doctor), built as tool modules on a **pure-Python domain core** that does all the maths.
3. **`infra` + `seed` + `evals`**: Firestore rules, deploy scripts, demo data and the Hindi test sets.
4. **The GCP/Firebase project** provides:
   - Vertex AI: the Gemini Live model and a Gemini multimodal model.
   - Cloud Text-to-Speech, Firestore, Firebase Auth, Storage and FCM.
   - Cloud Scheduler and Secret Manager.

The app streams microphone audio to our server over a WebSocket. The server relays it to Gemini Live and runs the tools Gemini calls. It streams audio back to the app and also pushes **typed cards** that are built from tool results, never from model text. Reports update live because the app listens to Firestore directly, while **all writes go through the server**.

It is a **modular monolith in a monorepo**, not microservices. With two developers and nine days, every extra deployable is a liability. The module boundaries in §7 are drawn so we can split services later without rewrites.

```mermaid
flowchart LR
  subgraph Phone["Android phone"]
    APP["Flutter app<br/>talk · cards · reports"]
    WID["Home-screen widgets<br/>Bolo mic · Mandi price"]
    WID -- deep link --> APP
  end

  subgraph GCP["Google Cloud — us-central1"]
    API["sarathi-api (Cloud Run)<br/>FastAPI + google-genai Live<br/>WS /v1/live · REST · /internal/jobs"]
    LIVE["Vertex AI<br/>Gemini Live (voice)"]
    MM["Vertex AI (global)<br/>Gemini multimodal<br/>(crop diagnosis)"]
    TTS["Cloud TTS<br/>(briefing audio)"]
    SCHED["Cloud Scheduler"]
    SM["Secret Manager"]
  end

  subgraph FB["Firebase (same project)"]
    AUTH["Auth"]
    FS[("Firestore")]
    ST[("Storage<br/>photos · briefing audio")]
    FCM["Cloud Messaging"]
  end

  EXT1["data.gov.in<br/>Agmarknet prices"]
  EXT2["Weather API<br/>(P0 stretch)"]

  APP <-- "WebSocket: PCM audio + JSON events" --> API
  APP -- "REST (taps, /v1/me)" --> API
  APP -- "read-only listeners (offline cache)" --> FS
  APP -- "photo upload" --> ST
  APP -- "sign-in" --> AUTH
  FCM -- "push: briefing, data refresh" --> APP

  API <-- "bidi stream" --> LIVE
  API --> MM
  API --> TTS
  API -- "Admin SDK: all writes" --> FS
  API --> ST
  API --> FCM
  API --> SM
  SCHED -- "OIDC HTTP" --> API
  API --> EXT1
  API -.-> EXT2
```

---

## 2. Scope of this HLD

**In (P0, from PRD §6):**

- Voice orb with barge-in and clarifying questions (V-1/2/3/5/8), roll-up across agents (V-6), basic memory (V-7) and basic network fallback (V-9).
- Hisaab: core entries with confirm and undo, worker terms, attendance and piece work, balances, totals, season summary and sale price check (H-1–9, 18–22).
- Mandi: today's prices, trend, comparison, freshness, a shared daily fetch and a 90-day backfill (M-1/2/3/6/7/8/9).
- Crop doctor: photo plus voice, top-3 causes, safe remedies, escalation, basic grounding and a disclaimer (C-1/3/4/5/8/9).
- Morning briefing (in-app plus push) and the agent feed (P-1/2/3).
- Reports: Home, Farm books, Price analysis, "sunao" button, open-by-voice (R-1/2/3/5/7).
- Widgets: Bolo mic and Mandi price (W-1/W-2).
- Voice onboarding with bigha units and in-context permissions (O-2/3/8); basic consent (O-4 basic).
- Validated tools only (X-2). Offline reads (H-16, P0 part).

**Out for Demo Day, but the design must not block it:**

- Live video (C-2 stretch).
- Offline writes (H-16 P1).
- WhatsApp statements.
- Admin web console (X-4).
- Session continuity beyond the Live limits (V-12; resumption is switched on but not hardened).
- iOS, IVR, other languages.

---

## 3. Architecture decisions

| #       | Decision                                                                                                                                                                                                                          | Why                                                                                                                                                                                                                                                                                                                                                                                 | Alternative rejected                                                                                                                                                          |
| ------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **AD-1**  | **Monorepo**: app, server, infra, seed data, evals and docs in one Git repo.                                                                                                                                                       | Two developers and one protocol shared by app and server; atomic changes across the WS protocol, cards and tools; one place for the demo-reset script.                                                                                                                                                                                                                         | Separate app and server repos: every protocol change becomes two PRs.                                                                                                         |
| **AD-2**  | **Modular monolith**: one deployable server (`sarathi-api`) containing the gateway, agents, domain core, mandi ingestion and briefing jobs.                                                                                        | One container, one deploy, one log stream. Jobs run as internal HTTP endpoints called by Cloud Scheduler.                                                                                                                                                                                                                                                                      | Microservices per agent: extra network hops inside every voice turn, plus IAM and deploy overhead for nothing.                                                                 |
| **AD-3**  | **Server-proxied voice**: the app streams audio to *our* WebSocket; the server holds the Gemini Live session through the `google-genai` Live API.                                                                                                             | Tools run next to the data with server-side validation (X-2). No model credentials on the phone (NF-13). The app's protocol is ours, so swapping the model or moving to a cascaded STT→LLM→TTS stack needs no app update (NF-15). Added latency is negligible because Cloud Run and Vertex are both in us-central1; the long leg (India → US) exists either way. | App connects directly to Gemini Live with ephemeral tokens. Tools would run on the phone, the app would be coupled to the vendor SDK, and Firebase AI Logic doesn't reach the newest Live model. |
| **AD-4**  | **One live coordinator, three domain agents as tool modules.** The Gemini Live session has one system prompt and about 20 function tools grouped by domain. Each "agent" is a Python module that owns its tools, prompt section, cards and proactive jobs. Heavy reasoning (crop diagnosis) runs as a separate non-live model call inside a tool. | Agent hand-offs inside a live audio stream are where real-time demos break (dead air, lost context, voice changes). A single voice with routed tools gives the "agents" UX (feed shows which agent acted) with the reliability of one session. It matches the team's "three agents as tools" plan and the PRD's X-1 pattern (an agent declares tools, cards and jobs). | ADK sub-agent transfer in live mode for every request.                                                                                                                         |
| **AD-5**  | **Firestore: server-only writes, client read-only listeners.** Security rules deny all client writes to ledger, prices and feed collections.                                                                                       | "Live reports" (§7.6) and offline reads (H-16 P0) come for free from Firestore listeners and the offline cache. The model can never write data except through validated server tools (X-2).                                                                                                                                                                                 | Client writes with rules: ledger validation would be split across rules and code.                                                                                              |
| **AD-6**  | **Money as integer paise. Projections (balances, summaries) are recomputed from entries by pure functions inside the same Firestore transaction that commits an entry.**                                                             | Deterministic numbers (H-18), no drift, and easy golden tests. At demo scale (hundreds of entries) a full recompute is a few milliseconds.                                                                                                                                                                                                                                       | Incremental counters: drift bugs, and undo/edit are hard.                                                                                                                     |
| **AD-7**  | **Draft → confirm gate enforced in code.** Money tools only create *drafts*. A draft becomes an entry only via a tap, or via a `hisaab_confirm` tool call that the server accepts **only if code classified the farmer's reply to the current card version as a "yes", and the spoken read-back matched the card** (§9.2, §9.4). | "No money without haan" (H-2) must not depend on the model obeying a prompt.                                                                                                                                                                                                                                                                                                    | Prompt-only confirmation.                                                                                                                                                      |
| **AD-8**  | **Cards come from tool results, not from model text.** Every tool returns `{for_model, card}`. The server sends `card` to the app and `for_model` (a compact JSON plus a Hindi `speak` hint) to Gemini.                              | Every number on screen comes from code (H-18, M-2). Every voice turn yields a visual (V-3).                                                                                                                                                                                                                                                                                     | Model emits UI JSON.                                                                                                                                                           |
| **AD-9**  | **Python server** (FastAPI + `google-genai` Live API).                                                                                                                                                                            | Google's Python SDKs have the most mature Live support and samples. The team can share one language for agents, jobs and the domain core. The coordinator runs Tools itself, so it calls the Live API directly; ADK's tool loop would add nothing (`voice/adk_live.py`).                                                                                                                                                                                                                                      | Node or Go: thinner Live SDK support.                                                                                                                                         |
| **AD-10** | **Briefing = computed facts → Hindi template → pre-generated TTS audio file.** No LLM in the number path.                                                                                                                         | Numbers stay deterministic, playback works on weak networks (P-2), and it costs nothing at play time.                                                                                                                                                                                                                                                                           | Generate the briefing live through Gemini Live on tap.                                                                                                                         |
| **AD-11** | **No web app for Demo Day.** Demo operations (reset, bind phone, trigger briefing, backfill) are admin and job REST endpoints plus `make` targets for the mandi CLI.                                                                                         | Nothing on the demo script needs a browser.                                                                                                                                                                                                                                                                                                                                    | A Next.js admin app now.                                                                                                                                                       |
| **AD-12** | **Region us-central1 for all compute and AI** (ADR-0006). Firestore is in us-central1 (D-2). Exception: `DIAG_MODEL` is served only from the Vertex `global` location.                                                                                                                              | Vertex Live has no India region. Tool calls read Firestore several times per turn, so co-locating it with the server keeps voice latency down (NF-3).                                                                                                                                                                                                                         | Firestore in asia-south1: about 250 ms per server round trip × several reads per tool.                                                                                          |

---

## 4. Components and deployables

| Component                                                                   | Kind                           | Runtime / where                          | Responsibilities                                                                                                                                                                                                                                                                       |
| --------------------------------------------------------------------------- | ------------------------------ | ---------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Sarathi Android app**                                                     | We build                       | Flutter, Android 10+                     | Audio capture and playback, WS client, orb UX, card rendering, reports from Firestore listeners, photo capture and compression, widgets, FCM handling, onboarding UI shell                                                                                                              |
| **sarathi-api**                                                             | We build                       | Cloud Run (us-central1), Python 3.12     | WS gateway, live coordinator (`google-genai` Live), tools, domain core, REST (taps, `/v1/me`, briefing), internal jobs (mandi ingest, briefing), admin and demo endpoints                                                                                                                                              |
| **Gemini Live** (`LIVE_MODEL`, 🟡 D-1)                                       | Managed                        | Vertex AI us-central1                    | Speech-to-speech conversation, VAD, barge-in, function calling, input and output transcription                                                                                                                                                                                          |
| **Gemini multimodal** (`DIAG_MODEL`)                                        | Managed                        | Vertex AI `global` (ADR-0006)            | Photo diagnosis with structured output and grounding                                                                                                                                                                                                                                   |
| **Cloud Text-to-Speech** (Chirp 3 HD, voice per locale: `hi-IN`, `en-IN`)                              | Managed                        | Google Cloud                             | Briefing audio (MP3). Same voice name as the Live voice so the persona stays consistent: `hi-IN-Chirp3-HD-Despina` and `en-IN-Chirp3-HD-Despina` (`integrations/tts.py`).                                                                                                            |
| **Firestore**                                                               | Managed                        | Firebase / GCP                           | All business data; real-time listeners and offline cache for the app                                                                                                                                                                                                                   |
| **Firebase Auth**                                                           | Managed                        | Firebase                                 | Phone OTP sign-in (linked to the anonymous account created on first launch), custom claim `farmer_id`; Firebase test numbers for CI and rehearsal                                                                                                                                                                                                         |
| **Cloud Storage for Firebase**                                              | Managed                        | Firebase                                 | Crop photos (`uploads/{farmerId}/…`), briefing audio (`briefings/{farmerId}/{date}.mp3`)                                                                                                                                                                                                |
| **FCM**                                                                     | Managed                        | Firebase                                 | Morning-briefing notification; data messages that refresh widgets                                                                                                                                                                                                                      |
| **Cloud Scheduler**                                                         | Managed                        | GCP                                      | `mandi-ingest` at 05:15 and 20:30 IST; `briefing` at 05:55 IST (OIDC → `/internal/jobs/*`)                                                                                                                                                                                              |
| **Secret Manager**                                                          | Managed                        | GCP                                      | `datagov-api-key`, `admin-token` (generated by Terraform), `weather-api-key` (declared, unused)                                                                                                                                                                                                                                         |
| **Firebase App Distribution**                                               | Managed                        | Firebase                                 | Ship APKs to our phones (judges get a QR → APK download, §19)                                                                                                                                                                                                                                                          |
| **data.gov.in (Agmarknet)**                                                 | External                       | —                                        | Daily mandi prices plus 90-day history (**⚠ verify** API and history availability; see §11)                                                                                                                                                                                           |
| **Weather API**                                                             | External, P0 stretch           | —                                        | Rain warning in the briefing (P-6). 🟡 D-8                                                                                                                                                                                                                                             |

**Not needed for Demo Day:**

- A vector DB: the crop knowledge base is small enough to put straight into the prompt (§12).
- Redis or Memorystore: session state lives in process because Cloud Run session affinity keeps a WS on one instance.
- Pub/Sub, a separate web app, API Gateway.

---

## 5. Repository layout (monorepo `sarathi/`)

```
sarathi/
├── apps/
│   └── mobile/                     # Flutter app (Android first; iOS folder kept, unused)
│       ├── lib/
│       │   ├── app/                # bootstrap, router (go_router), theme, flavor, locale, l10n (hi, en)
│       │   ├── core/
│       │   │   ├── protocol/       # WS message + card models (mirror of /protocol)
│       │   │   ├── live/           # LiveChannel + LiveSession: WS client, state machine, reconnect
│       │   │   ├── audio/          # AudioCapture (PCM16 16k), AudioPlayer (PCM 24k)
│       │   │   ├── data/           # Firestore repositories (read-only), models, offline banner
│       │   │   ├── briefing/       # briefing source + MP3 playback
│       │   │   ├── photo/          # camera, compress (≤ 300 KB), upload, image.attached
│       │   │   ├── format/         # ₹ Indian grouping, dates, bigha display
│       │   │   ├── ui/             # shared widgets, colours, icons
│       │   │   └── api/            # (empty; REST calls live next to their feature)
│       │   ├── features/
│       │   │   ├── auth/           # login (phone OTP), welcome choice, splash, current farmer id
│       │   │   ├── home/           # Home v2: briefing in place, three agent cards, mic (R-1, P-1)
│       │   │   ├── orb/            # Talk screen: voice mode, captions, card stack (V-1..3)
│       │   │   ├── cards/          # card registry + one widget per card type (§8.3)
│       │   │   ├── hisaab/         # Farm books, Worker ledger (R-2)
│       │   │   ├── mandi/          # Price analysis (R-3)
│       │   │   ├── crop/           # photo button, Diagnosis screen
│       │   │   ├── briefing/       # Briefing player
│       │   │   └── onboarding/     # (empty; onboarding runs as a voice Session)
│       │   └── platform/           # ⟵ ALL OS-specific code behind interfaces (NF-17)
│       │       ├── widgets/        # HomeWidgets (home_widget) + fake
│       │       ├── notifications/  # FCM, permission prompts
│       │       └── audio_session/  # Android audio focus / comms mode + fake
│       ├── android/app/src/main/kotlin/in/sarathi/app/widgets/   # AppWidgetProviders (mic, price)
│       ├── integration_test/       # FakeLiveServer (no flow tests yet)
│       └── test/                   # widget, golden, contract and unit tests
├── server/
│   ├── pyproject.toml              # uv; ruff; pytest; import-linter
│   ├── sarathi/
│   │   ├── main.py                 # FastAPI app factory and wiring
│   │   ├── settings.py             # every env var (pydantic-settings)
│   │   ├── gateway/                # WS /v1/live, /v1/me, auth, protocol (de)serialisation, per-session tool relay
│   │   ├── voice/                  # ⟵ the only code that knows Gemini Live
│   │   │   ├── provider.py         # VoiceProvider interface (NF-15)
│   │   │   ├── adk_live.py         # GeminiLiveProvider on the google-genai Live API
│   │   │   └── fake.py             # FakeVoiceProvider (scripted, for tests)
│   │   ├── coordinator/            # prompt builder, tool registry, confirm gate, roundup, open_screen
│   │   ├── agents/                 # one package per agent: tools + prompt.<locale>.md (+ cards)
│   │   │   ├── hisaab/             # also the REST tap routes
│   │   │   ├── mandi/
│   │   │   ├── crop_doctor/
│   │   │   ├── profile/            # onboarding + profile updates
│   │   │   └── stub/               # get_time: the smallest Agent, kept as an example
│   │   ├── domain/                 # ⟵ PURE Python: stdlib + pydantic, no I/O (golden-tested)
│   │   │   ├── money.py            # paise, Indian formatting, number words, amount parsing
│   │   │   ├── ledger.py           # entry types, validation, balances, summaries
│   │   │   ├── workers.py          # terms: yearly / daily / per-unit accrual
│   │   │   ├── prices.py           # trend, % change, hi/lo, ranking, sale check, pinned variety
│   │   │   ├── units.py            # bigha ↔ acre per district
│   │   │   ├── confirm.py          # yes/no classifier for the confirm gate
│   │   │   └── briefing.py         # facts → localised template
│   │   ├── store/                  # Store over a Backend seam: firestore.py, memory.py, transactions
│   │   ├── integrations/           # agmarknet, diag_model, tts, fcm, storage, photos, firebase_auth
│   │   ├── jobs/                   # mandi_ingest, backfill, mandi_cli, briefing (HTTP-triggered)
│   │   ├── admin/                  # demo reset and bind, sample farm copy, seed loader, auth guards
│   │   ├── i18n/<locale>/*.yaml    # spoken templates, confirm lexicon, errors
│   │   └── content/
│   │       ├── crop_kb/            # curated soybean + wheat problems & remedies (YAML, SCHEMA.md)
│   │       └── mandis_mp.yaml      # mandi master list (names ↔ Agmarknet codes, variety order)
│   ├── tools/live_cli.py           # talk to the Live provider or to /v1/live from a laptop
│   ├── tests/{unit,integration}/
│   └── Dockerfile
├── protocol/                       # ⟵ single source of truth for app↔server contract
│   ├── ws_messages.schema.json
│   ├── cards.schema.json
│   └── fixtures/{ws,cards}/        # example messages; both sides' tests load these
├── infra/
│   ├── firestore.rules
│   ├── firestore.indexes.json
│   ├── storage.rules
│   ├── rules-tests/                # emulator tests for both rule files (make test-rules)
│   ├── terraform/                  # APIs, SAs, IAM, Firestore, buckets, secrets, registry, Cloud Run, scheduler
│   ├── setup.sh                    # one-time: Terraform state bucket
│   ├── deploy.sh                   # Cloud Build (own SA) → gcloud run deploy --image
│   └── smoke.sh                    # as sarathi-api: call Vertex, read a secret
├── seed/
│   ├── demo_farmer.yaml            # Ramesh ji: profile, plots, 3 workers, ~4 weeks of entries
│   ├── mandi_snapshot/rows.json    # frozen prices for MANDI_SOURCE=snapshot
│   └── load.py                     # CLI over admin/seed.py
├── evals/                          # datasets, runners and scorer (evals/README.md)
│   ├── *_utterances.yaml, confirm_replies.yaml, roundup_misc.yaml, demo_context.yaml
│   ├── crop_photos/labels.yaml     # photo candidates and labels (photos not committed)
│   ├── audio/                      # SCRIPTS.md + manifest.yaml for recorded clips
│   └── run_text_evals.py, run_audio_smoke.py, run_crop_evals.py, scoring.py
├── docs/                           # PRD.md, HLD.md, adr/, agents/
├── Makefile                        # make help lists every target
└── .github/workflows/              # server.yml, mobile.yml (§17)
```

**Import rules, enforced in CI:**

- `domain/` imports nothing from `google.*`, `firebase_admin`, `yaml` or `fastapi`, nor from `store/`, `voice/`, `integrations/`, `gateway/`, `coordinator/`, `agents/`, `jobs/` or `admin/` (import-linter).
- `agents/` may import `domain/`, `store/` and `integrations/`, but **not** `voice/` (import-linter).
- `gateway/` imports nothing from `google.*` (import-linter).
- Only `voice/` (Live) and `integrations/` (the diagnosis call) import `google.genai` or `google.adk`. import-linter reduces external packages to `google`, so a source-scanning test in `tests/unit/voice/test_adk_live.py` enforces this one.

These rules make NF-15 real: replacing Gemini Live means writing a new `voice/` adapter.

---

## 6. Mobile app (Flutter)

### 6.1 Main packages

| Concern            | Package                                                                                     |
| ------------------ | ------------------------------------------------------------------------------------------- |
| State, DI          | `flutter_riverpod`                                                                          |
| Routing, deep link | `go_router`; handles `sarathi://talk` and `sarathi://screen/<name>`                        |
| WebSocket          | `web_socket_channel`                                                                        |
| REST               | `http` (`/v1/me/*`, `/v1/briefings/today`). Card taps go over the WebSocket as `ui.action`  |
| Mic capture        | `record`: PCM16 stream, 16 kHz mono, `echoCancel` and `noiseSuppress` on, voice-communication source |
| Streaming playback | `flutter_pcm_sound`: 24 kHz PCM16 feed with instant flush (barge-in)                        |
| Briefing playback  | `just_audio` (MP3 from Storage), `path_provider`                                            |
| Firebase           | `firebase_core`, `firebase_auth`, `cloud_firestore` (offline persistence on), `firebase_storage`, `firebase_messaging` |
| Charts             | None: charts are drawn with `CustomPainter`                                                 |
| Photo              | `image_picker` (camera) + `image` (resize and re-encode to ≤ 300 KB, NF-4)                  |
| Permissions        | `permission_handler`                                                                        |
| Saved settings     | `shared_preferences` (chosen language)                                                      |
| Widgets            | `home_widget` + Kotlin `AppWidgetProvider` (RemoteViews)                                    |
| Formatting         | `intl` (`NumberFormat.currency(locale: 'en_IN')` gives ₹1,85,000)                           |
| Calls              | `url_launcher` (`tel:18001801551` for KCC, C-5)                                             |
| Tests              | `flutter_test`, `fake_cloud_firestore`                                                      |

### 6.2 Live session state machine (client)

```
idle ──tap orb / mic widget──▶ connecting ──ws open + session.ready──▶ listening
listening ──server audio──▶ speaking ──interrupted / turn.complete──▶ listening
listening|speaking ──card(entry_confirm)──▶ (same state; card stack shows confirm)
any ──60 s silence / back / session.end──▶ closing ──▶ idle
any ──ws drop──▶ reconnecting (3 tries, backoff) ──fail──▶ degraded (spoken+shown error, tap UI)
```

- The **WebSocket opens when the app comes to the foreground**; the **Live session opens on orb tap**. This hides the TLS and auth setup, about 300–600 ms.
- **Barge-in**: when the server sends `interrupted`, the player flushes its buffer immediately. Captions mark the turn as cut off.
- **Voice feedback**: Talk shows a live voice-level meter computed on the phone from the captured PCM frames (`core/audio/level_meter.dart`), and the farmer's captions appear as soon as the first partial transcript arrives.
- **Cards update in place**: a card that arrives again with the same `card_id` replaces the shown one instead of being added twice (e.g. `entry_saved` after a tap and again from `hisaab_confirm`).
- **Hold-to-talk** (D-7) has no switch in the app. `LiveSession` still supports it (`setHoldToTalk`, `activity.start` / `activity.end`), and so do the protocol and the server (`LIVE_HOLD_TO_TALK=true` turns automatic VAD off). Turning it back on needs a UI control plus that env var.
- **Echo**: on speakerphone, Gemini's own voice can trigger barge-in. Mitigations, in order:
  1. Android AEC through the voice-communication source.
  2. Mute mic frames while Sarathi is audible (half-duplex). This is **on by default** (`LiveConfig.halfDuplex`), so barge-in by voice is off until echo is checked on the demo phones.
  3. Hold-to-talk (latent, see above).

### 6.3 Screens (P0)

| Screen (route)                | Data source                                                                 | PRD     |
| ----------------------------- | --------------------------------------------------------------------------- | ------- |
| Splash, Login, Welcome (`/splash`, `/login`, `/welcome`) | Firebase Auth; `POST /v1/me/bootstrap`, `/v1/me/sample-farm` | O-1 |
| Home (`/`)                    | `farmers/{f}`, `summaries/{season}`, `parties`, `prices_today` (main crop), today's Briefing. Briefing plays in place; three agent cards; mic at the bottom | R-1, P-1 |
| Talk (`/orb`)                 | WS events (captions, cards, agent status). `?autostart=1` starts a Session at once | V-1..6  |
| Farm books (`/farm-books`)    | `summaries/{season}`, `parties` (balances), `entries` (recent)             | R-2, H-7/8 |
| Worker ledger (`/worker-ledger`) | `entries` where `party_id == x`, `parties/{x}`                           | H-8     |
| Price analysis (`/prices`)    | `price_series/{crop}_{mandi}`, `prices_today/{crop}`                        | R-3, M-1..3 |
| Diagnosis (`/diagnosis`)      | the latest Diagnosis cards plus the photo                                   | C-1/3/4/5 |
| Briefing player (`/briefing`) | `POST /v1/briefings/today` plus the MP3 from Storage                       | P-1/2   |

The crop photo shows a "sending" overlay while it uploads. It times out after 25 s and is cancelled by back (`core/photo/photo_flow.dart`).

Onboarding has no screen of its own: it is a Session in `mode: onboarding`, and permission prompts come from `notice` cards.

The `feed` collection is written by the server and preloaded by the app, but no screen shows it since Home v2.

**"सुनाओ" (R-5).** The card payload already holds a `speak` string, so the app sends `ui.speak {card_id}` and the server makes the live session say it. Cards on Talk carry the button (all but `price_today`, which has its own speak icon, and `entry_confirm`), and so does the Diagnosis result. The report screens' charts don't have one.

**Voice navigation (R-7)**: the `open_screen` tool sends `navigate {screen, params}` and the app routes to that screen. Canonical screen ids are `home`, `farm_books`, `worker_ledger`, `price_analysis`, `diagnosis`, `briefing_player`; params are `party_id`, `party` (a name) or `crop`. The router also accepts the older ids `orb`, `hisaab`, `prices` and `briefing` (`app/router.dart`).

### 6.4 Offline (P0 = reads only, 🟡 D-11)

- **The report data is preloaded.** On app start and on reconnect, the app opens listeners for everything the report screens need, whether or not they have been opened: the farmer doc, summaries, Parties, Entries for the current and previous Season, `prices_today` and the Price series for the farmer's crops and Mandis. That is a few hundred small documents. The Firestore offline cache then serves **every** report screen with no network, including screens never opened while online.
- A first launch with no network at all has nothing cached. It shows an empty state that says so; this is acceptable for P0.
- Data screens show an offline banner with the "as of" time once data has come only from the cache for 4 s.
- The Talk screen shows "No network" (`orbOffline`). It is shown, not spoken: there is no bundled audio clip.
- There is no tap-entry fallback and no `/v1/entries:tap` endpoint. Offline writes and queued voice capture are P1.

### 6.5 Localisation (NF-24, V-11)

Localisation is built in from the first commit. The demo ships **`hi` (default) and `en`**, and adding a regional language is a **content-only** change.

| Layer                | How it's localised                                                                                                                                                                       |
| -------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| App UI               | Flutter `gen_l10n` with ARB files (`app_hi.arb`, `app_en.arb`). ICU placeholders and plurals; no string concatenation. Locale order: the language saved in the app (`shared_preferences`), then the device locale, then `hi` (`app/locale_provider.dart`). |
| Cards                | The server sends **structured values plus `speak`**. The app owns every visible label (ARB keys per card type), so a Card renders in any locale from the same payload.                    |
| Feed                 | Stored as `kind` + `params`, rendered by the app through ARB. No stored sentences.                                                                                                       |
| Spoken text          | `speak`, Briefing templates and error messages come from per-locale template files on the server (`server/sarathi/i18n/<locale>/*.yaml`), selected by the Session locale.                 |
| Prompts              | Persona and agent prompt files per locale (`prompt.<locale>.md`). The farmer context is the same for every locale.                                                                       |
| Numbers and dates    | `domain/money.py` and the date helpers take `locale`. Indian digit grouping everywhere; number words per locale (Hindi, Indian English "two lakh").                                         |
| Content              | Crop KB, crops and Mandis carry `names{hi,en,…}` and per-locale text fields. A remedy field missing in the farmer's locale is left off the card; it is never translated at runtime (§20).       |
| Voice                | The Live voice is `LIVE_VOICE` (Despina). The Briefing TTS voice is picked per locale from `VOICES[locale]` in `integrations/tts.py`.                                                       |
| Fonts                | Bundled Noto Sans plus Noto Sans Devanagari. Other scripts (Gujarati, Gurmukhi…) are added with their locale.                                                                             |

**Rule of thumb:** code identifiers and stored enums are English (`labour_advance`), and every word a farmer sees or hears is looked up by locale. Farm terms stay farm terms in each language (EN UI shows "Advance (peshgi)").

---

## 7. Server (`sarathi-api`)

### 7.1 Layers

```mermaid
flowchart TB
  subgraph sarathi-api
    GW["gateway/<br/>WS + REST, Firebase ID-token auth,<br/>client protocol"]
    VP["voice/ VoiceProvider<br/>(google-genai Live ↔ Gemini Live)"]
    CO["coordinator/<br/>prompt builder · tool registry ·<br/>confirm gate · roll-up · card emitter"]
    subgraph agents["agents/"]
      HA["hisaab"]
      MA["mandi"]
      CA["crop_doctor"]
      PA["profile"]
    end
    DOM["domain/ (pure)<br/>ledger · workers · prices · money · units · briefing"]
    STORE["store/ Firestore repos + txns"]
    INT["integrations/<br/>agmarknet · diag model · tts · fcm · weather"]
    JOBS["jobs/ + admin/"]
  end
  GW --> VP
  VP <--> CO
  CO --> agents
  agents --> DOM
  agents --> STORE
  agents --> INT
  JOBS --> agents
  GW --> CO
```

### 7.2 Live session lifecycle (one farmer conversation)

1. **Connect.** The app opens `wss://…/v1/live` with a Firebase ID token. The gateway verifies it and reads the `farmer_id` claim.
2. **Start.** On `session.start {mode: talk|onboarding|briefing_followup}`:
   1. The coordinator loads the **farmer context snapshot**: profile, plots, crops, mandis, workers with terms, today's open drafts and the last 5 feed items. It renders a compact Hindi-first system instruction (§7.3).
   2. `VoiceProvider.open()` (`GeminiLiveProvider` in `voice/adk_live.py`) opens `client.aio.live.connect()` with a `LiveConnectConfig` that sets:
      - the voice name;
      - input and output transcription on;
      - session resumption on;
      - context-window compression on;
      - response modality AUDIO;
      - automatic VAD off only when `LIVE_HOLD_TO_TALK=true`.
   3. It returns `session.ready`, then **re-sends the Card for every open Draft** of this farmer, so a confirm interrupted by a dropped connection carries on in the new Session (§9.2).
3. **Stream.** Binary frames from the app go to `send_realtime_input(audio=audio/pcm;rate=16000)`. Live server messages come back as follows:
   - audio parts become binary frames to the app;
   - transcription events become `caption`;
   - `interrupted` becomes `interrupted`;
   - `turn_complete` becomes `turn.complete`;
   - function calls run through the **tool registry** (§7.4).
4. **Tool call.** The coordinator:
   1. sends `agent.status {agent, state: working}` to the app, which animates the right agent in the feed;
   2. runs the tool;
   3. emits the `card` to the app (and writes a feed item where relevant);
   4. returns `for_model` to Gemini.
5. **GoAway / reconnect.** On Live connection recycling (about every 10 min) or a dropped socket, the provider reconnects with the stored resumption handle, at the turn boundary for GoAway. Audio frames are dropped during the reconnect; text and tool results retry once. A tool result for a call made before the reconnect goes to the model as a `[context update]` text turn. After 3 failed reconnects in a row the Session raises. The app's WS is untouched (V-12 groundwork). **⚠ verify** resumption under real GoAway on the demo network.
6. **End.** On `session.end`, 60 s of silence, or WS close: close the Live session and write session metrics (§17). **Open Drafts are not expired by the connection ending.** They belong to the farmer, live in Firestore, and expire only by TTL (15 min after their last change) or by an explicit cancel. Expired Drafts stay visible as "रद्द".

In-process session state is limited to things that are safe to lose: the resumption handle, the transcript buffer of the current turn, and caches. Cloud Run **session affinity** plus a WebSocket that is a single long request keep it on one instance. **Everything the confirm gate needs is in Firestore:** the Draft, the time its Card was shown, and the farmer's confirmation utterances with timestamps. If the connection or the instance dies, the app reconnects, a fresh Session reloads context and open Drafts from Firestore, and a pending confirmation can still complete by voice or tap.

**Context freshness.** The farmer context in the system instruction is a snapshot from Session start, used as a hint for names and defaults. It is never the source of truth: `find_party`, balances and every other Tool read the store. When a Tool changes the profile or Parties mid-Session (a new Worker, `update_profile`), its `for_model` returns the new entity, and the coordinator sends a short `[context update]` text turn into the Session. The Live API can't change the system instruction mid-Session. Reconnects and resumptions rebuild the snapshot.

### 7.3 Coordinator system instruction (structure)

```
[Persona]   You are Sarathi, a respectful Hindi farm assistant. Address the farmer as "{name} ji".
            Reply in simple Hindi (Malwa-friendly), ≤ 2 short sentences unless asked. (V-8)
[Language]  Always speak Hindi; understand Hindi-English mixing. (No language code exists for
            native-audio models; steer here — replaces the "set Hindi language code" setup step.)
[Hard rules]
  1. Never say a number (₹, quintal, %, date) that did not come from a tool result. Say the
     result's `speak` text for numbers, word for word. (H-18, M-2; checked in code, §9.4)
  2. Money: call hisaab_draft*, read the card back, then wait for the farmer's "haan".
     Only call hisaab_confirm after the farmer says yes. (H-2)
  3. If party / amount / type is missing or ambiguous, ask ONE short question. (V-5, H-5)
  4. Crop: never name a product not returned by diagnose_crop. Always say the disclaimer line
     the tool returns when present. (C-4, C-9)
  5. Prices are information, never "sell now" advice. (M-9)
[Farmer context]  compact YAML: profile, plots, crops+area, mandis, workers(name, alias, terms),
                  current season id, today's date (IST), open drafts.
[Agents]    short section per agent: when to use its tools, examples in Hindi.
```

The persona and hard rules live in `coordinator/persona.<locale>.md`, the agent sections in `agents/*/prompt.<locale>.md` (plus `agents/profile/prompt.onboarding.<locale>.md`, loaded only for `mode: onboarding`). `coordinator/prompt.py` assembles them by Session locale. The evals (§18) pin their behaviour.

### 7.4 Tool catalog (P0)

All tools validate inputs server-side (X-2) and return `{for_model: {...,"speak": "..."}, card?: Card}`.

**Timeouts.** The registry wraps every Tool in a deadline: **3 s** for reads, **8 s** for writes, **15 s** for `diagnose_crop`. If a read times out, it is cancelled and returns a typed `timeout` error with a Hindi `speak` ("अभी जवाब नहीं मिल रहा, फिर से पूछिए"). A write that times out is **not** cancelled mid-transaction. The model is told "still saving, check the screen", and the `entry_saved` Card follows if the idempotent commit lands. Integration calls (Vertex, TTS, data.gov.in) set their own client timeouts below the Tool deadline. Every timeout is logged with the Tool name.

| Agent       | Tool                                                                         | Does                                                                                                                                     | Card                            | PRD                  |
| ----------- | ---------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------- | -------------------- |
| Coordinator | `get_daily_roundup()`                                                        | Calls the agents' `summary_today()` in parallel, in code, and merges the results. The briefing job uses the same function.               | `roundup`                       | V-6, P-1             |
| Coordinator | `open_screen(screen, params?)`                                               | Navigates the app. `screen` is one of `home`, `farm_books`, `worker_ledger`, `price_analysis`, `diagnosis`, `briefing_player` (§6.3)     | — (`navigate` event)            | R-7                  |
| Mandi       | `get_prices_today(crop?, mandi?)`                                            | Modal, min and max price; change vs the previous reported day; data date and source; stale flag. `mandi` is a name or id as spoken; empty means all the farmer's mandis | `price_today`                   | M-1, M-6             |
| Mandi       | `get_price_trend(crop?, mandi?, days=7\|30\|90)`                              | Direction, % change, high and low with dates, one insight line (computed). Default 30 days, the farmer's first mandi                     | `price_trend`                   | M-2                  |
| Mandi       | `compare_mandis(crop?)`                                                      | Ranks the farmer's mandis by today's modal price, best marked, ₹ gap                                                                     | `mandi_compare`                 | M-3                  |
| Hisaab      | `find_party(name)`                                                           | Fuzzy match on name and aliases (Hindi/Latin transliteration); returns the match or candidates                                           | `clarify` (if > 1)              | H-5                  |
| Hisaab      | `hisaab_draft(kind?, party?, party_id?, amount_rupees?, date?, category?, credit?, crop?, qty?, rate_rupees?, mandi_id?)` | Creates a **draft**. `kind` is `labour_payment`, `labour_advance`, `input_purchase`, `udhaar_repayment`, `sale`, `other_expense` or `other_income`. Returns the missing fields if incomplete | `entry_confirm`                 | H-1, H-2             |
| Hisaab      | `hisaab_draft_worker(name, terms_kind?, amount_rupees?, unit?, start_date?)` | Draft for a new worker with terms (yearly, daily or per-unit)                                                                            | `entry_confirm`                 | H-19                 |
| Hisaab      | `hisaab_draft_attendance(date?, present[], half_day[], leave[], piece_work[{name, qty, unit}])` | One draft for the day's work; calling again for the same day adds to it. Earnings previewed from terms                                  | `entry_confirm` (multi-line)    | H-20                 |
| Hisaab      | `hisaab_amend(draft_id?, <draft fields>)`                                    | "नहीं, 400 था": updates the money draft and the card in place. Default: the latest open draft. Worker and attendance drafts are changed by calling their own tool again | `entry_confirm` (update)        | H-4 (P0 part)        |
| Hisaab      | `hisaab_confirm(draft_id?)`                                                  | **Gate (§9.2)**, then a transactional commit, projection recompute and sale price check                                                   | `entry_saved` (10 s undo)       | H-2, H-6, H-21       |
| Hisaab      | `hisaab_cancel(draft_id?)`                                                   | Drops the draft                                                                                                                          | `entry_cancelled`               | H-2                  |
| Hisaab      | `hisaab_undo(entry_id="last")`                                               | Soft-voids the entry, recomputes projections                                                                                             | `entry_voided`                  | H-3                  |
| Hisaab      | `get_balance(party?, party_id?)`                                             | Earned, paid and balance per the party's terms                                                                                           | `balance`                       | H-6, H-9             |
| Hisaab      | `get_totals(scope=season\|month, month?, category?, season_id?)`             | Sales, costs by category, profit                                                                                                         | `season_summary` / `month_totals` | H-7, H-22            |
| Hisaab      | `list_entries(party?, kind?, since?, limit=10)`                              | "पिछले हफ़्ते क्या क्या दिया?"                                                                                                          | `entry_list`                    | H-9                  |
| Crop        | `diagnose_crop(photo_id, crop, plot?, stage_days?, days_since_spray?, affected_share?, farmer_words)` | Out-of-band multimodal call (§12); returns top-3 with confidence, remedy from the curated KB, sources and the escalation flag. The crop the farmer named wins; `crop` may be corrected by the cross-crop fallback. One call per `photo_id`: a duplicate waits for the first and adds no cards | `diagnosis` + `remedy` (+ `notice`) | C-1, C-3, C-4, C-8   |
| Crop        | `escalate_to_expert(reason)`                                                 | KCC/KVK call card                                                                                                                        | `escalate`                      | C-5                  |
| Profile     | `onboarding_next()`                                                          | Which onboarding step is next (consent first) and what to ask; suggests mandis from the district                                         | `notice` (consent step)         | O-2, O-4             |
| Profile     | `record_consent()`                                                           | Records the spoken "yes" to the data notice on `farmers/{f}.consent`                                                                    | —                               | O-4                  |
| Profile     | `update_profile(locale?, name?, village?, district?, bigha_acres_factor?, crops?, plots?, mandi_ids?, workers?, dealer?, skip?)` | Onboarding writes; crops with area (bigha→acre via `units.py`). Refused until consent is recorded                                       | `profile`                       | O-2, O-8             |
| Profile     | `request_permission(permission)`                                             | Asks the app to request `mic`, `camera` or `notifications` now                                                                           | `notice` (`notice_kind: info`, `params.permission`) | O-3 |
| Stub        | `get_time()`                                                                 | Current time in IST. The smallest Agent, kept as an example                                                                              | —                               | —                    |

Tools are registered in each agent package's `AGENT = Agent(...)` (`agents/<name>/__init__.py` or `tools.py`), and agents in `coordinator/agents.py`.

The **sale price check (H-21)** is not a model tool. `hisaab_confirm` for a `sale` calls `domain.prices.check_sale(rate, crop, mandi, date)` in code and stores `vs_modal_paise` on the entry. The Hisaab agent asks the Mandi agent through a function call, not through the LLM.

### 7.5 REST endpoints

| Method + path                                           | Caller            | Purpose                                                                   |
| ------------------------------------------------------- | ----------------- | ------------------------------------------------------------------------- |
| `WS /v1/live`                                           | App               | The live voice Session (§8). Firebase ID token in the `Authorization` header |
| `POST /v1/me/bootstrap`                                 | App (after sign-in) | Creates `farmers/{uid}` if missing and sets the claim `farmer_id = uid`. An account already bound (e.g. by `/admin/demo/bind`) is never rebound |
| `POST /v1/me/sample-farm`                               | App (welcome screen) | Copies the demo seed into the caller's own tree (§16). Only a missing, blank or sample farm may be replaced, so it also serves "reset sample farm" |
| `POST /v1/drafts/{id}:confirm` · `:cancel`              | Tap               | Tap path for H-2. Same service method as the voice path; idempotent. `:confirm` needs `{"card_version": n}` in the body |
| `POST /v1/entries/{id}:undo`                            | Tap               | H-3                                                                       |
| `POST /v1/briefings/today`                              | App               | Get or generate today's briefing (on-demand fallback)                     |
| `POST /internal/jobs/mandi-ingest` · `/mandi-backfill?days=N` · `/briefing` | Cloud Scheduler (OIDC, **verified in app**, §16) | Jobs (§11, §13). The HTTP backfill is capped at 30 days |
| `POST /admin/demo/reset` · `/admin/demo/bind` · `/admin/briefing/run` | Us (`X-Admin-Token` header) | Demo ops (§19)                                                            |
| `GET /health`                                           | Cloud Run         | Liveness. Not `/healthz`: Cloud Run reserves paths ending in `z`          |

`/v1/me/*` is rate-limited per uid: 10 calls per route per minute, then 429. The app sends card taps over the WebSocket (`ui.action`); the REST tap routes serve a tap with no open Session.

---

## 8. App ↔ server real-time protocol

One WebSocket per app instance. **Binary frames carry audio only. Text frames carry JSON `{type, id, ts, ...}`.** The schemas live in `protocol/` and fixtures are shared by both sides' tests.

### 8.1 Client → server

| type                                 | Payload                                                       | Notes                                             |
| ------------------------------------ | ------------------------------------------------------------- | ------------------------------------------------- |
| *(binary)*                           | PCM16 LE, 16 kHz mono, about 40 ms per frame (1,280 bytes)    | Only between `session.start` and `session.end`    |
| `session.start`                      | `{mode, client_version, screen, locale}`                              | `mode`: `talk` · `onboarding`                     |
| `session.end`                        | `{}`                                                          |                                                   |
| `activity.start` / `activity.end`    | `{}`                                                          | Hold-to-talk only; no app switch today (§6.2)     |
| `ui.action`                          | `{card_id, action: confirm\|cancel\|undo\|choose, value?}`    | Tap on a card during a session. The server routes it into the same handlers and tells the model ("farmer tapped confirm"). |
| `ui.speak`                           | `{card_id}`                                                   | "सुनाओ" button                                    |
| `image.attached`                     | `{photo_id, storage_path, crop_hint?}`                        | After the Storage upload completes                |
| `ping`                               | `{}`                                                          | Every 20 s                                        |

### 8.2 Server → client

| type                       | Payload                                                     | Notes                                           |
| -------------------------- | ----------------------------------------------------------- | ----------------------------------------------- |
| *(binary)*                 | PCM16 LE, 24 kHz mono                                       | Model speech                                    |
| `session.ready`            | `{session_id}`                                              |                                                 |
| `caption`                  | `{role: farmer\|sarathi, text, final: bool}`                | From Live input and output transcription        |
| `interrupted`              | `{}`                                                        | Flush playback now                              |
| `turn.complete`            | `{}`                                                        |                                                 |
| `agent.status`             | `{agent: mandi\|hisaab\|crop\|sarathi, state: working\|done}` | Drives the "agents at work" UI                  |
| `card`                     | `{card_id, card_type, payload, replaces?: card_id}`        | §8.3. `replaces` handles in-place updates (corrections) |
| `navigate`                 | `{screen, params}`                                          | R-7                                             |
| `error`                    | `{code, message, recoverable}` (in the Session locale)                           | Always paired with spoken text if possible (NF-8) |
| `session.closed`           | `{reason}`                                                  |                                                 |

### 8.3 Card types (P0)

`price_today`, `price_trend`, `mandi_compare`, `entry_confirm`, `entry_saved`, `entry_cancelled`, `entry_voided`, `balance`, `season_summary`, `month_totals`, `entry_list`, `clarify` (options to tap), `diagnosis`, `remedy`, `escalate`, `roundup`, `briefing`, `profile`, `notice` (`notice_kind`: disclaimer, consent, error, info; permission prompts are `info`).

Every payload includes `speak` (a Hindi sentence with numbers in words plus digits, for read-back and "सुनाओ"), `as_of`, `source`, and only computed values.

---

## 9. Data model and ledger rules

### 9.1 Firestore collections

```
farmers/{farmerId}
  name, honorific, village, district, state, locale:"hi", bigha_acres_factor,
  main_crop, mandi_ids[], briefing_time:"06:00", consent:{version, at},
  current_season_id, onboarding_done[] (steps answered or skipped, O-2),
  sample?: true (a sample-farm copy; may be replaced by a reset), created_at
  ├── plots/{plotId}            name, area_acres, tenure: owned|leased|batai, crop_by_season{}
  ├── parties/{partyId}         name, aliases[], kind: labourer|dealer|trader|landowner|other,
  │                             terms?{kind: yearly|daily|per_unit, amount_paise|rate_paise,
  │                                    unit?, start_date, end_date?},
  │                             balance_paise (projection; +ve = farmer owes), earned_paise,
  │                             paid_paise, last_entry_at
  ├── drafts/{draftId}          kind, fields{}, missing[], presented_at, card_version,
  │                             status: open|confirmed|cancelled|expired, created_at,
  │                             updated_at, expires_at (TTL 15 min), spoken_ok_at?,
  │                             confirm_utterance?{text, at, decision},
  │                             readback_failed_version? (§9.4: voice confirm blocked for it)
  ├── entries/{entryId}         kind, party_id?, category?, amount_paise, qty?, unit?, rate_paise?,
  │                             crop?, plot_id?, mandi_id?, date, season_id, month:"2026-11",
  │                             credit: bool (udhaar), vs_modal_paise? (sales),
  │                             status: active|voided, source: voice|tap|seed,
  │                             utterance_text?, draft_id (idempotency), created_at,
  │                             voided_at?, voided_reason?
  ├── summaries/{seasonId}      sales_paise, costs_paise, profit_paise,
  │                             costs_by_category{}, by_month{"2026-11":{...}},
  │                             dues_to_pay_paise, dues_to_receive_paise, updated_at
  ├── diagnoses/{diagId}        photo_path, crop, plot_id?, answers{}, candidates[{problem_id,
  │                             names{hi,en}, confidence: high|medium|low, matched[]}],
  │                             remedy{...}, sources[], escalate: bool, model, created_at,
  │                             follow_up?{status: open|done, due, ask}  ← the Briefing asks once due
  ├── feed/{itemId}             agent, kind, params{}, card_type, ts   ← structured; the app renders the title from ARB
  └── briefings/{yyyy-mm-dd}    facts{}, locale, text, audio_path, generated_at, played_at?

mandis/{mandiId}                names{hi,en}, district, state, agmarknet_market, lat, lng
crops/{cropId}                  names{hi,en}, agmarknet_commodity ("Soyabean","Wheat",
                                "Bengal Gram(Gram)(Whole)" ⚠ verify), msp_paise_per_qtl?
price_series/{cropId}_{mandiId} variety, points[{date, min, modal, max, variety, arrivals_t?}]
                                (last 120 days, sorted; one variety per series, §11),
                                last_date, source, fetched_at      ← one-doc read for trends
prices_today/{cropId}           by_mandi{mandiId:{date, min, modal, max, prev_modal}}, as_of
ingest_runs/{runId}             job, started_at, rows, errors[], status   ← server only; no client reads
```

**Entry kinds (P0):**

- `labour_payment`, `labour_advance` (peshgi)
- `work_day` (present / half / leave per worker per date), `piece_work`
- `input_purchase` (category: seed / fertiliser / spray / diesel / equipment_rent / other; `credit` = udhaar)
- `udhaar_repayment`, `sale`, `other_expense`, `other_income`
- `worker_terms` (adding a worker creates the party and records the terms as an auditable entry)

**Indexes:** `entries` on (`season_id`, `date desc`), (`party_id`, `date desc`) and (`month`, `kind`).

### 9.2 Confirm gate (AD-7, ADR-0005)

The gate checks **what the farmer said**, not only that they spoke. It is keyed to the **Draft and its shown Card**, not to a connection.

```
hisaab_confirm(draft_id) accepted iff:
   draft.status == open AND draft.farmer_id == session.farmer_id AND draft.missing == []
   AND draft.spoken_ok_at is set AND draft.spoken_ok_at > draft.presented_at
   AND draft.card_version == version the farmer saw            # no amend since the "haan"
   AND number check passed for the read-back of this version  # §9.4
OR  path == tap on that card_version (ui.action / REST), with no further checks
```

**How `spoken_ok_at` gets set.** The coordinator keeps the farmer's **current-turn transcript**: input-transcription chunks accumulated since the last model turn, whether final or not. Each farmer turn that ends after a Draft's Card was shown is classified **in code** by `domain/confirm.py`:

- **Affirm** (`हाँ`, `हां जी`, `ठीक है`, `सही है`, `कर दो`, `लिख दो`, `yes`, `ok`, …): set `spoken_ok_at = turn time` and store `confirm_utterance`.
- **Negate or correct** (`नहीं`, `ना`, `गलत`, `मत`, `रुको`, `no`, or any number in the utterance, e.g. "नहीं, 400 था"): clear `spoken_ok_at`. The model is expected to `hisaab_amend` or `hisaab_cancel`.
- **Unclear** (anything else): nothing changes.

Rules: **negation wins** (`हाँ… नहीं` → negate), and a word list is a deliberately boring, testable classifier. The lexicon lives per locale in `server/sarathi/i18n/<locale>/confirm.yaml` (NF-24) and is pinned by the eval set.

**Race with the tool call (transcript arrives after `hisaab_confirm`).** If `hisaab_confirm` arrives while the current farmer turn hasn't been classified yet, the gate **waits up to 1.5 s** for input transcription to settle, then classifies whatever text it has. Partial chunks are enough to find a `हाँ`. If there is still no text, it fails *soft*. The tool returns `needs_farmer_yes` with `speak: "हाँ बोलिए या बटन दबाइए"`, and the farmer can tap without repeating anything. A real "haan" is never silently lost: either it is classified, or the farmer is asked once more with the tap option on screen. **⚠ verify** on the chosen model how far input transcription lags function calls (HLD §21).

**Dropped connection mid-confirm.** Drafts, `presented_at`, `spoken_ok_at` and `card_version` are all in Firestore. A new Session re-sends the Card (§7.2) and evaluates the same rules. A tap through REST works with no Session at all.

**Amend resets consent.** `hisaab_amend` increments `card_version` and clears `spoken_ok_at`, so a "haan" said to ₹500 can never confirm ₹400.

**Commit is one Firestore transaction:**

1. Mark the draft confirmed.
2. Create the entry with `entry_id = hash(draft_id)` for idempotency (NF-6).
3. Recompute the affected `parties/{p}` and `summaries/{season}` with `domain.ledger.project(entries)`.
4. Write a feed item.

### 9.3 Balance semantics (pure functions in `domain/`)

| Party / terms          | Earned                                                      | Paid                                    | Balance (+ = farmer owes)                          |
| ---------------------- | ----------------------------------------------------------- | --------------------------------------- | -------------------------------------------------- |
| Worker, **daily**      | Σ work_day × rate (half = 0.5, leave = 0)                   | Σ payments + advances                   | earned − paid (negative = advance outstanding)     |
| Worker, **per-unit**   | Σ piece_work.qty × rate                                     | same                                    | earned − paid                                      |
| Worker, **yearly** (🟡 D-6) | agreed amount for the term (leave recorded, not deducted in P0) | same                                    | agreed − paid; also show "₹X of ₹Y paid"           |
| Dealer (udhaar)        | Σ credit input_purchase                                     | Σ udhaar_repayment                      | purchases on credit − repayments                   |
| Season P&L             | sales = Σ sale.amount                                       | costs = Σ labour earned (accrual) + inputs + other | profit = sales − costs                             |

Labour cost counts as **earned (accrual)**, not cash paid, so advances don't distort profit. A per-category breakdown feeds "where money went" (R-2).

- Season dues (`dues_to_pay_paise`, `dues_to_receive_paise`) count only that Season's Entries, while Party balances span all Seasons. A Season's dues can therefore differ from the sum of current Party balances.
- A labourer with no Terms earns 0, so payments to them show as a negative balance (an advance).

### 9.4 Spoken-number check

With a native-audio model, the voice comes from the model, so code can't *force* it to say ₹400. Code can **check** what was said and **stop money moving** when it's wrong.

1. Every `for_model` carries `numbers[]`: the canonical values in the result (amounts in paise, quantities, %, dates).
2. After each model turn that followed a Tool result, the coordinator parses the **output transcription** with `domain/money.py` (digits and number words, per locale) and compares it with `numbers[]` from the Tool results in that turn.
3. On a mismatch:
   - log a `spoken_number_mismatch` metric;
   - send the model a short correction turn ("[correction] you said ₹500; the value is ₹400 — say the correct value");
   - mark the read-back of that Draft version as **failed**, so the confirm gate refuses a voice "haan" until a correct read-back or a tap.
4. The Card is always the reference of record. The farmer confirms what is **on screen**, and the spoken read-back is checked against it.

Limits: the check runs after the audio has played, so a wrong number can be heard briefly before it is corrected. For money it can never be *saved* wrong. Removing the gap entirely needs our own TTS for numbers, i.e. a cascaded pipeline (NF-15), which is a P1+ option.

---

## 10. Agents in detail

### 10.1 Hisaab

- **Party resolution (H-5):**
  - Normalise names: Devanagari ↔ Latin transliteration, strip honorifics ("जी", "भैया").
  - Fuzzy match against names and aliases.
  - One strong match: use it. Several: return a `clarify` card ("रामू पटेल या रामू यादव?"). None: the model offers to create the person, which is a `hisaab_draft_worker` or a party create inside the draft.
- **Clarify loop (V-5):** if required fields are missing, `hisaab_draft` returns `missing: ["kind"]` with a suggested question ("पेशगी या मजदूरी?"). The model asks it; the next call amends the draft.
- **Correction (H-4 P0):** `hisaab_amend` with `card.replaces` makes the card update in place, and only one entry is ever committed.
- **Undo:** the `entry_saved` card shows a 10 s undo bar. Voice "गलत है, हटाओ" calls `hisaab_undo("last")`. A soft void keeps history (NF-7).

### 10.2 Mandi

Tools are read-only over `prices_today` and `price_series`. All analytics live in `domain/prices.py`:

- change vs the previous *reported* date;
- 7/30/90-day % change and direction;
- high and low with dates;
- ranking and gap;
- an insight template, e.g. "सोयाबीन 2 हफ़्ते में 6% ऊपर, आज इंदौर देवास से ₹120 ज़्यादा".

**Missing today (M-6):** return the last known price with its date and `stale: true`. The prompt rule says to state the date.

### 10.3 Crop doctor

Covered in §12.

### 10.4 Profile and onboarding

- Onboarding is a session in `mode: onboarding` with a dedicated prompt section. It collects: name → village/district → crops and area (bigha or acre) → plots → mandis (suggested from the district list) → regular workers → main dealer.
- Each answer is saved through `update_profile`, so a dropped call loses nothing.
- Bigha conversion uses a per-district factor in `units.py`; if the district is unknown, ask the farmer (O-8).
- Permissions are requested in context by the app when `request_permission` sends `card: notice{notice_kind: info, params.permission: mic|camera|notifications}` (O-3).
- Consent comes first: `update_profile` saves nothing until `record_consent` has run. Resume after a dropped Session follows `farmers/{f}.onboarding_done`.

---

## 11. Mandi data pipeline

```mermaid
sequenceDiagram
  autonumber
  participant SCH as Cloud Scheduler
  participant API as sarathi-api /internal/jobs
  participant AG as data.gov.in (Agmarknet)
  participant FS as Firestore
  participant FCM as FCM
  SCH->>API: POST mandi-ingest (05:15 & 20:30 IST, OIDC)
  API->>AG: GET daily prices (state=Madhya Pradesh, commodity ∈ {soybean, wheat, chana})
  AG-->>API: rows (market, variety, min, max, modal, arrival_date)
  API->>API: map market→mandiId, commodity→cropId; pick variety (configured per crop) or aggregate; validate (min ≤ modal ≤ max, >0)
  API->>FS: upsert price_series/{crop}_{mandi}.points (dedupe by date); rebuild prices_today/{crop}
  API->>FS: ingest_runs/{id}
  API->>FCM: data message "prices_updated" to subscribed farmers (widget refresh)
```

- **Which variety (one per series).** Agmarknet reports several varieties per crop per Mandi, e.g. wheat "Lokwan", "Sharbati", "Mill Quality", "Other". Mixing them makes a fake trend. The rule:
  - `content/mandis_mp.yaml` lists a **preferred variety order per crop** (soybean: `Yellow` → `Soyabean` → `Other`; wheat: `Lokwan` → `Mill Quality` → `Other`; chana: `Desi` → `Other`; ⚠ verify the exact names against real data.gov.in rows).
  - Each `price_series/{crop}_{mandi}` is pinned to the first variety in that order with ≥ 60% of the last 90 days reported.
  - Daily points from other varieties are stored but not used for trend, change or ranking. Consumers read a series through `domain.prices.pinned_points()`, never `points` directly.
  - If the pinned variety didn't report today, the price is a **Stale price** with its date. We never substitute another variety silently.
  - Cards and `speak` name the variety when it isn't the crop's default ("गेहूँ (शरबती)").
- **Shared and once a day (M-7).** Ingestion is per mandi and crop, never per farmer. We only ingest mandis listed in `content/mandis_mp.yaml`, starting with Indore, Dewas, Ujjain, Sanwer and Mhow; expand from the district.
- **Backfill (M-8).** `make mandi-backfill` runs the 90-day backfill from the CLI (`jobs/mandi_cli.py`, needs GCP credentials and `DATAGOV_API_KEY`). Over HTTP, `/internal/jobs/mandi-backfill?days=N` is capped at 30 days. `mandi_cli backfill --csv export.csv` imports an Agmarknet CSV export instead.
  - ⚠ The data.gov.in "current daily price" resource only holds the *current* day. History needs a different resource (e.g. "variety-wise daily market prices", which may need an API request), the Agmarknet CSV export, or a public mirror (e.g. the Ashoka CEDA Agmarknet dataset).
  - ⚠ Not yet run against the real API: the resource id, market, commodity and variety names, and whether history is served are unconfirmed. After a real backfill, `make mandi-snapshot-refresh` freezes it into `seed/mandi_snapshot/`.
- **Freshness (M-6).** Agmarknet often posts the same day's prices late in the evening, so the 05:15 run mostly returns yesterday's prices. The briefing says "कल का भाव" when `date < today`.
- **Demo mode.** With `MANDI_SOURCE=snapshot` (the default), ingest reads `seed/mandi_snapshot/rows.json` instead of data.gov.in, so an upstream outage can't break the demo (§19). `make mandi-snapshot-load` loads it into Firestore. The snapshot in the repo is **synthetic** (77 days per series, ending 3 Dec 2026) until a real backfill replaces it.
- **Widget push.** After an ingest that stored rows, the job sends the `prices_updated` data message to every farmer.

---

## 12. Crop doctor pipeline

```mermaid
sequenceDiagram
  autonumber
  participant F as Farmer
  participant APP as App
  participant ST as Storage
  participant API as sarathi-api
  participant LIVE as Gemini Live
  participant MM as Gemini multimodal
  F->>APP: taps 📷 in orb, takes photo, "पत्ते पीले क्यों हो रहे हैं?"
  APP->>APP: compress ≤300 KB, strip EXIF location
  APP->>ST: upload uploads/{farmer}/{photoId}.jpg
  APP->>API: image.attached {photo_id}
  API->>LIVE: inject text "[farmer attached a crop photo id=…; ask stage/spray/spread if unknown, then call diagnose_crop]"
  LIVE-->>F: (voice) "यह कौन सी फ़सल है?" (only if the crop wasn't named)
  F->>LIVE: "सोयाबीन"
  LIVE-->>F: (voice) "कितने दिन की फसल है? पिछली दवाई कब डाली?"
  F->>LIVE: "40 दिन, 10 दिन पहले"
  LIVE->>API: diagnose_crop(photo_id, crop=soybean, stage_days=40, days_since_spray=10, farmer_words, …)
  API->>APP: agent.status crop: working  (UI shows "जाँच रहे हैं…")
  API->>API: crop = crop named in farmer_words, else the model's crop
  API->>MM: image + farmer words + answers + curated KB (crop) → JSON schema (top-3, matched symptoms)
  MM-->>API: candidates [{problem_id, confidence, matched_symptoms}]
  opt no KB problem fits
    API->>MM: the other crops' KBs, once each, in parallel
  end
  API->>API: map problem_id → curated remedy (KB); drop anything not in KB; low confidence ⇒ escalate=true
  API->>APP: card diagnosis + remedy (+ escalate); write diagnoses/{id}, feed
  API-->>LIVE: for_model {top causes, remedy summary, speak, disclaimer}
  LIVE-->>F: (voice) likely cause, what to do, when to call KCC
```

- **The knowledge base is curated, versioned YAML in git** (`server/sarathi/content/crop_kb/`, rules in its `SCHEMA.md`). Each problem has:
  - `id`, Hindi and common names, crop, stages, key symptoms (text);
  - optionally reference image notes;
  - remedies: chemical options (generic name, registered for this crop and pest, dose per acre and per litre, timing, PHI, PPE), an organic/IPM option, and sources (ICAR/KVK URLs).
- Scope: 15 problems (8 soybean, 7 wheat). For P0 the whole KB for one crop goes into the diagnosis prompt (a few thousand tokens), so no RAG or vector DB is needed. Every entry is still `review.status: draft`; the review flags are listed in `crop_kb/README.md`.
- **Which crop.** If the farmer hasn't named the crop, the first question is "Which crop is this?". The crop is never defaulted to the farm's main crop (`agents/crop_doctor/prompt.<locale>.md`). A crop named in the farmer's words (`crop_from_text(farmer_words)`) wins over the model's `crop` argument.
- **Cross-crop fallback.** If no candidate fits the first crop's KB, the other crops are tried once each, in parallel. A crop the farmer named is overruled only by a high-confidence match; otherwise a medium-confidence match is enough. The saved Diagnosis and the cards use the crop that matched.
- **One diagnosis per photo.** A second `diagnose_crop` for a photo whose diagnosis is still running waits for the first and adds no cards (`ctx.inflight`).
- **Safety in code (C-4).** The model only picks `problem_id`s. Remedies always come from the KB, so the model cannot invent a product or a dose. An agronomist review of the KB is NF-14 (P1 gate), but the demo KB should still be sourced and cited.
- **The diagnosis call** (`integrations/diag_model.py`) uses `DIAG_MODEL` on the Vertex `global` location (`DIAG_LOCATION`, ADR-0006) with structured JSON output.
- **Grounding (C-8 basic).** KB sources are returned with each diagnosis. Google Search grounding is **not enabled** on the diagnosis call. If added, it is only for the explanation text, never for remedies. **⚠ verify** whether `DIAG_MODEL` allows structured output and Search grounding together.
- **Confidence → behaviour (C-3, C-5):**
  - high: one cause plus remedy;
  - medium: top 2–3 with "शायद";
  - low: ask for another photo (underside or whole plant) and show the KCC card.
- **Latency.** All model calls of one diagnosis, the fallback included, share a 12 s budget (`DIAG_BUDGET_S`), inside the 15 s Tool deadline. On a sync-tool Live model the voice goes quiet, so the app shows the crop agent "working" animation. If the Live model supports non-blocking tools (3.8 Live), the model can say "देख रहा हूँ…" while waiting.
- **Disclaimer (C-9).** The first diagnosis per farmer, and any chemical remedy, include a `notice` card and a `disclaimer` speak line.
- **Live video (C-2, stretch).** It slots in as `video.frame` client messages (JPEG at 1 fps) forwarded to the same Live session. Budget for the 2-minute audio+video limit unless compression is on. Nothing else in the design changes.

---

## 13. Morning briefing and notifications

```mermaid
sequenceDiagram
  autonumber
  participant SCH as Cloud Scheduler
  participant API as sarathi-api
  participant FS as Firestore
  participant TTS as Cloud TTS
  participant FCM as FCM
  participant APP as App
  SCH->>API: POST /internal/jobs/briefing (05:55 IST)
  loop each farmer with briefing_time ≈ now
    API->>API: facts = roundup(): price+change (Mandi), top dues (Hisaab), follow-ups (Crop), weather? (stretch)
    API->>API: text = domain.briefing.render(facts, locale)   (template, no LLM)
    API->>TTS: synthesize(text, voice=VOICES[locale])
    TTS-->>API: mp3
    API->>FS: briefings/{date} {facts, text, audio_path}; feed item
    API->>FCM: notification "सुप्रभात रमेश जी — आज का हाल" + data {briefing_date}
  end
  APP->>APP: tap → open briefing player → stream mp3 from Storage (cached)
  APP->>APP: orb available: "और बताओ" continues in a live session
```

- **On stage nobody waits for 6 AM.** `POST /admin/briefing/run?push=true` runs the same path instantly for `DEMO_FARMER_ID`; `?farmer=<id>` picks another farmer (§19).
- The `briefing` scheduler job exists but is paused while `jobs_paused = true` (§17).
- The same `roundup()` powers the voice roll-up "आज का हाल बताओ" (V-6). Voice uses live speech; the briefing uses pre-generated audio.
- FCM topics: `farmer_{id}` for the notification; data-only `prices_updated` for widgets.

---

## 14. Home-screen widgets (W-1, W-2)

| Widget           | Implementation                                                                                                                                                                                                                        |
| ---------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Bolo mic**     | Kotlin `AppWidgetProvider` with one large button whose `PendingIntent` opens `sarathi://talk`. The app's cold-start route opens the orb, immediately sends `session.start`, and starts capture. Mic permission is already granted during onboarding. A widget cannot record by itself. |
| **Mandi price**  | Shows the main crop, best mandi modal price, ▲/▼ vs the previous day, and the "as of" date. Data is written by the app through `HomeWidget.saveWidgetData` whenever the `prices_today` listener fires. The FCM background handler for `prices_updated` is registered, but its `onPricesUpdated` hook is not wired yet, so a push alone does not refresh the widget (§22). |

Both are dark and light aware, sized for Hindi text, and tested on the demo launcher. W-3/W-4 (Hisaab, Briefing) reuse the same bridge in P1.

---

## 15. Key flows

### 15.1 Payment by voice with clarification and correction (demo journeys 3 and 4)

```mermaid
sequenceDiagram
  autonumber
  participant F as Farmer
  participant APP as App
  participant API as sarathi-api (gateway+coordinator)
  participant LIVE as Gemini Live
  participant H as hisaab agent + domain
  participant FS as Firestore
  F->>APP: "रामू को आज 500 दिए" (audio frames)
  APP->>API: PCM 16k
  API->>LIVE: realtime audio
  LIVE->>API: tool hisaab_draft(kind=?, party="रामू", amount=500, date=today)
  API->>H: find_party + create draft
  H->>FS: drafts/{d} {missing:[kind]}
  H-->>API: for_model{missing:kind, ask:"पेशगी या मजदूरी?"}, card entry_confirm(partial)
  API->>APP: card entry_confirm (partial)
  LIVE-->>F: "पेशगी या मजदूरी?"
  F->>LIVE: "पेशगी"
  LIVE->>API: hisaab_amend(d, kind=labour_advance)
  API->>APP: card entry_confirm (replaces) "रामू · पेशगी · ₹500 · आज"
  LIVE-->>F: "रामू को ₹500 पेशगी, आज — सही है?"
  F->>LIVE: "नहीं, 400 था"
  LIVE->>API: hisaab_amend(d, amount=400)
  API->>APP: card entry_confirm (replaces) ₹400
  LIVE-->>F: "₹400 पेशगी — सही?"
  F->>LIVE: "हाँ"
  LIVE->>API: hisaab_confirm(d)
  API->>API: gate: "हाँ" classified affirm after card v3 shown ✔, read-back ₹400 matched ✔
  API->>FS: txn: entry + parties/ramu + summaries/season + feed
  API->>APP: card entry_saved (undo 10 s)
  FS-->>APP: listeners → farm books + Ramu balance update live
  LIVE-->>F: "लिख दिया। रामू का अब ₹2,000 बाकी है।" (from for_model.speak)
```

### 15.2 Price question (journey 2)

1. Farmer: "आज सोयाबीन का भाव क्या है?" The model calls `get_prices_today(crop=soybean)`. It may also call `compare_mandis`, or the price tool returns the ranking too.
2. The server reads `prices_today/soybean`, one document already in cache, and computes the change and ranking.
3. The app gets the `price_today` and `mandi_compare` cards. The model speaks `speak`.
4. If the farmer says "दिखाओ", the model calls `open_screen("price_analysis", {crop})`.

**Latency budget (NF-3, ≤ 1.5 s median):**

| Step                                  | Time        |
| ------------------------------------- | ----------- |
| Uplink and VAD end-of-speech          | ~300–500 ms |
| Model decision + tool call            | ~300–600 ms |
| Tool (Firestore same region)          | ≤ 50 ms     |
| Model audio first byte                | ~300–500 ms |
| Downlink                              | ~150 ms     |

Measure on the demo phones; the India ↔ us-central1 round trip is the fixed cost.

### 15.3 Mic widget → instant talk

1. Widget tap opens `sarathi://talk`.
2. The app cold or warm starts, and the router goes to the orb.
3. The WS connects (pre-auth cached) and sends `session.start`.
4. Capture starts and the orb pulses "बोलिए…". Target: talking within about 2 s of the tap on the demo phone.

### 15.4 Offline read (journey 7)

1. With no network, opening Farm books renders from the Firestore cache, with the offline banner and its "as of" time.
2. Opening Talk shows "No network". There is no spoken message and no tap-entry fallback (§6.4).

---

## 16. Security and privacy (P0 level)

- **Auth (O-1, P0).** On first launch the app signs in **anonymously**, then the login screen links a **phone OTP** credential to that same uid. `POST /v1/me/bootstrap` creates `farmers/{uid}` and sets the claim `farmer_id = uid`. New accounts choose a **sample farm** (the server copies the demo seed into their own tree, isolated per account) or voice onboarding. Guards: SMS region policy India only, rate limits per uid on `/v1/me/*` (§7.5), Firebase test numbers. For our two stage phones, `POST /admin/demo/bind` (admin token) can still point a uid at the shared `demo_ramesh` farmer, which `POST /admin/demo/reset` reloads.
- **Claim refresh.** Custom claims only reach the client when its ID token refreshes, normally hourly. After `bind`, the app calls `getIdToken(forceRefresh: true)` and then (re)starts its Firestore listeners, so a newly bound demo phone sees the farmer's data at once. The bind flow's test checks this.
- **WS and REST.** The Firebase ID token is verified on connect and per request. `farmer_id` comes from the claim, never from client payloads.
- **Internal and admin endpoints.** Cloud Run must allow unauthenticated invocation (the app authenticates with Firebase tokens), so IAM does **not** protect `/internal/*`. The app verifies it:
  - `/internal/*` requires a Google-signed OIDC ID token whose `aud` is the service URL and whose `email` is the `scheduler-invoker` service account. It is verified with `google.oauth2.id_token`; anything else gets 401.
  - `/admin/*` requires the `admin-token` secret in a header, compared in constant time.
  - Both route groups are covered by negative tests.
  - In P1, jobs move to a separate private Cloud Run service or Cloud Run Jobs, where IAM alone protects them.
- **Firestore rules:**
  - `farmers/{f}/**` is readable iff `request.auth.token.farmer_id == f`. **No client writes.**
  - `mandis`, `crops`, `price_series` and `prices_today` are readable by any signed-in user.
- **Storage rules.** Write `uploads/{f}/*` only as farmer `f`, image types only, ≤ 1 MB. Read own files only.
- **Server credentials.** Cloud Run runs as the `sarathi-api` service account with Vertex AI User, Datastore User, Firebase Authentication Admin (sets the `farmer_id` claim), Firebase Cloud Messaging Admin, Logs Writer, Monitoring Metric Writer and Cloud Trace Agent on the project, plus Storage Object Admin on the media bucket and Secret Accessor on each secret (`infra/terraform/iam.tf`, `storage.tf`, `secrets.tf`). No keys in the app (NF-13).
- **Privacy.**
  - Raw audio is never stored (NF-9): we don't log audio frames, and Vertex request logging stays off.
  - Utterance transcripts are stored only on money entries (NF-7).
  - EXIF location is stripped from photos.
  - Consent: a basic spoken-plus-shown notice at onboarding (O-4 basic), recorded on `farmers/{f}.consent`, which discloses US processing (Q-RESIDENCY).
- **Tool validation (X-2).** Amounts must be > 0 and below a sanity cap (e.g. ₹10 lakh, which triggers an extra confirm). Dates must fall within ±1 year. Party, crop and mandi ids must exist for that farmer. Each farmer may have at most N open drafts.

---

## 17. Infrastructure, deployment and operations

| Item                    | Demo Day setting                                                                                                                                                         |
| ----------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| GCP project             | One project (`sarathi-516213`), Firebase enabled on it; managed by Terraform in `infra/terraform/` (state in `gs://sarathi-516213-tfstate`). Resources and runbook: [`infra/README.md`](../infra/README.md) |
| Cloud Run `sarathi-api` | us-central1. `min_instances` in `terraform.tfvars`: **1 during the demo** (no cold start on stage), 0 otherwise. Max 3. Request timeout **3600 s** (WS lifetime), session affinity on, concurrency 20, 1 vCPU / 1 GiB, CPU always allocated, startup CPU boost |
| Build and deploy        | `make deploy` → `infra/deploy.sh`: copies `seed/` into the build context, `gcloud builds submit server/` as the `cloud-build` SA, image tagged with the git short SHA (plus `-dirty-<time>` if `server/` or `seed/` has local changes), `gcloud run deploy sarathi-api --image`, then a `/health` check. Roll back with `gcloud run services update-traffic --to-revisions` |
| Config                  | Env vars are the upper-cased fields of `server/sarathi/settings.py`: `ENV`, `GCP_PROJECT`, `GCP_LOCATION` (us-central1, Live), `LIVE_MODEL`, `LIVE_VOICE`, `LIVE_HOLD_TO_TALK`, `VOICE_PROVIDER` (`gemini`\|`none`), `STORE_BACKEND` (`firestore`\|`memory`), `GOOGLE_GENAI_USE_VERTEXAI`, `GOOGLE_API_KEY` (AI Studio, local only), `DIAG_MODEL`, `DIAG_LOCATION` (`global`), `TTS_VOICE` (read but unused: voices come from `integrations/tts.py`), `MANDI_SOURCE` (`live`\|`snapshot`, default snapshot), `DEMO_FARMER_ID`, `SERVICE_URL` (OIDC audience), and the secrets `ADMIN_TOKEN`, `DATAGOV_API_KEY`. Cloud Run also gets `TZ=Asia/Kolkata`. Plain values come from `app_env` in `terraform.tfvars`, secrets from `secret_env`; `run.tf` adds `GCP_PROJECT`, `GCP_LOCATION`, `GOOGLE_GENAI_USE_VERTEXAI=TRUE` and `SERVICE_URL`. Locally, `server/.env.local` (template: `.env.example`) |
| Scheduler               | `mandi-ingest-morning` (15 5 \* \* \*), `mandi-ingest-evening` (30 20 \* \* \*), `briefing` (55 5 \* \* \*), time zone Asia/Kolkata, OIDC as `scheduler-invoker`. The endpoints exist; the jobs stay paused while `jobs_paused = true`, which is a choice in `terraform.tfvars` |
| App build               | `flutter build apk --debug --flavor demo` (points at Cloud Run) or `--flavor dev` (points at `localhost:8080` through `adb reverse`). Output: `apps/mobile/build/app/outputs/flutter-apk/app-<flavor>-debug.apk`. Both flavours share the application id `in.sarathi.app`. Releases come from a `v*` tag (CI row) |
| CI (GitHub Actions)     | `.github/workflows/server.yml` on `server/**` changes: `ruff check`, `ruff format --check`, `lint-imports`, unit tests with coverage. `.github/workflows/mobile.yml` on `apps/mobile/**` changes: `flutter analyze` and `flutter test`; on `main` only, it also builds the dev debug APK as an artefact. Pushing a `v*` tag runs `.github/workflows/release.yml`: it builds the release-signed `demo` APK on Java 21, checks the signer's SHA-256 against the release key, and publishes `sarathi-<tag>.apk` plus the same file as `sarathi.apk` on the GitHub Release, so `/releases/latest/download/sarathi.apk` is a stable link ([`apps/mobile/README.md`](../apps/mobile/README.md#release), "Release"). Integration tests, `make test-rules`, app `integration_test` and `make evals` do **not** run in CI. Deploy is manual |
| Local dev               | `make dev`: uvicorn on :8080 against the Auth, Firestore and Storage emulators (`make emulators`; ports 9099, 8081, 9199) and real Vertex (impersonating `sarathi-api`). The app's dev flavour points at the laptop. `server/tools/live_cli.py` talks to the Live provider directly, or to `/v1/live` with `--ws URL --token ID_TOKEN`, to test the server without the app |

### 17.1 Observability and cost (NF-21, at demo level)

- Structured JSON logs to Cloud Logging, keyed by `session_id`, `farmer_id` (hashed), `turn` and `tool`.
- Per tool call: name, latency, ok or error.
- Per session: duration, audio-in seconds, audio-out seconds and token usage (from Live `usage_metadata`). These give the estimated cost per session, so the cost of a 10-minute session comes from real numbers.
- One log-based dashboard: sessions per day, p50/p90 time to first audio, tool error rate, cost per session.
- OpenTelemetry traces to Cloud Trace are optional; the service account already has Cloud Trace Agent.

---

## 18. Evaluation and testing

| Layer                  | What                                                                                                                                                                                                                         | When                                         |
| ---------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------- |
| Domain golden tests    | Balances for daily, yearly and per-unit workers, udhaar, season P&L, price trend, % change, ranking, bigha conversion, Hindi number words                                                                                    | Every commit (CI, `make test`)               |
| Tool contract tests    | Each tool's validation and card payload against `protocol/cards.schema.json`                                                                                                                                                 | CI                                           |
| Confirm-gate tests     | Model calls confirm without a farmer turn → rejected; tap path → accepted; double confirm → one entry                                                                                                                       | CI                                           |
| Store and rules tests  | Store contract suite against the Firestore emulator (`make test-int`); Firestore and Storage rules in the emulator (`make test-rules`, needs Java 21)                                                                         | By hand; not in CI                           |
| **Intent evals on the live model, text input** | `evals/*_utterances.yaml`: Hindi and Hinglish utterances → expected tool and key args (party, amount, kind, crop). Run through the **same `LIVE_MODEL`, prompt and tools** via `VoiceProvider`, sending each utterance as a text turn and recording the Tool calls (audio output discarded). This tests the real model's tool choice without speech recognition noise. Report intent and slot accuracy (NF-16/19). Pass: intent ≥ 85%, amounts ≥ 90% | `make evals-live`, on every prompt or tool change |
| Live audio evals       | Recorded clips (`evals/audio/SCRIPTS.md`) streamed through the deployed WebSocket; checks Tool calls, the confirm-gate decisions and the spoken-number check from logs. This is the **release gate**: pass ≥ 80% of clips.      | `make evals-live` with `SERVICE_URL`, `FIREBASE_ID_TOKEN`, `EVALS_AUDIO_DIR` |
| Crop photo eval        | Labelled photos (`evals/crop_photos/labels.yaml`) → top-1 and top-3 vs label; check that remedies always come from the KB                                                                                                   | `evals/run_crop_evals.py`, after KB changes   |
| Demo script run        | Full PRD §8 script on both demo phones, on the demo network                                                                                                                                                                | Before each demo build                       |

How to run each runner, the latest numbers and the skipped cases are in [`evals/README.md`](../evals/README.md).

---

## 19. Demo Day hardening

- **Deterministic demo state.** `POST /admin/demo/reset` (with the `X-Admin-Token` header) wipes `farmers/demo_ramesh` and reloads `seed/demo_farmer.yaml`. `make reset-demo` calls it, given `SERVICE_URL` and `ADMIN_TOKEN` in the environment. The seed has:
  - plots (owned plus leased);
  - workers: Ramu (daily), Shyam (yearly ₹60,000) and Geeta (per-kg);
  - a dealer with udhaar;
  - about 4 weeks of entries;
  - a completed Kharif 2026 soybean sale (D-5);
  - one open crop follow-up.
  Run it before each rehearsal and right before going on stage. The image carries `seed/` at `/app/seed` (`infra/deploy.sh`), so the reset works on Cloud Run.
- **Briefing on cue.** Use `/admin/briefing/run?push=true` a minute before the briefing segment, so the notification arrives live.
- **Data independence.** `MANDI_SOURCE=snapshot` is the default and is set on Cloud Run, so the tools use the frozen prices in `seed/mandi_snapshot/`. Today that snapshot is synthetic (§11). Switch to `live` only if the upstream feed has been stable for days.
- **Judges' phones.** A QR code on the table and the slides opens an APK download page (a public object on the media bucket or Firebase Hosting, with "install unknown apps" steps in Hindi and English). Judges sign in with their own number and pick **sample farm**. Each judge gets an isolated copy, so nobody's demo breaks anyone else's. Rehearse the full install → OTP → sample farm path on a phone that has never seen the app. Phone OTP needs the app's SHA fingerprints registered in Firebase ([`infra/README.md`](../infra/README.md)); "try sample farm" works without them.
- **Two phones**, both bound to the demo farmer, both pre-warmed (app open, WS connected). Bring a personal hotspot plus the venue Wi-Fi, and a wired or clip mic if the stage allows.
- **Backup video** of the full script, with a named owner who runs it.

**Failure matrix:**

| Failure                     | What the audience sees                                                       | Our move                                                                 |
| --------------------------- | ---------------------------------------------------------------------------- | ------------------------------------------------------------------------ |
| Live model errors or slow   | Spoken or shown error; orb retries once                                      | Switch `LIVE_MODEL` to the fallback model (env var, one revision) or go to the backup video |
| Noisy hall breaks VAD       | Sarathi interrupts itself                                                    | Half-duplex is already on (§6.2). Hold-to-talk needs an app switch that doesn't exist today, plus `LIVE_HOLD_TO_TALK=true` |
| Upstream mandi API down     | Nothing (snapshot)                                                           | —                                                                        |
| Network drop                | Offline banner; books still visible                                          | Turn it into journey 7, then hotspot                                     |
| Wrong entry recorded        | Confirm card catches it                                                      | "नहीं, 400" correction is part of the script                            |
| Diagnosis wrong or low confidence | Top-3 + escalate card                                                  | Use a pre-tested photo from the eval set on stage                        |

**Never cut** the confirm gate, the sample farm, or anything in the PRD §8 script. If time runs short, cut in this order (cheapest first; check PRD §7 before cutting): the price widget (keep the talk widget), the audio smoke (keep text evals), live ingest (stay on the snapshot), voice onboarding (use the sample farm).

---

## 20. Decisions

| ID      | Decision                                                                              | Choice                                                                                                                                                         |
| ------- | ------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **D-1** | Which Live model?                                                                     | `gemini-3.8-live` on Vertex us-central1 (`LIVE_MODEL`). If it fails, switch to the GA native-audio model available on Vertex; it is a config flag.             |
| **D-2** | Firestore location (hard to change later; a move means a new named DB plus migration) | **us-central1**, co-located with the server, for voice latency (ADR-0006). Revisit an India region for P1 together with Q-RESIDENCY.                            |
| **D-5** | Which season does "is season mein kitna fayda" mean in the demo?                      | The demo farmer's **Kharif 2026** (soybean sold in Oct–Nov) is `current_season_id` for P&L, so profit is positive and meaningful. Rabi 2026-27 has only sowing costs. `get_totals` also accepts `season_id` for "पिछला/यह सीज़न". |
| **D-6** | Yearly worker balance                                                                 | **agreed − paid** ("₹60,000 में से ₹22,000 दिए, ₹38,000 बाकी"). Leaves are recorded, not deducted. Pro-rata accrual is P1.                                      |
| **D-7** | Open-mic vs hold-to-talk on stage                                                     | Open-mic with half-duplex. The app has no hold-to-talk switch; the server and protocol keep the support (§6.2).                                               |
| D-3     | Server language                                                                       | Python (AD-9)                                                                                                                                                  |
| D-4     | Repo shape                                                                            | Monorepo (AD-1)                                                                                                                                                |
| D-8     | Weather in the P0 briefing (P-6 stretch)                                              | Not in P0. If added, use Google Maps Platform Weather API with Open-Meteo as the keyless fallback. The `weather-api-key` secret is declared but empty.        |
| D-9     | Widgets for P0 (Q-WIDGET)                                                             | Bolo mic + Mandi price                                                                                                                                         |
| D-10    | Auth for demo                                                                         | **Phone OTP for everyone** (judges use their own phones) + sample farm; admin bind only for our stage phones (§16)                                             |
| D-11    | Offline at P0 (Q-OFFLINE)                                                             | Reads only. The tap-entry fallback was not built (§6.4)                                                                                                        |
| D-12    | App state management                                                                  | Riverpod                                                                                                                                                       |
| D-13    | Screen ids for `open_screen`, `navigate` and deep links                               | `home`, `farm_books`, `worker_ledger`, `price_analysis`, `diagnosis`, `briefing_player`. Params are `party_id`, `party` (a name) or `crop`. Older ids still route (§6.3). |
| D-14    | Content missing in the farmer's locale                                                | A remedy field missing in that locale is left off the card. It is never translated at runtime (NF-24).                                                         |
| D-15    | Vertex locations                                                                      | `gemini-3.8-live` is served only on `us-central1` (`GCP_LOCATION`); `gemini-3.8-flash` only on `global` (`DIAG_LOCATION`). ADR-0006.                          |
| D-16    | Demo mandi data                                                                       | `MANDI_SOURCE=snapshot`. The snapshot is synthetic until a real backfill replaces it (§11).                                                                    |

## 21. Still to verify

These need a real phone, real credentials or a human, and are not yet confirmed.

1. The voice round trip on the demo phones: echo with AEC, barge-in once half-duplex is off, time to first audio over `/v1/live` (NF-3).
2. Hold-to-talk end to end: `LIVE_HOLD_TO_TALK=true` plus `activity.start` / `activity.end` with automatic VAD off.
3. The Cloud Run WebSocket holds a 15-minute session without drops (timeout 3600 s, affinity on), and resumption across a real GoAway.
4. data.gov.in: MP rows exist for our 5 mandis × 3 crops, the commodity and variety names match `mandis_mp.yaml`, and which source gives 90 days of history (§11).
5. `DIAG_MODEL`: whether structured output and Search grounding work together; image latency with a 300 KB photo.
6. How far input transcription lags a function call; whether the 1.5 s wait in §9.2 is enough.
7. Output transcription quality for Hindi numbers (digits vs words) for the spoken-number check (§9.4).
8. The Vertex Live **concurrent sessions** quota for the project. Judges may use the app at the same time, so request an increase if it is below ~20. The text eval runner keeps concurrency at 2 and retries on "Resource exhausted" for this reason.
9. Firebase Phone Auth SMS delivery to Indian numbers from this project, and the SMS cost per verification on Blaze. Sample-farm isolation between accounts is tested on the in-memory backend only, not against the emulator with rules.
10. The briefing on a phone: push → tap → MP3 plays.

## 22. Known limitations

Gaps between this design and the code on `main`. None blocks the PRD §8 script.

**Voice and app**

- Hold-to-talk has no switch in the app (§6.2). Half-duplex is on, so the farmer can't interrupt Sarathi by voice.
- Offline voice is shown, not spoken, and there is no tap-entry fallback (§6.4).
- The report screens' charts have no "सुनाओ" button; only cards do (§6.3).
- No screen shows the Feed since Home v2.
- There is no settings screen, so no sign-out and no "reset sample farm" in the UI. `AuthController` already has `signOut()` and `resetSampleFarm()`. The language switch is on the Home header.
- Consent is by voice only; there is no tap-to-accept.
- The login screen does not speak its prompt.
- Tap-to-call (KCC) needs a `tel:` entry under `<queries>` in the Android manifest; only `PROCESS_TEXT` is declared.
- The escalate card's call label has no name when the helpline has no name in the farmer's locale.
- `currentFarmerIdProvider` lives in `features/auth/` but `core/data`, `core/photo` and `platform/notifications` import it. It belongs in `core/`.
- A `prices_updated` push does not refresh the price widget on its own: the background handler's `onPricesUpdated` hook is never set (§14).
- `integration_test/` has `FakeLiveServer` but no flow tests yet.

**Hisaab**

- Worker and attendance Drafts can't be changed with `hisaab_amend`; the model calls their own tool again.
- An unknown worker name in attendance is asked about by voice only.
- Undoing one line of an attendance Entry voids the whole Entry (one Entry per line, voided together).
- A new Party can't be quick-created by voice from `hisaab_draft`; `party_not_found` asks again.
- `numbers[]` for the spoken-number check (§9.4) carries paise amounts only; dates and quantities are not checked.

**Data and content**

- Bigha factors in `domain/units.py` are a 0.25-acre placeholder for all four districts (Indore, Dewas, Ujjain, Shajapur).
- The mandi snapshot is synthetic, and no real backfill has run (§11).
- Every Crop KB entry is `review.status: draft`. Wheat entries have no Hindi remedy text (the `*_hi` fields), so those fields are left off Hindi cards. See `server/sarathi/content/crop_kb/README.md`.
- Search grounding is not enabled on the diagnosis call (§12).
- Live sessions have no per-user or per-session limits yet, so anyone with the APK can run up Live minutes. See `.scratch/public-launch/issues/01-voice-session-limits.md`.
- `server/sarathi/i18n/hi/briefing.yaml` needs a Malwa Hindi read by a native speaker.
- `gateway/strings.py` duplicates part of the `sarathi/i18n` loader and should fold into it.

## 23. After Demo Day: how this design grows

| Need (PRD P1/P2)                                | Where it goes                                                                                                                                                                                      |
| ----------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Admin / ops web app** (X-4)                   | `apps/admin`: Flutter web or Next.js on Firebase Hosting, reading Firestore with admin claims and calling `/admin/*`. Uses: usage, failed intents, cost per farmer, KB editor, mandi list.          |
| Farmer web or statement links (H-13)            | A server-rendered PDF/image endpoint plus a WhatsApp share intent from the app                                                                                                                     |
| WhatsApp / IVR "Call Sarathi" (X-3)             | New `gateway/` adapters (e.g. telephony media streams → same coordinator and tools). The voice adapter is reused; agents don't change.                                                              |
| Cascaded Indic stack (cost or residency, NF-15) | New `voice/cascaded.py` (Sarvam/Bhashini STT → Gemini or other LLM with the same tools → TTS) behind `VoiceProvider`                                                                               |
| iOS                                             | Same Flutter app; `platform/` gets WidgetKit and iOS audio-session implementations                                                                                                                 |
| Offline writes (H-16)                           | Local outbox in the app (drift/sqlite) → idempotent `/v1/entries:tap` and queued voice notes → server drafts → confirm on reconnect                                                                 |
| Scale                                           | Split `jobs/` into Cloud Run Jobs; move projections to async if entry volume grows; Firestore stays the store of record. Add BigQuery export for analytics (WAWF, retention).                       |
| More agents (X-1)                               | New `agents/<name>/` package: tools + prompt section + cards + jobs, registered in the coordinator. The app gets new card renderers only.                                                          |
