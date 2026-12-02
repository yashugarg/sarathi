# server/ — sarathi-api

Python 3.12 · FastAPI · Google ADK (live) · Firestore · Cloud Run. One deployable (ADR-0001). Layout and responsibilities are in `docs/HLD.md` §5 and §7.

## Layers and imports

`import-linter` enforces these rules in CI:

- `domain/` is pure: standard library and `pydantic` only, with no I/O, clock or network.
- `agents/` may import `domain/`, `store/` and `integrations/`, but not `voice/`.
- `voice/` is the only package that imports ADK live or `google.genai` live types. To swap the model, rewrite `voice/` (NF-15).
- `gateway/` speaks the `protocol/` contract and knows nothing about Gemini.

## Tool contract

Every tool handler:

- takes validated pydantic args;
- gets `ToolContext` (farmer_id, session, today, store) injected;
- returns `ToolResult(for_model: dict, card: Card | None)`.

`for_model` always carries `speak`, a Hindi sentence that gives numbers in words and digits. Cards are built from computed values only (HLD AD-8, §7.4).

Register a tool with one line in its agent's `tools.py`. Each agent package holds `tools.py`, `prompt.md` and `cards.py`.

## Conventions

- Use `uv` for everything: `uv run pytest`, `uv run ruff check`, `uv add <pkg>`.
- Settings come from env vars through one `settings.py` (pydantic-settings). Secrets come from Secret Manager env refs on Cloud Run and from `.env.local` (gitignored) locally.
- Use async I/O throughout. Firestore uses the async client. Transactions live in `store/` only.
- Logging is structured JSON, keyed by `session_id`, hashed farmer id, `tool` and `latency_ms`. Audio bytes and secrets are never logged.
- Prompt text lives in `agents/*/prompt.<locale>.md` and `coordinator/persona.<locale>.md`. Spoken templates (`speak`, Briefing, errors) live in `sarathi/i18n/<locale>/*.yaml`. Python assembles and selects them by Session locale; it doesn't contain them. Feed items and Cards store structured values, never rendered sentences.
- Fakes live next to their interface: `voice/fake.py` (`FakeVoiceProvider`), `store/memory.py` (in-memory repos for unit tests).

## Tests

- `tests/unit/` mirrors the package tree.
- `tests/integration/` needs `make emulators`.
- Mark real-model tests with `@pytest.mark.live`; they are skipped unless `-m live` is passed.
- Golden ledger cases use literals taken from PRD examples (e.g. Ramu ₹500 peshgi → balance), never recomputed.

## Scaffold notes

- The health route is `GET /health`. Cloud Run's front end swallows paths ending in `z`.
- Each field in `settings.py` maps to an upper-case env var with the same name (`LIVE_MODEL`, `SERVICE_URL`, …). Cloud Run sets these from `infra/terraform/terraform.tfvars`, so a new setting needs a matching entry there.
- import-linter reduces external packages to their root (`google`), so "only `voice/` imports `google.adk`/`google.genai`" can't be a contract while `store/` uses `google.cloud`. Treat it as a review rule. Tighten it with a `forbidden` contract on `google.adk` once `voice/` lands.
