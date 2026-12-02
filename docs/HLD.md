# Sarathi — High-Level Design (Demo Day)

|             |                                                                                                         |
| ----------- | ------------------------------------------------------------------------------------------------------- |
| **Status**  | Draft v0.1 — for build planning                                                                         |
| **Date**    | 28 Nov 2026                                                                                             |
| **Target**  | Demo Day, **6 Dec 2026** (PRD phase P0)                                                                 |
| **Inputs**  | [`PRD.md`](./PRD.md) (approved), Rishi's [`feature_list.html`](./feature_list.html) (team stack). Build plan: [`IMPLEMENTATION_PLAN.md`](./IMPLEMENTATION_PLAN.md) |
| **Owners**  | Rishi Patidar, Yashu Garg                                                                               |

> This document describes **how** we build the P0 scope in the PRD: what runs where, which repos and services exist, and how the pieces talk to each other. Requirement IDs (V-, H-, M-, C-, P-, R-, W-, O-, X-, NF-) refer to the PRD. Items marked **⚠ verify** are facts to confirm on day 1. Items marked **🟡 decision** are listed in §20 with a recommended default; the doc assumes the default until someone says otherwise.

---

## 1. TL;DR

For Demo Day we ship **three things we write** and **one cloud project** that holds everything else:

1. **`apps/mobile`**: Flutter Android app. It handles the orb, the agent feed, cards, reports and two home-screen widgets. It **never talks to Gemini directly**.
2. **`server`**: one Python service (`sarathi-api`) on **Cloud Run, us-central1**. It runs:
   - **FastAPI**: a WebSocket for live voice, a small REST API, and internal job endpoints.
   - **Google ADK**: one live coordinator agent.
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
    APP["Flutter app<br/>orb · feed · cards · reports"]
    WID["Home-screen widgets<br/>Bolo mic · Mandi price"]
    WID -- deep link --> APP
  end

  subgraph GCP["Google Cloud — us-central1"]
    API["sarathi-api (Cloud Run)<br/>FastAPI + ADK<br/>WS /v1/live · REST · /internal/jobs"]
    LIVE["Vertex AI<br/>Gemini Live (voice)"]
    MM["Vertex AI<br/>Gemini multimodal<br/>(crop diagnosis)"]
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
  APP -- "REST (tap actions)" --> API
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
| **AD-3**  | **Server-proxied voice**: the app streams audio to *our* WebSocket; the server holds the Gemini Live session via ADK.                                                                                                             | Tools run next to the data with server-side validation (X-2). No model credentials on the phone (NF-13). The app's protocol is ours, so swapping the model or moving to a cascaded STT→LLM→TTS stack needs no app update (NF-15). Added latency is negligible because Cloud Run and Vertex are both in us-central1; the long leg (India → US) exists either way. | App connects directly to Gemini Live with ephemeral tokens. Tools would run on the phone, the app would be coupled to the vendor SDK, and Firebase AI Logic doesn't reach the newest Live model. |
| **AD-4**  | **One live coordinator, three domain agents as tool modules.** The Gemini Live session has one system prompt and about 20 function tools grouped by domain. Each "agent" is a Python module that owns its tools, prompt section, cards and proactive jobs. Heavy reasoning (crop diagnosis) runs as a separate non-live model call inside a tool. | Agent hand-offs inside a live audio stream are where real-time demos break (dead air, lost context, voice changes). A single voice with routed tools gives the "agents" UX (feed shows which agent acted) with the reliability of one session. It matches Rishi's "three agents as tools" plan and the PRD's X-1 pattern (an agent declares tools, cards and jobs). | ADK sub-agent transfer in live mode for every request.                                                                                                                         |
| **AD-5**  | **Firestore: server-only writes, client read-only listeners.** Security rules deny all client writes to ledger, prices and feed collections.                                                                                       | "Live reports" (§7.6) and offline reads (H-16 P0) come for free from Firestore listeners and the offline cache. The model can never write data except through validated server tools (X-2).                                                                                                                                                                                 | Client writes with rules: ledger validation would be split across rules and code.                                                                                              |
| **AD-6**  | **Money as integer paise. Projections (balances, summaries) are recomputed from entries by pure functions inside the same Firestore transaction that commits an entry.**                                                             | Deterministic numbers (H-18), no drift, and easy golden tests. At demo scale (hundreds of entries) a full recompute is a few milliseconds.                                                                                                                                                                                                                                       | Incremental counters: drift bugs, and undo/edit are hard.                                                                                                                     |
| **AD-7**  | **Draft → confirm gate enforced in code.** Money tools only create *drafts*. A draft becomes an entry only via a tap, or via a `hisaab_confirm` tool call that the server accepts **only if code classified the farmer's reply to the current card version as a "yes", and the spoken read-back matched the card** (§9.2, §9.4). | "No money without haan" (H-2) must not depend on the model obeying a prompt.                                                                                                                                                                                                                                                                                                    | Prompt-only confirmation.                                                                                                                                                      |
| **AD-8**  | **Cards come from tool results, not from model text.** Every tool returns `{for_model, card}`. The server sends `card` to the app and `for_model` (a compact JSON plus a Hindi `speak` hint) to Gemini.                              | Every number on screen comes from code (H-18, M-2). Every voice turn yields a visual (V-3).                                                                                                                                                                                                                                                                                     | Model emits UI JSON.                                                                                                                                                           |
| **AD-9**  | **Python server** (FastAPI + ADK Python).                                                                                                                                                                                         | ADK Python has the most mature live-streaming support and samples. The team can share one language for agents, jobs and the domain core.                                                                                                                                                                                                                                      | Node or Go: thinner ADK live support.                                                                                                                                         |
| **AD-10** | **Briefing = computed facts → Hindi template → pre-generated TTS audio file.** No LLM in the number path.                                                                                                                         | Numbers stay deterministic, playback works on weak networks (P-2), and it costs nothing at play time.                                                                                                                                                                                                                                                                           | Generate the briefing live through Gemini Live on tap.                                                                                                                         |
| **AD-11** | **No web app for Demo Day.** Demo operations (reset, bind phone, trigger briefing, backfill) are admin REST endpoints plus a `make` target.                                                                                         | Nothing on the demo script needs a browser.                                                                                                                                                                                                                                                                                                                                    | A Next.js admin app now.                                                                                                                                                       |
| **AD-12** | **Region us-central1 for all compute and AI.** Firestore location is 🟡 **D-2**; default us-central1.                                                                                                                              | Vertex Live has no India region. Tool calls read Firestore several times per turn, so co-locating it with the server keeps voice latency down (NF-3).                                                                                                                                                                                                                         | Firestore in asia-south1: about 250 ms per server round trip × several reads per tool.                                                                                          |

