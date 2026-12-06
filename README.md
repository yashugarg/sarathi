# Sarathi

Sarathi is a voice-first Hindi farm assistant for Indian smallholder farmers. The farmer talks; three agents (Mandi, Hisaab, Crop doctor) do the work behind a single Sarathi voice: mandi prices, the farm's books, and crop problems from a photo. Every answer comes back spoken and as a card on screen.

It is a Flutter Android app plus one Python server (`sarathi-api`) on Google Cloud Run, using Gemini Live on Vertex AI. The app talks only to our server, and every number comes from code, not from the model.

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

## Build the app

```
cd apps/mobile
flutter build apk --debug --flavor demo   # Cloud Run; --flavor dev for a local server
```

The APK is at `apps/mobile/build/app/outputs/flutter-apk/app-<flavor>-debug.apk`.

## Docs

- [`docs/PRD.md`](docs/PRD.md): what and why, with the requirement IDs used everywhere.
- [`docs/HLD.md`](docs/HLD.md): how it is built, the protocol, data model, tool catalog and known limitations.
- [`docs/adr/`](docs/adr/): architecture decisions.
- [`GLOSSARY.md`](GLOSSARY.md): the words we use in code, tests and tickets.
- [`infra/README.md`](infra/README.md): cloud resources, deploys and the setup runbook.
- [`evals/README.md`](evals/README.md): how to run the evals and the latest results.
- [`CLAUDE.md`](CLAUDE.md): working rules for this repo.
