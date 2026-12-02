# 07: Store, rules and demo seed

**What to build:** the Firestore layer from HLD §9.1:

- async repositories for farmers, plots, Parties, Drafts, Entries, summaries, Feed, Diagnoses, Briefings, Mandis, crops, Price series and `prices_today`;
- an in-memory implementation of the same interfaces for unit tests;
- the **save-Entry transaction**: confirm the Draft, write the Entry with an idempotent id derived from the Draft, run `domain.ledger.project`, write the Party and summary projections, and append to the Feed.

Also:

- Firestore and Storage security rules, plus rules tests in the emulator;
- the composite indexes, plus a `fieldOverrides` TTL on `drafts.expires_at` (Terraform doesn't manage indexes or TTL);
- the demo farmer seed (`seed/demo_farmer.yaml`): Ramesh ji, 2 Plots, Ramu (Daily), Shyam (Yearly ₹60,000), Geeta (Per-unit), one Dealer with Udhaar, ~4 weeks of Entries, a completed Kharif 2026 soybean Sale (D-5), and one open crop follow-up;
- Drafts keyed to the farmer with `expires_at` (15 min TTL), `presented_at`, `card_version` and `spoken_ok_at`; a connection ending doesn't expire them (HLD §7.2, §9.2);
- the loader, with `POST /admin/demo/reset` and `POST /admin/demo/bind` (admin token, which sets the `farmer_id` custom claim);
- the auth dependencies for `/internal/*` (verify the Google OIDC token: audience = service URL, email = the `scheduler-invoker` service account) and `/admin/*` (constant-time token compare) (HLD §16).

**Blocked by:** 03, 05

**Status:** ready-for-agent

**Owns:** `server/sarathi/store/`, `server/sarathi/admin/`, `seed/demo_farmer.yaml`, `seed/load.py`, `infra/firestore.rules`, `infra/storage.rules`, `infra/firestore.indexes.json`

**Refs:** HLD §9, §16, §19; ADR-0004; NF-6. Root `firebase.json` already points at the three `infra/` files; the emulators run on auth 9099, firestore 8081 and storage 9199 (`make emulators`). The main session deploys rules and indexes with `firebase deploy --only firestore,storage`. `/internal/*` OIDC audience = `settings.service_url` (Cloud Run sets `SERVICE_URL`).

- [ ] Integration test (emulator): confirming the same Draft twice produces exactly one Entry (NF-6)
- [ ] Voiding an Entry recomputes the Party Balance and Season summary
- [ ] Rules tests: a farmer reads only their own tree; any client write is denied; prices are readable by signed-in users
- [ ] `reset` restores the seed exactly (a test compares a projection snapshot to literals); `bind` sets the claim
- [ ] `/internal/*` with no token, a wrong audience or a wrong service account → 401; `/admin/*` with a wrong token → 401 (negative tests)
- [ ] The in-memory store passes the same repository contract tests as the Firestore store