---

## 4. Components and deployables

| Component                                                                   | Kind                           | Runtime / where                          | Responsibilities                                                                                                                                                                                                                                                                       |
| --------------------------------------------------------------------------- | ------------------------------ | ---------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Sarathi Android app**                                                     | We build                       | Flutter, Android 10+                     | Audio capture and playback, WS client, orb UX, card rendering, reports from Firestore listeners, photo capture and compression, widgets, FCM handling, onboarding UI shell                                                                                                              |
| **sarathi-api**                                                             | We build                       | Cloud Run (us-central1), Python 3.12     | WS gateway, ADK live coordinator, tools, domain core, REST for tap actions, internal jobs (mandi ingest, briefing), admin and demo endpoints                                                                                                                                              |
| **Gemini Live** (`LIVE_MODEL`, 🟡 D-1)                                       | Managed                        | Vertex AI us-central1                    | Speech-to-speech conversation, VAD, barge-in, function calling, input and output transcription                                                                                                                                                                                          |
| **Gemini multimodal** (`DIAG_MODEL`)                                        | Managed                        | Vertex AI us-central1                    | Photo diagnosis with structured output and grounding                                                                                                                                                                                                                                   |
| **Cloud Text-to-Speech** (Chirp 3 HD, voice per locale: `hi-IN`, `en-IN`)                              | Managed                        | Google Cloud                             | Briefing audio (MP3). Use the same voice name as the Live voice (Despina or Sulafat) so the persona stays consistent. **⚠ verify** that `hi-IN-Chirp3-HD-<voice>` exists.                                                                                                            |
| **Firestore**                                                               | Managed                        | Firebase / GCP                           | All business data; real-time listeners and offline cache for the app                                                                                                                                                                                                                   |
| **Firebase Auth**                                                           | Managed                        | Firebase                                 | Phone OTP sign-in (linked to the anonymous account created on first launch), custom claim `farmer_id`; Firebase test numbers for CI and rehearsal                                                                                                                                                                                                         |
| **Cloud Storage for Firebase**                                              | Managed                        | Firebase                                 | Crop photos (`uploads/{farmerId}/…`), briefing audio (`briefings/{farmerId}/{date}.mp3`)                                                                                                                                                                                                |
| **FCM**                                                                     | Managed                        | Firebase                                 | Morning-briefing notification; data messages that refresh widgets                                                                                                                                                                                                                      |
| **Cloud Scheduler**                                                         | Managed                        | GCP                                      | `mandi-ingest` at 05:15 and 20:30 IST; `briefing` at 05:55 IST (OIDC → `/internal/jobs/*`)                                                                                                                                                                                              |
| **Secret Manager**                                                          | Managed                        | GCP                                      | data.gov.in API key, weather key, admin token                                                                                                                                                                                                                                         |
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
│       │   ├── app/                # bootstrap, routing (go_router), theme, l10n (hi)
│       │   ├── core/
│       │   │   ├── protocol/       # WS message + card models (mirror of /protocol)
│       │   │   ├── live/           # LiveSession: WS client, state machine, reconnect
│       │   │   ├── audio/          # AudioCapture (PCM16 16k), AudioPlayer (PCM 24k), AEC
│       │   │   ├── data/           # Firestore repositories (read-only), models
│       │   │   ├── api/            # REST client (tap actions, admin bind)
│       │   │   └── format/         # ₹ Indian grouping, Hindi dates, bigha display
│       │   ├── features/
│       │   │   ├── home/           # greeting, key numbers, agent feed (R-1, P-3)
│       │   │   ├── orb/            # orb overlay, captions, card stack (V-1..3)
│       │   │   ├── cards/          # one widget per card type (§8.3)
│       │   │   ├── hisaab/         # farm books dashboard, workers, worker ledger (R-2)
│       │   │   ├── mandi/          # price analysis screen (R-3)
│       │   │   ├── crop/           # camera/photo flow, diagnosis + remedy view
│       │   │   ├── briefing/       # player, briefing card
│       │   │   └── onboarding/     # voice onboarding shell + permission prompts
│       │   └── platform/           # ⟵ ALL OS-specific code behind interfaces (NF-17)
│       │       ├── widgets/        # HomeWidgetBridge (home_widget)
│       │       ├── notifications/  # FCM + local notifications
│       │       └── audio_session/  # Android audio focus / comms mode
│       ├── android/app/src/main/kotlin/…/widgets/   # AppWidgetProviders (mic, price)
│       └── test/
├── server/
│   ├── pyproject.toml              # uv; ruff; pytest; import-linter
│   ├── sarathi/
│   │   ├── main.py                 # FastAPI app factory
│   │   ├── gateway/                # WS endpoint, auth, client protocol (de)serialisation
│   │   ├── voice/                  # ⟵ the only code that knows Gemini Live / ADK live
│   │   │   ├── provider.py         # VoiceProvider interface (NF-15)
│   │   │   └── adk_gemini_live.py  # ADK run_live + LiveRequestQueue implementation
│   │   ├── coordinator/            # system prompt builder, tool registry, roll-up, confirm gate
│   │   ├── agents/                 # one package per agent: tools + prompt section + cards + jobs
│   │   │   ├── hisaab/
│   │   │   ├── mandi/
│   │   │   ├── crop_doctor/
│   │   │   └── profile/            # onboarding + profile updates
│   │   ├── domain/                 # ⟵ PURE Python: no google.*, no I/O (golden-tested)
│   │   │   ├── money.py            # paise, Indian formatting, Hindi number words
│   │   │   ├── ledger.py           # entry types, validation, balances, summaries
│   │   │   ├── workers.py          # terms: yearly / daily / per-unit accrual
│   │   │   ├── prices.py           # trend, % change, hi/lo, ranking, sale check
│   │   │   ├── units.py            # bigha ↔ acre per district
│   │   │   └── briefing.py         # facts → Hindi template
│   │   ├── store/                  # Firestore repositories + transactions
│   │   ├── integrations/           # agmarknet.py, weather.py, tts.py, diag_model.py, fcm.py
│   │   ├── jobs/                   # mandi_ingest.py, backfill.py, briefing.py (HTTP-triggered)
│   │   ├── admin/                  # demo reset, bind, trigger endpoints
│   │   └── content/
│   │       ├── crop_kb/            # curated soybean + wheat problems & remedies (YAML, reviewed)
│   │       └── mandis_mp.yaml      # mandi master list (names ↔ Agmarknet codes)
│   ├── tests/
│   └── Dockerfile
├── protocol/                       # ⟵ single source of truth for app↔server contract
│   ├── ws_messages.schema.json
│   ├── cards.schema.json
│   └── fixtures/                   # example messages; both sides' tests load these
├── infra/
│   ├── firestore.rules
│   ├── firestore.indexes.json
│   ├── storage.rules
│   ├── terraform/                  # APIs, SAs, IAM, Firestore, buckets, secrets, registry, Cloud Run, scheduler
│   ├── setup.sh                    # one-time: Terraform state bucket
│   ├── deploy.sh                   # Cloud Build (own SA) → gcloud run deploy --image
│   └── smoke.sh                    # as sarathi-api: call Vertex, read a secret
├── seed/
│   ├── demo_farmer.yaml            # Ramesh ji: profile, plots, 3 workers, ~4 weeks of entries
│   ├── mandi_snapshot/             # frozen 90-day prices for demo mode
│   └── load.py                     # used by /admin/demo/reset
├── evals/
│   ├── hisaab_utterances.yaml      # Hindi utterance → expected tool + args (NF-16/19)
│   ├── mandi_utterances.yaml
│   ├── crop_photos/                # 15–20 labelled photos (NF-20)
│   ├── audio/                      # recorded clips for live-path smoke tests
│   └── run_text_evals.py
├── docs/  (PRD.md, HLD.md, feature_list.html, …)
├── Makefile                        # make dev | test | deploy | reset-demo | evals
└── .github/workflows/ci.yml        # server tests + flutter analyze/test + APK build
```

**Import rules, enforced by `import-linter` in CI:**

- `domain/` imports nothing from `google.*`, `firebase_*`, `store/` or `voice/`.
- `agents/` may import `domain/` and `store/`, but **not** `voice/`.
- Only `voice/` imports `google.adk` live APIs or `google.genai` live types.

These rules make NF-15 real: replacing Gemini Live means writing a new `voice/` adapter.

---

## 6. Mobile app (Flutter)

### 6.1 Main packages (⚠ spike audio on day 1)

| Concern            | Package                                                                                     |
| ------------------ | ------------------------------------------------------------------------------------------- |
| State, DI          | `flutter_riverpod`                                                                          |
| Routing, deep link | `go_router`; handles `sarathi://talk` and `sarathi://screen/<name>`                        |
| WebSocket          | `web_socket_channel`                                                                        |
| Mic capture        | `record`: PCM16 stream, 16 kHz mono, `echoCancel` and `noiseSuppress` on, voice-communication source |
| Streaming playback | `flutter_pcm_sound` or `flutter_sound`: 24 kHz PCM16 feed with instant flush (barge-in). Pick in the spike. |
| Firebase           | `firebase_core`, `firebase_auth`, `cloud_firestore` (offline persistence on), `firebase_storage`, `firebase_messaging` |
| Charts             | `fl_chart`                                                                                  |
| Photo              | `image_picker` (camera) + `flutter_image_compress` (≤ 300 KB, NF-4)                         |
| Widgets            | `home_widget` + Kotlin `AppWidgetProvider` (RemoteViews)                                    |
| Formatting         | `intl` (`NumberFormat.currency(locale: 'en_IN')` gives ₹1,85,000)                           |
| Calls              | `url_launcher` (`tel:18001801551` for KCC, C-5)                                             |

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
- **Hold-to-talk mode** (🟡 D-7) is a settings toggle. It sends `activity.start` / `activity.end` and the server disables automatic VAD. It is our insurance for a noisy demo hall.
- **Echo**: on speakerphone, Gemini's own voice can trigger barge-in. Mitigations, in order:
  1. Android AEC through the voice-communication source.
  2. Mute mic frames while `speaking` (half-duplex fallback).
  3. Hold-to-talk.
  Test on the actual demo phones.

