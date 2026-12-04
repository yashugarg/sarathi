---
status: accepted
---

# All compute, AI and data in us-central1, Firestore included

Gemini Live on Vertex has no India region, so the server runs in us-central1 next to it. Firestore goes in us-central1 too: each Tool call makes several Firestore reads, and a cross-continent store would add ~250 ms per read to every voice turn (PRD NF-3). Firestore's location can't be changed after creation; moving it later means a new database plus a migration script. Processing outside India is acceptable for the pilot with disclosure (PRD Q-RESIDENCY), and is to be revisited before the DPDP obligations apply (~May 2027).

**Exception (5 Dec 2026):** `gemini-3.8-flash` (`DIAG_MODEL`) is served only from the Vertex `global` location and returns 404 in us-central1, so it is called with `DIAG_LOCATION=global`. Gemini Live (`gemini-3.8-live`) is the opposite: us-central1 only, 404 on `global`. The server and all data stay in us-central1.

**Status:** accepted 30 Nov 2026; the database was created in us-central1 by `infra/terraform/firestore.tf`.
