# server/ — sarathi-api

Python 3.12 · FastAPI · `google-genai` Live API · Firestore · Cloud Run. One deployable (ADR-0001). Layout and responsibilities are in `docs/HLD.md` §5 and §7.

## Layers and imports

CI enforces these rules (`import-linter` contracts in `pyproject.toml`, plus one test):

- `domain/` is pure: standard library and `pydantic` only, with no I/O, clock or network.
- `agents/` may import `domain/`, `store/` and `integrations/`, but not `voice/`.
- Only `voice/` (Gemini Live) and `integrations/` (the diagnosis call) import `google.genai` or `google.adk`. import-linter reduces external packages to their root (`google`), and `store/` uses `google.cloud`, so `tests/unit/voice/test_adk_live.py` scans the source for this rule instead. To swap the model, rewrite `voice/` (NF-15).
- `gateway/` speaks the `protocol/` contract and imports nothing from `google`.

## Tool contract

Every tool handler:

- takes validated pydantic args;
- gets `ToolContext` (farmer_id, session_id, locale, now, store, gate) injected;
- returns `ToolResult(for_model: dict, card: Card | None)`.

`for_model` always carries `speak`, a Hindi sentence that gives numbers in words and digits. Cards are built from computed values only (HLD AD-8, §7.4).

Register a tool with one `ToolDef(...)` line in its agent's `AGENT = Agent(...)` (in the package's `__init__.py` or `tools.py`), and an agent with one line in `coordinator/agents.py`. Each agent package holds its tools, `prompt.<locale>.md` files and, where it builds several cards, `cards.py`. `agents/stub/` is the smallest example.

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

## Notes

- The health route is `GET /health`. Cloud Run's front end swallows paths ending in `z`.
- Each field in `settings.py` maps to an upper-case env var with the same name (`LIVE_MODEL`, `SERVICE_URL`, …); HLD §17 lists them. Cloud Run sets plain values from `app_env` in `infra/terraform/terraform.tfvars`, and `run.tf` adds a few. A new setting needs a default that works for the demo, or a matching tfvars entry.
- `voice/adk_live.py` keeps its name, but it uses the `google-genai` Live API directly, not ADK: the coordinator runs Tools itself.
- `STORE_BACKEND=memory` runs the server with no Firestore; `VOICE_PROVIDER=none` disables the Live provider (sessions get a recoverable error). The Firestore client is created lazily, so `/health` works without credentials.

## Local runs

- Copy `.env.example` (repo root) to `server/.env.local`. `make emulators`, then `make dev` serves on `:8080`.
- `tools/live_cli.py` talks to the Live provider directly. Run from `server/`:
  - Vertex: `GOOGLE_GENAI_USE_VERTEXAI=TRUE uv run python tools/live_cli.py --text "नमस्ते, समय बताओ"` (or `--wav file.wav`; the mic needs `uv run --with sounddevice`).
  - AI Studio, synthetic data only: `GOOGLE_GENAI_USE_VERTEXAI=FALSE GOOGLE_API_KEY=<key> uv run python tools/live_cli.py --text "..."`.
  - Through our WebSocket: `--ws <URL> --token <ID_TOKEN>` (or `SARATHI_ID_TOKEN`) drives `/v1/live` over the protocol. `evals/README.md` explains how to get a test-farmer token.
- Real-model contract test: `uv run pytest -m live tests/unit/voice`.
- Mandi CLI: `uv run python -m sarathi.jobs.mandi_cli backfill|load-snapshot|refresh-snapshot` (or the `make mandi-*` targets). It may need `GRPC_DNS_RESOLVER=native` locally.
