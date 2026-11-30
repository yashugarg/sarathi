---
status: accepted
---

# All compute, AI and data in us-central1, Firestore included

Gemini Live on Vertex has no India region, so the server runs in us-central1 next to it. Firestore goes in us-central1 too: each Tool call makes several Firestore reads, and a cross-continent store would add ~250 ms per read to every voice turn (PRD NF-3). Firestore's location can't be changed after creation; moving it later means a new database plus a migration script. Processing outside India is acceptable for the pilot with disclosure (PRD Q-RESIDENCY), and is to be revisited before the DPDP obligations apply (~May 2027).

**Status:** accepted 30 Nov 2026; the database was created in us-central1 by `infra/terraform/firestore.tf`.