### 6.3 Screens (P0)

| Screen            | Data source                                                                 | PRD     |
| ----------------- | --------------------------------------------------------------------------- | ------- |
| Home              | `farmers/{f}`, `feed` (today), `summaries/{season}`, `price_series` (main crop) | R-1, P-3 |
| Orb overlay       | WS events (captions, cards, agent status)                                   | V-1..6  |
| Farm books        | `summaries/{season}`, `parties` (balances), `entries` (recent)             | R-2, H-7/8 |
| Worker ledger     | `entries` where `party_id == x`, `parties/{x}`                              | H-8     |
| Price analysis    | `price_series/{crop}_{mandi}`, `prices_today/{crop}`                        | R-3, M-1..3 |
| Diagnosis         | `diagnoses/{id}` plus the photo from Storage                               | C-1/3/4/5 |
| Briefing player   | `briefings/{date}` plus the MP3 from Storage                               | P-1/2   |
| Onboarding        | WS (onboarding mode) plus permission prompts                               | O-2/3/8 |

Every chart has a **"सुनाओ" button**. The card payload already holds a `speak` string, so the app sends `ui.speak {card_id}` and the server makes the live session say it, or the app plays cached TTS when offline (R-5).

**Voice navigation (R-7)**: the `open_screen` tool sends `navigate {screen, params}` and the app routes to that screen.

### 6.4 Offline (P0 = reads only, 🟡 D-11)

- **The report data is preloaded.** On app start and on reconnect, the app opens listeners for everything the report screens need, whether or not they have been opened: the farmer doc, summaries, Parties, Entries for the current and previous Season, `prices_today` and the Price series for the farmer's crops and Mandis. That is a few hundred small documents. The Firestore offline cache then serves **every** report screen with no network, including screens never opened while online.
- A first launch with no network at all has nothing cached. It shows an empty state that says so; this is acceptable for P0.
- The orb shows "नेटवर्क नहीं है" and speaks it from a bundled audio clip, because without network there is no TTS.
- Hisaab offers a **tap-entry form** that queues a REST call (V-9 basic).
- Queued voice capture is P1.

### 6.5 Localisation (NF-24, V-11)

Localisation is built in from the first commit. The demo ships **`hi` (default) and `en`**, and adding a regional language is a **content-only** change.

