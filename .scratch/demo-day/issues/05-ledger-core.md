# 05: Ledger core

**What to build:** the pure heart of the Hisaab agent:

- Entry kinds and Draft validation (required fields per kind, amount > 0, sanity cap, date window);
- Worker Terms (Yearly, Daily, Per-unit) and earnings from Work days and Piece work;
- Balances per Party (Workers and Dealers with Udhaar), per HLD §9.3;
- the Season summary (sales, costs by category with labour counted when earned, profit) and monthly totals;
- a single `project(entries, parties) -> Projections` function that the store layer calls inside the save transaction.

Yearly Terms balance = agreed − paid (D-6). Voided Entries are ignored.

**Blocked by:** 04 (merge only). Start alongside 04 using plain `int` paise; rebase on 04 and use its paise type before merging.

**Status:** ready-for-agent

**Owns:** `server/sarathi/domain/ledger.py`, `server/sarathi/domain/workers.py`, their tests

**Refs:** PRD H-1, H-6, H-7, H-8, H-18–H-22; HLD §9.1, §9.3; ADR-0004

- [ ] Golden scenario from PRD §8: Ramu (Daily ₹300), 8 Work days, ₹500 Advance then ₹400 corrected → expected Balance literal
- [ ] Yearly worker Shyam ₹60,000 with ₹22,000 paid → Balance ₹38,000; Leave days don't change it
- [ ] Per-unit worker Geeta, 40 kg at ₹5/kg → earned ₹200
- [ ] Dealer: 2 bags DAP ₹2,700 on Udhaar, ₹1,000 repaid → ₹1,700 owed
- [ ] Season summary: sales − (labour earned + inputs + other) with costs by category; Voided Entries excluded
- [ ] Draft validation returns the list of missing fields per kind (feeds V-5 clarifying questions)
- [ ] ≥ 95% line coverage
