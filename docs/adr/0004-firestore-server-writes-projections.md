# Firestore with server-only writes and recomputed projections

Firestore is the store of record. Clients read their own farmer tree through listeners (giving live reports and offline reads), and security rules deny all client writes. Every write goes through server Tools and REST. Money is stored as integer paise. Balances and Season summaries are projections, recomputed from all of the Farmer's Entries by pure `domain/` functions inside the same transaction that saves an Entry, never maintained as incremental counters. At demo and pilot scale a full recompute costs milliseconds and can't drift. Undo and edit become trivial.

**Consequences:** if entry volume per farmer grows large, move to incremental projections with a periodic rebuild, keeping the same pure functions.