| Layer                | How it's localised                                                                                                                                                                       |
| -------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| App UI               | Flutter `gen_l10n` with ARB files (`app_hi.arb`, `app_en.arb`). ICU placeholders and plurals; no string concatenation. Locale comes from the farmer profile, with a device-locale fallback. |
| Cards                | The server sends **structured values plus `speak`**. The app owns every visible label (ARB keys per card type), so a Card renders in any locale from the same payload.                    |
| Feed                 | Stored as `kind` + `params`, rendered by the app through ARB. No stored sentences.                                                                                                       |
| Spoken text          | `speak`, Briefing templates and error messages come from per-locale template files on the server (`server/sarathi/i18n/<locale>/*.yaml`), selected by the Session locale.                 |
| Prompts              | Persona and agent prompt files per locale (`prompt.<locale>.md`). The farmer context is the same for every locale.                                                                       |
| Numbers and dates    | `domain/money.py` and the date helpers take `locale`. Indian digit grouping everywhere; number words per locale (Hindi, Indian English "two lakh").                                         |
| Content              | Crop KB, crops and Mandis carry `names{hi,en,…}` and per-locale text fields. A missing locale falls back to `hi`, and a test flags it.                                                     |
| Voice                | Live voice and TTS voice are picked per locale from config (`VOICES[locale]`).                                                                                                           |
| Fonts                | Bundled Noto Sans plus Noto Sans Devanagari. Other scripts (Gujarati, Gurmukhi…) are added with their locale.                                                                             |

**Rule of thumb:** code identifiers and stored enums are English (`labour_advance`), and every word a farmer sees or hears is looked up by locale. Farm terms stay farm terms in each language (EN UI shows "Advance (peshgi)").

---

## 7. Server (`sarathi-api`)

### 7.1 Layers

