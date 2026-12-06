.DEFAULT_GOAL := help
SERVER := server

help: ## List targets
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "} {printf "  %-12s %s\n", $$1, $$2}'

dev: ## Run sarathi-api locally with reload on :8080
	cd $(SERVER) && uv run uvicorn sarathi.main:app --reload --host 127.0.0.1 --port 8080

test: ## Unit tests with coverage
	cd $(SERVER) && uv run pytest tests/unit --cov

test-int: ## Integration tests (needs `make emulators`)
	cd $(SERVER) && uv run pytest tests/integration; rc=$$?; [ $$rc -eq 5 ] && exit 0 || exit $$rc

lint: ## ruff check, ruff format --check, import-linter
	cd $(SERVER) && uv run ruff check . && uv run ruff format --check . && uv run lint-imports

test-rules: ## Firestore and Storage rules tests (starts emulators)
	mkdir -p infra/rules-tests/.copy && cp infra/firestore.rules infra/storage.rules infra/rules-tests/.copy/
	cd infra/rules-tests && firebase emulators:exec --only firestore,storage --project sarathi-rules-test "npm test"

emulators: ## Start Auth, Firestore and Storage emulators
	firebase emulators:start --only auth,firestore,storage --project sarathi-516213

deploy: ## Build server/ and deploy it to Cloud Run (infra/deploy.sh)
	infra/deploy.sh

mandi-snapshot-load: ## Load seed/mandi_snapshot into Firestore (demo fallback)
	cd $(SERVER) && uv run python -m sarathi.jobs.mandi_cli load-snapshot

mandi-backfill: ## Backfill 90 days of real mandi prices (needs GCP creds + DATAGOV_API_KEY)
	cd $(SERVER) && uv run python -m sarathi.jobs.mandi_cli backfill --days 90

mandi-snapshot-refresh: ## Freeze stored prices into seed/mandi_snapshot
	cd $(SERVER) && uv run python -m sarathi.jobs.mandi_cli refresh-snapshot

evals: ## Eval scorer tests, then text + audio evals (each says what it skipped without credentials)
	cd $(SERVER) && uv run pytest ../evals/tests -q -p no:cacheprovider --rootdir=../evals -c pyproject.toml
	cd $(SERVER) && uv run python ../evals/run_text_evals.py $(EVALS_ARGS)
	cd $(SERVER) && uv run python ../evals/run_audio_smoke.py $(EVALS_ARGS)

evals-live: ## Release gate: real-model text evals + audio smoke; fails when anything is skipped
	$(MAKE) evals EVALS_ARGS="--require --live"

reset-demo: ## Reset the demo farmer on the deployed service (needs SERVICE_URL, ADMIN_TOKEN)
	@test -n "$$SERVICE_URL" || { echo "SERVICE_URL is not set (terraform -chdir=infra/terraform output -raw service_url)"; exit 1; }
	@test -n "$$ADMIN_TOKEN" || { echo "ADMIN_TOKEN is not set (gcloud secrets versions access latest --secret admin-token)"; exit 1; }
	curl -fsS -X POST -H "X-Admin-Token: $$ADMIN_TOKEN" "$$SERVICE_URL/admin/demo/reset"; echo

.PHONY: mandi-snapshot-load mandi-backfill mandi-snapshot-refresh test-rules help dev test test-int lint emulators deploy evals evals-live reset-demo
