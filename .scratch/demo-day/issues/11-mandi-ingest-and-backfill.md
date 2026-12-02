# 11: Mandi ingest and backfill

**What to build:**

- A data.gov.in Agmarknet client: MP, soybean, wheat and chana, our Mandi list in `content/mandis_mp.yaml`. Map commodity, variety and market names to ids, and validate rows (min ≤ modal ≤ max, > 0).
- `POST /internal/jobs/mandi-ingest`, which upserts Price series and rebuilds `prices_today`, and `POST /internal/jobs/mandi-backfill?days=90`. Both are OIDC-protected and idempotent.
- `MANDI_SOURCE=snapshot` mode, which serves `seed/mandi_snapshot/`, plus a script that refreshes the snapshot from real backfilled data.

Variety rule from HLD §11: a preferred variety order per crop in `mandis_mp.yaml`, each series pinned to one variety, other varieties stored but unused, and no silent substitution. Check the real variety names in recorded responses first.

First, settle where 90 days of history comes from (HLD §11; Part A7). If there's no API, import the Agmarknet CSV export.

**Blocked by:** 06, 07a. The real-project backfill criterion needs GCP credentials and the data.gov.in key (Yashu).

**Status:** ready-for-agent

**Owns:** `server/sarathi/integrations/agmarknet.py`, `server/sarathi/jobs/mandi_ingest.py`, `server/sarathi/jobs/backfill.py`, `server/sarathi/content/mandis_mp.yaml`, `seed/mandi_snapshot/`

**Refs:** PRD M-1, M-6, M-7, M-8; HLD §11

- [ ] Unit tests on recorded API responses (fixtures), with no network: mapping, validation and dedupe by date
- [ ] Integration test (emulator): running ingest twice gives the same documents
- [ ] Backfill has loaded ≥ 60 of the last 90 days for 5 Mandis × 3 crops in the real project; gaps are listed in Comments
- [ ] A mixed-variety fixture (Lokwan + Sharbati on the same day) → the series uses only the pinned variety; the missing pinned variety → Stale price, not a substitute
- [ ] Snapshot mode passes the same tool-level tests as live mode
- [ ] Comments record the history source and how fresh the data is (same day or next day)