```mermaid
flowchart TB
  subgraph sarathi-api
    GW["gateway/<br/>WS + REST, Firebase ID-token auth,<br/>client protocol"]
    VP["voice/ VoiceProvider<br/>(ADK run_live ↔ Gemini Live)"]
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
   2. `VoiceProvider.open()` creates an ADK `Runner.run_live()` with a `RunConfig` that sets:
      - the voice name;
      - input and output transcription on;
      - session resumption on;
      - context-window compression on;
      - response modality AUDIO.
   3. It returns `session.ready`, then **re-sends the Card for every open Draft** of this farmer, so a confirm interrupted by a dropped connection carries on in the new Session (§9.2).
3. **Stream.** Binary frames from the app go to `LiveRequestQueue.send_realtime(audio/pcm;rate=16000)`. ADK events come back as follows:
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
5. **GoAway / reconnect.** On Live connection recycling (about every 10 min), ADK resumes with the stored handle. The app's WS is untouched (V-12 groundwork). **⚠ verify** that ADK's transparent resumption works on the chosen model.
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

The persona, hard rules and agent sections live in `agents/*/prompt.md` and are assembled by `coordinator/prompt.py`. The evals (§18) pin their behaviour.

### 7.4 Tool catalog (P0)

All tools validate inputs server-side (X-2) and return `{for_model: {...,"speak": "..."}, card?: Card}`.

**Timeouts.** The registry wraps every Tool in a deadline: **3 s** for reads, **8 s** for writes, **15 s** for `diagnose_crop`. If a read times out, it is cancelled and returns a typed `timeout` error with a Hindi `speak` ("अभी जवाब नहीं मिल रहा, फिर से पूछिए"). A write that times out is **not** cancelled mid-transaction. The model is told "still saving, check the screen", and the `entry_saved` Card follows if the idempotent commit lands. Integration calls (Vertex, TTS, data.gov.in) set their own client timeouts below the Tool deadline. Every timeout is logged with the Tool name.

| Agent       | Tool                                                                         | Does                                                                                                                                     | Card                            | PRD                  |
| ----------- | ---------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------- | -------------------- |
| Coordinator | `get_daily_roundup()`                                                        | Calls the three agents' `summary_today()` in parallel, in code, and merges the results. The briefing job uses the same function.          | `roundup`                       | V-6, P-1             |
| Coordinator | `open_screen(screen, params)`                                                | Navigates the app                                                                                                                        | — (`navigate` event)            | R-7                  |
| Mandi       | `get_prices_today(crop?, mandi_ids?)`                                        | Modal, min and max price; change vs the previous reported day; data date and source; stale flag                                           | `price_today`                   | M-1, M-6             |
| Mandi       | `get_price_trend(crop, mandi_id?, window=30)`                                | 7/30/90-day direction, % change, high and low with dates, one insight line (computed)                                                    | `price_trend`                   | M-2                  |
| Mandi       | `compare_mandis(crop)`                                                       | Ranks the farmer's mandis by today's modal price, best marked, ₹ gap                                                                     | `mandi_compare`                 | M-3                  |
| Hisaab      | `find_party(name)`                                                           | Fuzzy match on name and aliases (Hindi/Latin transliteration); returns candidates                                                         | `clarify` (if > 1)              | H-5                  |
| Hisaab      | `hisaab_draft(kind, party?, amount?, category?, qty?, unit?, rate?, crop?, mandi?, date?, note?)` | Creates a **draft** for payment, advance, input purchase (cash or udhaar), sale or udhaar repayment. Returns the missing fields if incomplete. | `entry_confirm`                 | H-1, H-2             |
| Hisaab      | `hisaab_draft_worker(name, terms_kind, amount_or_rate, unit?, start_date?)`  | Draft for a new worker with terms (yearly, daily or per-unit)                                                                            | `entry_confirm`                 | H-19                 |
| Hisaab      | `hisaab_draft_attendance(date, present[], leave[], half_day[], piece_work[{name, qty, unit}])` | One draft for the day's work; earnings previewed from terms                                                                              | `entry_confirm` (multi-line)    | H-20                 |
| Hisaab      | `hisaab_amend(draft_id, changes)`                                            | "नहीं, 400 था": updates the draft and the card in place                                                                                  | `entry_confirm` (update)        | H-4 (P0 part)        |
| Hisaab      | `hisaab_confirm(draft_id)`                                                   | **Gate (§9.2)**, then a transactional commit, projection recompute and sale price check                                                   | `entry_saved` (10 s undo)       | H-2, H-6, H-21       |
| Hisaab      | `hisaab_cancel(draft_id)`                                                    | Drops the draft                                                                                                                          | `entry_cancelled`               | H-2                  |
| Hisaab      | `hisaab_undo(entry_id \| "last")`                                            | Soft-voids the entry, recomputes projections                                                                                             | `entry_voided`                  | H-3                  |
| Hisaab      | `get_balance(party)`                                                         | Earned, paid and balance per the party's terms                                                                                           | `balance`                       | H-6, H-9             |
| Hisaab      | `get_totals(scope=season\|month, month?, category?, season_id?)`             | Sales, costs by category, profit                                                                                                         | `season_summary` / `month_totals` | H-7, H-22            |
| Hisaab      | `list_entries(party?, kind?, since?, limit=10)`                              | "पिछले हफ़्ते क्या क्या दिया?"                                                                                                          | `entry_list`                    | H-9                  |
| Crop        | `diagnose_crop(photo_id, crop, plot?, stage_days?, days_since_spray?, affected_share?, farmer_words)` | Out-of-band multimodal call (§12); returns top-3 with confidence, remedy from the curated KB, sources and the escalation flag             | `diagnosis` + `remedy`          | C-1, C-3, C-4, C-8   |
| Crop        | `escalate_to_expert(reason)`                                                 | KCC/KVK call card                                                                                                                        | `escalate`                      | C-5                  |
| Profile     | `update_profile(patch)`                                                      | Onboarding writes: name, village, district, crops with area (bigha→acre via `units.py`), plots, mandis, workers                          | `profile`                       | O-2, O-8             |

The **sale price check (H-21)** is not a model tool. `hisaab_confirm` for a `sale` calls `domain.prices.check_sale(rate, crop, mandi, date)` in code and stores `vs_modal_paise` on the entry. The Hisaab agent asks the Mandi agent through a function call, not through the LLM.

### 7.5 REST endpoints

| Method + path                                           | Caller            | Purpose                                                                   |
| ------------------------------------------------------- | ----------------- | ------------------------------------------------------------------------- |
| `POST /v1/drafts/{id}:confirm` · `:cancel`              | App (tap)         | Tap path for H-2. Same service method as the voice path; idempotent        |
| `POST /v1/entries/{id}:undo`                            | App (tap)         | H-3                                                                       |
| `POST /v1/entries:tap`                                  | App (offline/tap) | Tap-based entry fallback (V-9), with an idempotency key                   |
| `POST /v1/briefings/today`                              | App               | Get or generate today's briefing (on-demand fallback)                     |
| `POST /internal/jobs/mandi-ingest` · `/mandi-backfill` · `/briefing` | Cloud Scheduler (OIDC, **verified in app**, §16) | Jobs (§11, §13)                                                           |
| `POST /admin/demo/bind` · `/demo/reset` · `/briefing/run` | Us (admin token)  | Demo ops (§19)                                                            |
| `GET /health`                                          | Cloud Run         | Liveness                                                                  |

---

## 8. App ↔ server real-time protocol

One WebSocket per app instance. **Binary frames carry audio only. Text frames carry JSON `{type, id, ts, ...}`.** The schemas live in `protocol/` and fixtures are shared by both sides' tests.

### 8.1 Client → server

| type                                 | Payload                                                       | Notes                                             |
| ------------------------------------ | ------------------------------------------------------------- | ------------------------------------------------- |
| *(binary)*                           | PCM16 LE, 16 kHz mono, about 40 ms per frame (1,280 bytes)    | Only between `session.start` and `session.end`    |
| `session.start`                      | `{mode, client_version, screen, locale}`                              | `mode`: `talk` · `onboarding`                     |
| `session.end`                        | `{}`                                                          |                                                   |
| `activity.start` / `activity.end`    | `{}`                                                          | Hold-to-talk mode only                            |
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

`price_today`, `price_trend`, `mandi_compare`, `entry_confirm`, `entry_saved`, `entry_cancelled`, `entry_voided`, `balance`, `season_summary`, `month_totals`, `entry_list`, `clarify` (options to tap), `diagnosis`, `remedy`, `escalate`, `roundup`, `briefing`, `profile`, `notice` (disclaimer, consent, errors).

Every payload includes `speak` (a Hindi sentence with numbers in words plus digits, for read-back and "सुनाओ"), `as_of`, `source`, and only computed values.

---

## 9. Data model and ledger rules

### 9.1 Firestore collections

```
farmers/{farmerId}
  name, honorific, village, district, state, locale:"hi", bigha_acres_factor,
  main_crop, mandi_ids[], briefing_time:"06:00", consent:{version, at},
  current_season_id, created_at
  ├── plots/{plotId}            name, area_acres, tenure: owned|leased|batai, crop_by_season{}
  ├── parties/{partyId}         name, aliases[], kind: labourer|dealer|trader|landowner|other,
  │                             terms?{kind: yearly|daily|per_unit, amount_paise|rate_paise,
  │                                    unit?, start_date, end_date?},
  │                             balance_paise (projection; +ve = farmer owes), earned_paise,
  │                             paid_paise, last_entry_at
  ├── drafts/{draftId}          kind, fields{}, missing[], presented_at, card_version,
  │                             status: open|confirmed|cancelled|expired, created_at,
  │                             updated_at, expires_at (TTL 15 min), spoken_ok_at?,
  │                             confirm_utterance?{text, at, decision}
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
  │                             remedy{...}, sources[], escalate: bool, model, created_at
  ├── feed/{itemId}             agent, kind, params{}, card_type, ts   ← structured; the app renders the title from ARB
  └── briefings/{yyyy-mm-dd}    facts{}, locale, text, audio_path, generated_at, played_at?

mandis/{mandiId}                names{hi,en}, district, state, agmarknet_market, lat, lng
crops/{cropId}                  names{hi,en}, agmarknet_commodity ("Soyabean","Wheat",
                                "Bengal Gram(Gram)(Whole)" ⚠ verify), msp_paise_per_qtl?
price_series/{cropId}_{mandiId} variety, points[{date, min, modal, max, variety, arrivals_t?}]
                                (last 120 days, sorted; one variety per series, §11),
                                last_date, source, fetched_at      ← one-doc read for trends
prices_today/{cropId}           by_mandi{mandiId:{date, min, modal, max, prev_modal}}, as_of
ingest_runs/{runId}             job, started_at, rows, errors[], status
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
- Permissions are requested in context by the app when the server sends `card: notice{permission: mic|camera|notifications}` (O-3).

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
  - `content/mandis_mp.yaml` lists a **preferred variety order per crop** (soybean: `Yellow` → `Soyabean` → `Other`; wheat: `Lokwan` → `Mill Quality` → `Other`; chana: `Desi` → `Other`; ⚠ verify the exact names against real rows in ticket 11).
  - Each `price_series/{crop}_{mandi}` is pinned to the first variety in that order with ≥ 60% of the last 90 days reported.
  - Daily points from other varieties are stored but not used for trend, change or ranking.
  - If the pinned variety didn't report today, the price is a **Stale price** with its date. We never substitute another variety silently.
  - Cards and `speak` name the variety when it isn't the crop's default ("गेहूँ (शरबती)").
- **Shared and once a day (M-7).** Ingestion is per mandi and crop, never per farmer. We only ingest mandis listed in `content/mandis_mp.yaml`, starting with Indore, Dewas, Ujjain, Sanwer and Mhow; expand from the district.
- **Backfill (M-8).** `/internal/jobs/mandi-backfill?days=90` runs once at setup.
  - ⚠ The data.gov.in "current daily price" resource only holds the *current* day. History needs a different resource (e.g. "variety-wise daily market prices", which may need an API request), the Agmarknet CSV export, or a public mirror (e.g. the Ashoka CEDA Agmarknet dataset).
  - **Day-1 task:** confirm which source gives 90 days for our 5 mandis × 3 crops, and load it through `seed/`'s CSV importer if no API exists.
- **Freshness (M-6).** Agmarknet often posts the same day's prices late in the evening, so the 05:15 run mostly returns yesterday's prices. The briefing says "कल का भाव" when `date < today`.
- **Demo mode.** With `MANDI_SOURCE=snapshot`, tools read a frozen copy in `seed/mandi_snapshot/`, so a data.gov.in outage on 6 Dec can't break the demo (§19).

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
  LIVE-->>F: (voice) "कितने दिन की फसल है? पिछली दवाई कब डाली?"
  F->>LIVE: "40 दिन, 10 दिन पहले"
  LIVE->>API: diagnose_crop(photo_id, crop=soybean, stage_days=40, days_since_spray=10, …)
  API->>APP: agent.status crop: working  (UI shows "जाँच रहे हैं…")
  API->>MM: image + farmer words + answers + curated KB (crop) → JSON schema (top-3, matched symptoms)
  MM-->>API: candidates [{problem_id, confidence, matched_symptoms}]
  API->>API: map problem_id → curated remedy (KB); drop anything not in KB; low confidence ⇒ escalate=true
  API->>APP: card diagnosis + remedy (+ escalate); write diagnoses/{id}, feed
  API-->>LIVE: for_model {top causes, remedy summary, speak, disclaimer}
  LIVE-->>F: (voice) likely cause, what to do, when to call KCC
```

- **The knowledge base is curated, versioned YAML in git** (`server/content/crop_kb/`). Each problem has:
  - `id`, Hindi and common names, crop, stages, key symptoms (text);
  - optionally reference image notes;
  - remedies: chemical options (generic name, registered for this crop and pest, dose per acre and per litre, timing, PHI, PPE), an organic/IPM option, and sources (ICAR/KVK URLs).
- Scope: about 12–20 problems for soybean and wheat. For P0 the whole KB for one crop goes into the diagnosis prompt (a few thousand tokens), so no RAG or vector DB is needed.
- **Safety in code (C-4).** The model only picks `problem_id`s. Remedies always come from the KB, so the model cannot invent a product or a dose. An agronomist review of the KB is NF-14 (P1 gate), but the demo KB should still be sourced and cited.
- **Grounding (C-8 basic).** KB sources are returned with each diagnosis. Google Search grounding on the diagnosis call is optional for P0, and only for the explanation text, never for remedies. **⚠ verify** whether the chosen `DIAG_MODEL` allows structured output and Search grounding together; if not, use structured output only.
- **Confidence → behaviour (C-3, C-5):**
  - high: one cause plus remedy;
  - medium: top 2–3 with "शायद";
  - low: ask for another photo (underside or whole plant) and show the KCC card.
- **Latency.** The diagnosis call takes about 3–8 s. On a sync-tool Live model the voice goes quiet, so the app shows the crop agent "working" animation. If the Live model supports non-blocking tools (3.8 Live), the model can say "देख रहा हूँ…" while waiting.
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

- **On stage nobody waits for 6 AM.** `POST /admin/briefing/run?farmer=demo&push=true` runs the same path instantly (§19).
- The same `roundup()` powers the voice roll-up "आज का हाल बताओ" (V-6). Voice uses live speech; the briefing uses pre-generated audio.
- FCM topics: `farmer_{id}` for the notification; data-only `prices_updated` for widgets.

---

## 14. Home-screen widgets (W-1, W-2)

| Widget           | Implementation                                                                                                                                                                                                                        |
| ---------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Bolo mic**     | Kotlin `AppWidgetProvider` with one large button whose `PendingIntent` opens `sarathi://talk`. The app's cold-start route opens the orb, immediately sends `session.start`, and starts capture. Mic permission is already granted during onboarding. A widget cannot record by itself. |
| **Mandi price**  | Shows the main crop, best mandi modal price, ▲/▼ vs the previous day, and the "as of" date. Data is written by the app through `HomeWidget.saveWidgetData` whenever the `prices_today` listener fires, **and** by the FCM background handler on `prices_updated`, which reads the Firestore cache or a small REST call. Android may throttle periodic updates; push-driven updates avoid that. |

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

Measure in the day-1 spike; the India ↔ us-central1 round trip is the fixed cost.

### 15.3 Mic widget → instant talk

1. Widget tap opens `sarathi://talk`.
2. The app cold or warm starts, and the router goes to the orb.
3. The WS connects (pre-auth cached) and sends `session.start`.
4. Capture starts and the orb pulses "बोलिए…". Target: talking within about 2 s of the tap on the demo phone.

### 15.4 Offline read (journey 7)

1. With no network, opening Farm books renders from the Firestore cache with an "as of" timestamp.
2. Tapping the orb gives the spoken "नेटवर्क नहीं है" from a bundled clip and shows the tap-entry fallback.
3. The fallback queues a REST call with an idempotency key. On reconnect it posts, and the server creates a **draft**. The app shows the confirm card, and the farmer confirms by tap.

---

## 16. Security and privacy (P0 level)

- **Auth (O-1, P0).** On first launch the app signs in **anonymously**, then the login screen links a **phone OTP** credential to that same uid. `POST /v1/me/bootstrap` creates `farmers/{uid}` and sets the claim `farmer_id = uid`. New accounts choose a **sample farm** (the server copies the demo seed into their own tree, isolated per account) or voice onboarding. Guards: SMS region policy India only, rate limits per uid, Firebase test numbers for CI. For our two stage phones, `POST /admin/demo/bind` (admin token) can still point a uid at the shared `demo_ramesh` farmer, which `make reset-demo` controls.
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
- **Server credentials.** Cloud Run runs as a dedicated service account with Vertex AI User, Datastore User, Storage Object Admin (bucket-scoped), Firebase Messaging and Secret Accessor. No keys in the app (NF-13).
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
| GCP project             | One project (`sarathi-516213`), Firebase enabled on it; managed by Terraform in `infra/terraform/` (state in `gs://sarathi-516213-tfstate`)                                                                                          |
| Cloud Run `sarathi-api` | us-central1. **Min instances 0 while developing, 1 from 5 Dec** (no cold start on stage), max 3. Request timeout **3600 s** (WS lifetime), session affinity on, concurrency 20, 1 vCPU / 1 GiB, CPU always allocated |
| Build and deploy        | `make deploy` → `infra/deploy.sh`: `gcloud builds submit server/` as the `cloud-build` SA, then `gcloud run deploy sarathi-api --image`. Tag each demo build. Roll back with `gcloud run services update-traffic --to-revisions` |
| Config                  | Env: `LIVE_MODEL`, `LIVE_VOICE`, `DIAG_MODEL`, `TTS_VOICE`, `MANDI_SOURCE=live\|snapshot`, `DEMO_FARMER_ID`, `TZ=Asia/Kolkata`. Secrets from Secret Manager                |
| Scheduler               | `mandi-ingest` (15 5 \* \* \* and 30 20 \* \* \* IST), `briefing` (55 5 \* \* \* IST), with OIDC to the service. Created paused (`jobs_paused` in Terraform) until their endpoints ship (tickets 11, 16) |
| App build               | `flutter build apk --release --flavor demo` → Firebase App Distribution to 2 demo phones. The flavour points at the prod API. A `dev` flavour points at a local server through `adb reverse` |
| CI (GitHub Actions)     | Server: ruff, pytest (domain golden tests, tool contract tests against `protocol/fixtures`), import-linter. App: `flutter analyze`, `flutter test`, APK build artefact. Deploy stays manual for demo week |
| Local dev               | `make dev`: uvicorn against the Auth, Firestore and Storage emulators (`make emulators`; ports 9099, 8081, 9199) and real Vertex (impersonating `sarathi-api`). The app's dev flavour points at the laptop. A Python CLI client (`server/tools/live_cli.py`) streams laptop mic audio to the WS to test the server without the app |

### 17.1 Observability and cost (NF-21, at demo level)

- Structured JSON logs to Cloud Logging, keyed by `session_id`, `farmer_id` (hashed), `turn` and `tool`.
- Per tool call: name, latency, ok or error.
- Per session: duration, audio-in seconds, audio-out seconds and token usage (from Live `usage_metadata`). These give the estimated cost per session, which answers Rishi's 10-minute cost question with real numbers.
- One log-based dashboard: sessions per day, p50/p90 time to first audio, tool error rate, cost per session.
- ADK and OpenTelemetry traces to Cloud Trace are optional; switch them on if cheap.

---

## 18. Evaluation and testing

| Layer                  | What                                                                                                                                                                                                                         | When                                         |
| ---------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------- |
| Domain golden tests    | Balances for daily, yearly and per-unit workers, udhaar, season P&L, price trend, % change, ranking, bigha conversion, Hindi number words                                                                                    | Every commit (CI)                            |
| Tool contract tests    | Each tool's validation and card payload against `protocol/cards.schema.json`                                                                                                                                                 | CI                                           |
| Confirm-gate tests     | Model calls confirm without a farmer turn → rejected; tap path → accepted; double confirm → one entry                                                                                                                       | CI                                           |
| **Intent evals on the live model, text input** | `evals/*_utterances.yaml`: Hindi and Hinglish utterances → expected tool and key args (party, amount, kind, crop). Run through the **same `LIVE_MODEL`, prompt and tools** via `VoiceProvider`, sending each utterance as a text turn and recording the Tool calls (audio output discarded). This tests the real model's tool choice without speech recognition noise. Report intent and slot accuracy (NF-16/19). | On every prompt or tool change; nightly      |
| Live audio evals       | 15–20 recorded clips (accents, background noise) streamed through the deployed WebSocket; checks Tool calls, the confirm-gate decisions and the spoken-number check from logs. This is the **release gate**: a demo build ships only if it passes.                                                                                  | Daily from day 4; before every demo build    |
| Crop photo eval        | 15–20 labelled photos → top-1 and top-3 vs label; check that remedies always come from the KB                                                                                                                              | After KB changes                             |
| Demo script run        | Full PRD §8 script on both demo phones, on the demo network                                                                                                                                                                | Twice daily from day 6                       |

---

## 19. Demo Day hardening

- **Deterministic demo state.** `POST /admin/demo/reset` (`make reset-demo`) wipes `farmers/demo_ramesh` and reloads `seed/demo_farmer.yaml`:
  - plots (owned plus leased);
  - workers: Ramu (daily), Shyam (yearly ₹60,000) and Geeta (per-kg);
  - a dealer with udhaar;
  - about 4 weeks of entries;
  - a completed Kharif 2026 soybean sale (🟡 D-5);
  - one open crop follow-up.
  Run it before each rehearsal and right before going on stage.
- **Briefing on cue.** Use `/admin/briefing/run?push=true` a minute before the briefing segment, so the notification arrives live.
- **Data independence.** Set `MANDI_SOURCE=snapshot` for the demo build, so the tools use frozen, realistic 90-day prices (taken from real backfilled data). Switch to `live` only if the upstream feed has been stable for days.
- **Judges' phones.** A QR code on the table and the slides opens an APK download page (a public object on the media bucket or Firebase Hosting, with "install unknown apps" steps in Hindi and English). Judges sign in with their own number and pick **sample farm**. Each judge gets an isolated copy, so nobody's demo breaks anyone else's. Rehearse the full install → OTP → sample farm path on a phone that has never seen the app.
- **Two phones**, both bound to the demo farmer, both pre-warmed (app open, WS connected). Bring a personal hotspot plus the venue Wi-Fi, and a wired or clip mic if the stage allows.
- **Backup video** of the full script recorded on day 8 (Rishi's open question: name the person who runs it).

**Failure matrix:**

| Failure                     | What the audience sees                                                       | Our move                                                                 |
| --------------------------- | ---------------------------------------------------------------------------- | ------------------------------------------------------------------------ |
| Live model errors or slow   | Spoken or shown error; orb retries once                                      | Switch `LIVE_MODEL` to the fallback model (env var, one revision) or go to the backup video |
| Noisy hall breaks VAD       | Sarathi interrupts itself                                                    | Hold-to-talk toggle (D-7)                                                |
| Upstream mandi API down     | Nothing (snapshot)                                                           | —                                                                        |
| Network drop                | Offline banner; books still visible                                          | Turn it into journey 7, then hotspot                                     |
| Wrong entry recorded        | Confirm card catches it                                                      | "नहीं, 400" correction is part of the script                            |
| Diagnosis wrong or low confidence | Top-3 + escalate card                                                  | Use a pre-tested photo from the eval set on stage                        |

---

## 20. Decisions needed

Defaults are applied in this doc. Only the first five need an answer soon.

| ID      | Decision                                                                              | Recommendation (default)                                                                                                                                       | Needed by           |
| ------- | ------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------- |
| **D-1** | Which Live model?                                                                     | Try `gemini-3.8-live` on Vertex us-central1 on day 1 (Hindi, latency, tools, async tools). If it hits allowlist or access errors, use the GA native-audio model available on Vertex. It is a config flag either way. | Day 1 spike (29 Nov) |
| **D-2** | Firestore location (hard to change later; a move means a new named DB plus migration) | **us-central1**, co-located with the server, for voice latency. Revisit an India region for P1 together with Q-RESIDENCY.                                       | Before creating the DB (day 1) |
| **D-5** | Which season does "is season mein kitna fayda" mean in the demo?                      | The demo farmer's **Kharif 2026** (soybean sold in Oct–Nov) is `current_season_id` for P&L, so profit is positive and meaningful. Rabi 2026-27 has only sowing costs. `get_totals` also accepts `season_id` for "पिछला/यह सीज़न". | Before seeding (day 3) |
| **D-6** | Yearly worker balance                                                                 | **agreed − paid** ("₹60,000 में से ₹22,000 दिए, ₹38,000 बाकी"). Leaves are recorded, not deducted. Pro-rata accrual is P1.                                      | Day 2 (ledger core) |
| **D-7** | Open-mic vs hold-to-talk on stage                                                     | Build both. Open-mic is the default; the hold-to-talk toggle is the fallback. Decide on day 7 after a rehearsal in a noisy room.                               | Day 7               |
| D-3     | Server language                                                                       | Python (AD-9)                                                                                                                                                  | —                   |
| D-4     | Repo shape                                                                            | Monorepo (AD-1)                                                                                                                                                | —                   |
| D-8     | Weather in the P0 briefing (P-6 stretch)                                              | Skip unless day 6 has slack. If added, use Google Maps Platform Weather API (Google story) with Open-Meteo as the keyless fallback.                             | Day 6               |
| D-9     | Widgets for P0 (Q-WIDGET)                                                             | Bolo mic + Mandi price                                                                                                                                         | —                   |
| D-10    | Auth for demo                                                                         | **Phone OTP for everyone** (changed 29 Nov: judges use their own phones) + sample farm; admin bind only for our stage phones (§16)                                                                                                                        | —                   |
| D-11    | Offline at P0 (Q-OFFLINE)                                                             | Reads only + tap-entry fallback                                                                                                                                | —                   |
| D-12    | App state management                                                                  | Riverpod                                                                                                                                                       | —                   |

## 21. Verify on day 1

1. The Vertex `gemini-3.8-live` model is accessible in us-central1 from our project (*30 Nov: listed in the us-central1 publisher catalogue, together with `gemini-3.8-flash`; calls wait on billing, Plan A12*). ADK `run_live` works with it: function tools, transcription, resumption, compression.
2. The ADK event that marks a completed user turn, needed for the confirm gate (§9.2).
3. Whether hold-to-talk works: disabling automatic VAD plus `activity_start/end` through ADK's `LiveRequestQueue`.
4. Flutter PCM streaming playback with instant flush, plus AEC on the demo phones.
5. The Cloud Run WebSocket holds a 15-minute session without drops (timeout 3600 s, affinity on).
6. data.gov.in: the API key works, MP rows exist for our 5 mandis × 3 crops, the commodity names match, and which source gives 90 days of history (§11).
7. The `hi-IN` Chirp 3 HD voice with the same name as the Live voice exists. If not, pick the closest Hindi female voice.
8. `DIAG_MODEL`: whether structured output and Search grounding work together; image latency with a 300 KB photo.
9. How far input transcription lags a function call on the chosen Live model; whether the 1.5 s wait in §9.2 is enough.
10. Output transcription quality for Hindi numbers (digits vs words) for the spoken-number check (§9.4).
11. Real Agmarknet variety names per crop at our Mandis (§11).
12. The Vertex Live **concurrent sessions** quota for the project. Judges may use the app at the same time, so request an increase if it is below ~20.
13. Firebase Phone Auth SMS delivery to Indian numbers from this project, and the SMS cost per verification on Blaze.

## 22. Suggested build order (28 Nov → 6 Dec)

There are three tracks. With two people, one usually owns **App** and the other **Agent**, and **Data/Platform** is shared.

| Days               | App track                                                                     | Agent track                                                                                           | Data / platform track                                                                    |
| ------------------ | ----------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------- |
| **1** (28–29 Nov)  | Flutter skeleton; audio capture and playback spike on the demo phone           | ADK `run_live` on Cloud Run with one dummy tool; Hindi latency test via `live_cli.py` (D-1)            | GCP/Firebase setup, Firestore (D-2), secrets, monorepo, CI, `protocol/` v0, data.gov.in check |
| **2–3** (30 Nov–1 Dec) | WS LiveSession + orb + captions + card renderer (generic) end to end        | Coordinator prompt, tool registry, Mandi tools, Hisaab draft/amend/confirm/undo                       | `domain/` ledger, workers and prices with golden tests; mandi backfill + ingest; seed v1  |
| **4–5** (2–3 Dec)  | Home + feed, Farm books, Price analysis, confirm/undo cards, photo flow       | Crop doctor (KB YAML + diagnosis), roll-up, onboarding mode, text evals v1                            | Briefing job + TTS + FCM; widgets (mic + price); Firestore and Storage rules              |
| **6–7** (4–5 Dec)  | Polish: Hindi strings, ₹ formatting, "सुनाओ", offline banner, hold-to-talk    | Eval fixes, prompt tightening, latency tuning; live video only if everything else is green            | Demo reset, snapshot mode, dashboards; rehearsals ×2 a day                                |
| **8** (5 Dec eve)  | **Feature freeze**, release APK on both phones                                | Freeze prompt and model                                                                               | Backup video, final reset                                                                |
| **Demo** (6 Dec)   | —                                                                             | —                                                                                                     | `make reset-demo`, pre-warm, go                                                          |

---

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
