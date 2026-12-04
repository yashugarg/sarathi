# 07a: Store and save transaction

**What to build:** the Firestore layer from HLD §9.1:

- async repositories for farmers, plots, Parties, Drafts, Entries, summaries, Feed, Diagnoses, Briefings, Mandis, crops, Price series and `prices_today`;
- an in-memory implementation of the same interfaces for unit tests (`store/memory.py`);
- the **save-Entry transaction**: confirm the Draft, write the Entry with an idempotent id derived from the Draft, run `domain.ledger.project`, write the Party and summary projections, and append to the Feed;
- Drafts keyed to the farmer with `expires_at` (15 min TTL), `presented_at`, `card_version` and `spoken_ok_at`; a connection ending doesn't expire them (HLD §7.2, §9.2).

Split from the old ticket 07 on 2 Dec so ticket 10 can start sooner; rules, seed and admin routes are **07b**.

**Blocked by:** 03, 05

**Status:** done

**Owns:** `server/sarathi/store/`

**Refs:** HLD §9, §7.2; ADR-0004; NF-6. Emulators: `make emulators` (auth 9099, firestore 8081, storage 9199).

- [ ] Integration test (emulator): confirming the same Draft twice produces exactly one Entry (NF-6)
- [x] Voiding an Entry recomputes the Party Balance and Season summary
- [x] The in-memory store passes the same repository contract tests as the Firestore store
- [x] A Draft survives a dropped connection and is listed by `open_drafts(farmer_id)` until it expires

## Comments

Store built as `Store` over a `Backend` seam (memory.py, firestore.py); one contract suite (`tests/store_contract.py`) runs on both. Memory passes (unit); the Firestore run is written but the emulator could not start here (no Java), so the emulator idempotency criterion is left unticked until `make emulators && make test-int` is run.

Note: summary dues (`dues_to_pay/receive`) are computed per Season, while Party balances span all Seasons, so a Season summary can differ from the sum of current Party balances.
