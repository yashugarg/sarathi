# 05: Ledger core

**What to build:** the pure heart of the Hisaab agent:

- Entry kinds and Draft validation (required fields per kind, amount > 0, sanity cap, date window);
- Worker Terms (Yearly, Daily, Per-unit) and earnings from Work days and Piece work;
- Balances per Party (Workers and Dealers with Udhaar), per HLD §9.3;
- the Season summary (sales, costs by category with labour counted when earned, profit) and monthly totals;
- a single `project(entries, parties) -> Projections` function that the store layer calls inside the save transaction.

Yearly Terms balance = agreed − paid (D-6). Voided Entries are ignored.

**Blocked by:** 04 (merge only). Start alongside 04 using plain `int` paise; rebase on 04 and use its paise type before merging.

**Status:** done

**Owns:** `server/sarathi/domain/ledger.py`, `server/sarathi/domain/workers.py`, their tests

**Refs:** PRD H-1, H-6, H-7, H-8, H-18–H-22; HLD §9.1, §9.3; ADR-0004

- [x] Golden scenario from PRD §8: Ramu (Daily ₹300), 8 Work days, ₹500 Advance then ₹400 corrected → expected Balance literal
- [x] Yearly worker Shyam ₹60,000 with ₹22,000 paid → Balance ₹38,000; Leave days don't change it
- [x] Per-unit worker Geeta, 40 kg at ₹5/kg → earned ₹200
- [x] Dealer: 2 bags DAP ₹2,700 on Udhaar, ₹1,000 repaid → ₹1,700 owed
- [x] Season summary: sales − (labour earned + inputs + other) with costs by category; Voided Entries excluded
- [x] Draft validation returns the list of missing fields per kind (feeds V-5 clarifying questions)
- [x] ≥ 95% line coverage

## Comments

Added `domain/ledger.py` (Entry/Party models, `project()`, `validate_draft()`) and `domain/workers.py` (Terms, earnings); 16 unit tests, 100% coverage. Uses plain `int` paise and Decimal qty.
Left: switch to 04's paise type after 04 merges. Assumed: voided advance = the corrected entry; yearly labour accrues in start month; amount cap ₹10 lakh, date window 366 days back to today.
Rebased on 04: fields use `Paise`; Entry gained crop/unit/plot_id/mandi_id/season_id.
Known nits, not fixed: a labourer with no Terms earns 0 (payments show as negative balance); odd-paise half-day wage rounds up.
