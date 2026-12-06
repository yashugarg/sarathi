# Sarathi

Sarathi is a voice-first Hindi farm assistant for Indian smallholder farmers. The farmer talks; three agents (Mandi, Hisaab, Crop doctor) do the work behind a single Sarathi voice: today's mandi prices, the farm's books, and crop problems from a photo. Every answer comes back spoken and as a card on screen. Every number comes from code, not from the model, and money is saved only after the farmer confirms it.

## Try it

1. Download [`sarathi.apk`](https://github.com/yashugarg/sarathi/releases/latest/download/sarathi.apk) (always the newest build; release notes are on [the latest release](https://github.com/yashugarg/sarathi/releases/latest)). It needs Android 7 or newer.
2. Open it and allow installs from unknown sources when Android asks.
3. Tap **Try sample farm** to explore a seeded demo farm. Phone OTP login works too.
4. Tap the mic and ask in Hindi, for example "आज सोयाबीन का भाव क्या है?"

The demo server was sized for Demo Day (6 Dec 2026). It may be scaled down after the event, so the app can be slow to answer or offline.

## Screenshots

<p>
  <img src="docs/images/home.png" width="200" alt="Home screen">
  <img src="docs/images/talk.png" width="200" alt="Talk screen, ready to listen">
  <img src="docs/images/mandi.png" width="200" alt="Mandi prices">
  <img src="docs/images/hisab.png" width="200" alt="Hisaab: season profit, spending and dues">
</p>

## Architecture

- The Flutter app streams microphone audio over a WebSocket (`/v1/live`) to `sarathi-api`, one Python service on Cloud Run.
- `sarathi-api` relays the audio to Gemini Live on Vertex AI and runs the tools the model calls.
- The tools belong to three agents: Mandi (prices), Hisaab (the books) and Crop doctor (photo diagnosis from a curated knowledge base).
- Results come back as spoken audio plus typed cards built from tool results, never from model text.
- Firestore holds the farm's data and Cloud Storage holds crop photos. The app reads Firestore live; only the server writes.

Details, diagrams and the protocol are in [`docs/HLD.md`](docs/HLD.md).

## Tech stack

| Part   | Stack                                                                                  |
| ------ | -------------------------------------------------------------------------------------- |
| App    | Flutter (Android), Riverpod, go_router, Firebase Auth, Firestore listeners, FCM         |
| Server | Python 3, FastAPI, `google-genai` (Gemini Live and Gemini multimodal on Vertex AI)      |
| Cloud  | Cloud Run, Firestore, Cloud Storage, Secret Manager, Cloud Scheduler, Terraform         |

## Repo map

| Path           | What                                                                                   |
| -------------- | -------------------------------------------------------------------------------------- |
| `apps/mobile/` | Flutter app ([README](apps/mobile/README.md))                                          |
| `server/`      | Python service: gateway, voice, coordinator, agents, domain, store, jobs ([CLAUDE.md](server/CLAUDE.md)) |
| `protocol/`    | JSON Schemas and fixtures for every app↔server message and card ([README](protocol/README.md)) |
| `infra/`       | Terraform, Firebase rules, deploy scripts ([README](infra/README.md))                  |
| `seed/`        | Demo farmer data and the frozen mandi snapshot                                         |
| `evals/`       | Hindi utterance sets, crop photo labels, eval runners ([README](evals/README.md))      |
| `docs/`        | PRD, HLD, ADRs                                                                         |

## Quick start

Needs `uv`, Flutter (stable), the Firebase CLI and `gcloud`.

```
make help        # every target
make test        # server unit tests with coverage
make lint        # ruff + import-linter
make emulators   # Auth, Firestore and Storage emulators
make dev         # sarathi-api on :8080 (copy .env.example to server/.env.local first)
make evals       # eval scorer tests and runners (skip without credentials)
make deploy      # build server/ and deploy to Cloud Run (see infra/README.md)
```

Build the app:

```
cd apps/mobile
flutter build apk --debug --flavor demo     # Cloud Run; --flavor dev for a local server
flutter build apk --release --flavor demo   # release signing: see apps/mobile/README.md
```

The APK is at `apps/mobile/build/app/outputs/flutter-apk/app-<flavor>-<debug|release>.apk`.

## Docs

- [`docs/PRD.md`](docs/PRD.md): what and why, with the requirement IDs used everywhere.
- [`docs/HLD.md`](docs/HLD.md): how it is built, the protocol, data model, tool catalog and known limitations.
- [`docs/adr/`](docs/adr/): architecture decisions.
- [`GLOSSARY.md`](GLOSSARY.md): the words we use in code, tests and tickets.
- [`infra/README.md`](infra/README.md): cloud resources, deploys and the setup runbook.
- [`evals/README.md`](evals/README.md): how to run the evals and the latest results.
- [`CLAUDE.md`](CLAUDE.md): working rules for this repo.
- [`SECURITY.md`](SECURITY.md): how to report a security issue.
- [Prototype deck](docs/Sarathi_Prototype_Deck.pdf): the slides submitted for Build with Gemini.

## Team

- Yashu Garg ([@yashugarg](https://github.com/yashugarg))
- Rishi Patidar ([@patidar-rishi](https://github.com/patidar-rishi))

## License

[MIT](LICENSE).
