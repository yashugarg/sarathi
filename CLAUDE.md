# Sarathi

Sarathi is a voice-first Hindi farm assistant for Indian smallholder farmers. It is a Flutter Android app plus one Python agent server on Google Cloud, using Gemini Live on Vertex AI. The farmer talks, and three agents (Mandi, Hisaab, Crop doctor) do the work behind a single Sarathi voice. Demo Day is **6 Dec 2026**: optimise for a reliable demo path over breadth.

## Read before working

- **What and why:** `docs/PRD.md`. Requirement IDs (V-, H-, M-, C-, P-, R-, W-, O-, X-, NF-) are the shared reference in tickets, tests and commits.
- **How:** `docs/HLD.md` covers components, the app↔server protocol (§8), the data model and ledger rules (§9), and the tool catalog (§7.4).
- **Words:** `GLOSSARY.md`. Name code, tests and tickets with its terms.
- **Decisions:** `docs/adr/`. When your change contradicts one, say so explicitly in the PR rather than working around it.
- **Work:** one ticket from `.scratch/<feature>/issues/` per session (`docs/agents/issue-tracker.md`). Known gaps are in `docs/HLD.md` §22.

## Repo map

```
apps/mobile/   Flutter app (see apps/mobile/CLAUDE.md)
server/        Python service sarathi-api: gateway, voice, coordinator, agents, domain, store, jobs (see server/CLAUDE.md)
protocol/      JSON Schemas + fixtures for every app↔server message and card — the contract
infra/         Terraform, Firebase rules, deploy scripts (see infra/CLAUDE.md, infra/README.md)
seed/          Demo farmer data, frozen mandi snapshot
evals/         Hindi utterance sets, crop photo labels, eval runners (see evals/README.md)
docs/          PRD, HLD, ADRs, agent config
```

## Product invariants

These hold in every change. A ticket that seems to need an exception goes back to a human.

1. **Numbers come from code.** Every ₹ amount, quantity, %, balance, total and price shown or spoken is computed in `server/sarathi/domain/` from stored data. The model chooses tools and explains their results (PRD H-18, M-2).
2. **Money goes through draft → confirm.** Tools create a Draft. An Entry exists only after the confirm gate passes (ADR-0005).
3. **The app talks only to our server.** Gemini and Vertex are reached only from `server/sarathi/voice/` and `server/sarathi/integrations/` (ADR-0002).
4. **The server is the only writer.** The app reads Firestore through listeners; every write is a server call (ADR-0004).
5. **Money is integer paise** end to end, formatted only at the edge (₹1,85,000 Indian grouping).
6. **Crop remedies come only from the curated crop KB** (`server/sarathi/content/crop_kb/`). The model picks a problem; the KB supplies the remedy (PRD C-4).
7. **Audio is streamed, never kept.** Raw audio is neither stored nor logged; only money entries keep the utterance text (NF-9).
8. **`protocol/` is the single source of truth** for messages and cards. A contract change updates the schema, the fixtures and both sides in one PR.

## Coding principles

