# 01: Server scaffold and CI

**What to build:** an empty but deployable `sarathi-api`. FastAPI app factory with `GET /health`, settings from env, structured JSON logging, and the package skeleton from HLD §5 (empty modules with `__init__.py`). Toolchain: `uv`, `ruff`, `pytest` (+ `pytest-asyncio`, `pytest-cov`) and `import-linter` with the layer contracts in `server/CLAUDE.md`. A root `Makefile` with `help`, `dev`, `test`, `test-int`, `lint`, `emulators`, `deploy` (stub), `evals` (stub) and `reset-demo` (stub). A `Dockerfile` for Cloud Run. GitHub Actions CI: lint, import-linter and unit tests.

**Blocked by:** None (can start immediately)

**Status:** done

**Owns:** `server/` skeleton, `Makefile`, `.github/workflows/`, `.gitignore`, `.env.example`

**Refs:** HLD §5, §7.1, §17; ADR-0001

- [x] `make dev` serves `/health` → `{"status":"ok"}` locally
- [x] `make test` runs and passes (one health test)
- [x] `import-linter` fails CI if `domain/` imports `google` or `store/` (prove with a deliberately failing local check, then remove it)
- [x] `docker build server/` succeeds and the container serves `/health` on `$PORT`
- [x] CI workflow runs lint + import-linter + unit tests on PRs

## Comments

Scaffold, Makefile, Dockerfile and `server.yml` CI are in; `make lint`, `make test`, `make dev` and the container all serve `/health`. Left: the "only voice imports google.adk/genai" contract is not expressible yet (import-linter squashes external packages to `google`); tighten it when `voice/` lands.
