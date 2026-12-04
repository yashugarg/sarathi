# 11: Mandi ingest and backfill

**What to build:**

- A data.gov.in Agmarknet client: MP, soybean, wheat and chana, our Mandi list in `content/mandis_mp.yaml`. Map commodity, variety and market names to ids, and validate rows (min ≤ modal ≤ max, > 0).
- `POST /internal/jobs/mandi-ingest`, which upserts Price series and rebuilds `prices_today`, and `POST /internal/jobs/mandi-backfill?days=90`. Both are OIDC-protected and idempotent.
- `MANDI_SOURCE=snapshot` mode, which serves `seed/mandi_snapshot/`, plus a script that refreshes the snapshot from real backfilled data.

Variety rule from HLD §11: a preferred variety order per crop in `mandis_mp.yaml`, each series pinned to one variety, other varieties stored but unused, and no silent substitution. Check the real variety names in recorded responses first.

First, settle where 90 days of history comes from (HLD §11; Part A7). If there's no API, import the Agmarknet CSV export.

**Blocked by:** 06, 07a. The real-project backfill criterion needs GCP credentials and the data.gov.in key (Yashu).

**Status:** ready-for-human

**Owns:** `server/sarathi/integrations/agmarknet.py`, `server/sarathi/jobs/mandi_ingest.py`, `server/sarathi/jobs/backfill.py`, `server/sarathi/content/mandis_mp.yaml`, `seed/mandi_snapshot/`

**Refs:** PRD M-1, M-6, M-7, M-8; HLD §11

- [x] Unit tests on recorded API responses (fixtures), with no network: mapping, validation and dedupe by date
- [x] Integration test (emulator): running ingest twice gives the same documents
- [ ] Backfill has loaded ≥ 60 of the last 90 days for 5 Mandis × 3 crops in the real project; gaps are listed in Comments
- [x] A mixed-variety fixture (Lokwan + Sharbati on the same day) → the series uses only the pinned variety; the missing pinned variety → Stale price, not a substitute
- [x] Snapshot mode passes the same tool-level tests as live mode
- [ ] Comments record the history source and how fresh the data is (same day or next day)

## Comments

Built: Agmarknet client + SnapshotSource (`integrations/agmarknet.py`), ingest + OIDC job routes (`jobs/mandi_ingest.py`), backfill via API or CSV import (`jobs/backfill.py`), CLI `jobs/mandi_cli.py`, `content/mandis_mp.yaml`, `make mandi-snapshot-load | mandi-backfill | mandi-snapshot-refresh`. Series keep all varieties in `points`; consumers must read through `pinned_points(series)`.
Open (human): run `make mandi-backfill` with GCP creds and `DATAGOV_API_KEY` in `server/.env.local`; verify the resource id, market/commodity/variety names and whether the API serves history (else `mandi_cli backfill --csv export.csv`); list gaps here; then `make mandi-snapshot-refresh`. `seed/mandi_snapshot/rows.json` is a SYNTHETIC placeholder (ends 3 Dec) until then. The emulator integration test passes against the Firestore emulator. `DATAGOV_API_KEY` and `MANDI_SOURCE` already exist in settings.py; Yashu must add the tfvars/Secret Manager entries (infra untouched). History source and data freshness are unconfirmed.
Follow-up: once PR #14 (ticket 16) lands, `run_ingest` must call `FcmPush.data(farmer_id, {"type": "prices_updated"})` after a successful ingest (not wired yet).
Review fixes: `pinned_points(points, variety)` now lives in `domain/prices.py`; variety spelling is normalised to the config spelling in `parse_rows`; API field keys are normalised (`Modal_x0020_Price`); min 0 accepted. HTTP `mandi-backfill` is capped at `days<=30` (default 30); use `make mandi-backfill` (CLI, 90 days) for the long run.