- **KISS.** Write the simplest code that makes the current test pass and meets the ticket. Add configuration, abstraction or extension points when a ticket asks for them.
- **DRY.** Keep one source of truth per meaning: a schema in `protocol/`, a rule in `domain/`, a term in `GLOSSARY.md`, a Hindi string in its strings file. Extract shared code on the third repetition; two similar blocks can stay.
- **Deep modules.** Put a small interface over substantial behaviour, at a clean seam (the `codebase-design` skill). Prefer a few cohesive modules to many thin ones.
- **Comments say why.** Names and types carry the *what*. Add a one-line comment only for a reason the code can't show: a constraint, a gotcha, or a requirement reference (`# H-21: compare with that day's modal price`). Docstrings go on public module interfaces only. Delete commented-out code.
- **Fail loud inside, speak gently outside.** Internal errors raise with context. At the farmer's edge, every failure becomes a short Hindi message plus a fallback (NF-8).
- **Every user-facing word is localised** (NF-24, HLD §6.5): app ARB files, server `i18n/<locale>/` templates, `prompt.<locale>.md`, and content `names{}`. Locales are `hi` (default) and `en`; a new language must be a content-only change. Code identifiers and enums stay English.
- **Time is passed in.** Domain functions take `today` or `now` (IST) as an argument, so tests are deterministic.

## Testing

Aim for a pyramid by **test count**: **80% unit, 15% integration/e2e, 5% acceptance**. Work red → green, using the `tdd` skill.

| Layer                        | What it covers                                                                                                                                                                                                                                                                 | Runs                      |
| ---------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------- |
| **Unit (80%)**               | Server: `domain/` functions, tool handlers with in-memory fakes, prompt builder, protocol (de)serialisation. App: widget tests for cards and screens fed from `protocol/fixtures`, LiveSession state machine with a fake channel, formatters.                                    | Every commit and CI, < 30 s |
| **Integration / e2e (15%)**  | Server: store and transactions against the Firestore emulator; WebSocket gateway → coordinator → tools with `FakeVoiceProvider` scripting tool calls; job endpoints. Firestore and Storage rules. App: `integration_test` against `FakeLiveServer`. Contract tests: both sides validate every fixture.        | By hand: `make test-int` (needs `make emulators`), `make test-rules`. Not in CI |
| **Acceptance (5%)**          | PRD §8 journeys: scripted live-audio smoke runs against the deployed service (`evals/audio`), text-mode intent evals with a pass threshold, and the manual demo script checklist.                                                                                              | Before each demo build, `make evals-live` (evals/README.md) |

**Agreed seams.** These are pre-agreed for `/tdd`; test at them without asking again:

- `domain/*` public functions
- each tool handler (`agents/*/tools.py`), called through the tool registry
- `store/` repositories (emulator)
- `gateway` WebSocket with `FakeVoiceProvider`
- `VoiceProvider` contract tests (real model, opt-in marker `live`)
- app: card widgets, LiveSession, repositories, router deep links

**Rules:**

- Tests go through the public interface of a seam.
- Expected values come from an independent source (PRD examples, worked literals), never recomputed the way the code does it.
- Fake at the seams (`FakeVoiceProvider`, Firestore emulator, `FakeLiveServer`), never inside our own modules.
- Unit tests make no network calls. Tests that need the real model carry the `live` marker and are skipped by default.
- Coverage targets: `domain/` ≥ 95% lines, server overall ≥ 80%. Reach them through behaviour tests.

## Workflow (skills from github.com/mattpocock/skills)

- **Starting a ticket:** `/implement .scratch/<feature>/issues/NN-*.md`. It drives `tdd` at the seams above and ends with `code-review`.
- **Ticket unclear or a design question:** `/grill-with-docs` before code. Resolved terms go to `GLOSSARY.md`, real trade-offs to `docs/adr/`.
- **Hard bug or a regression:** the `diagnosing-bugs` skill: get a red reproduction first.
- **Before opening a PR:** `/code-review main`. "Standards" means this file and the nested `CLAUDE.md`s. Write the PR body with the `pr` skill.
- **Every few days:** `/improve-codebase-architecture`.

## Working in parallel

- One ticket, one git worktree, one branch `t/NN-slug`, one PR.
- Change only the paths the ticket owns (its `Owns:` line). If you need something outside them, add a note under the ticket's `## Comments` and stop at that point.
- Shared registries (tool registry, router, card registry, `Makefile` targets) take one-line additions.
- Conflicts: for lock files take `main`'s version, then `uv lock` or `flutter pub get`. ARB keys go at the end with a feature prefix; keep both sides and run `flutter gen-l10n`.
- **`infra/`:** Yashu only, except the rules and index files. **`protocol/`:** a change updates the schema, the fixtures and both sides in one PR, and needs both Yashu and Rishi.
- A new setting in `settings.py` needs a default that works for the demo; if Cloud Run needs another value, say so in the PR.
- PR CI does not build the APK; reviewers run `flutter build apk --debug --flavor dev` locally.
- Commits: `NN: imperative summary (PRD-IDs)`, e.g. `13: confirm gate for money drafts (H-2, H-3)`.
- **Done** means:
  - every acceptance criterion is checked;
  - `make test` is green;
  - the ticket's `Status:` is `done`, with a two-line `## Comments` note on what changed and anything left;
  - the PR is open.

## Commands

`make help` lists everything. The usual ones are `make test`, `make lint`, `make test-int`, `make dev`, `make evals` and `make deploy`. `make reset-demo` is still a stub; reset the demo farmer with `POST /admin/demo/reset` and the `X-Admin-Token` header (HLD §19).

## Agent skills

### Issue tracker

Tickets are local markdown files under `.scratch/<feature>/issues/`. See `docs/agents/issue-tracker.md`.

### Triage labels

The five default roles (`needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`), plus `done`. See `docs/agents/triage-labels.md`.

### Domain docs

Single context: `GLOSSARY.md` at the root plus `docs/adr/`. See `docs/agents/domain.md`.
