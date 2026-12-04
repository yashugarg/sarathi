# 04: Money and units

**What to build:** pure helpers every Agent uses for numbers the Farmer hears and sees:

- the paise type;
- ₹ formatting with Indian grouping (₹1,85,000);
- number words per locale for read-back: Hindi ("दो हज़ार चार सौ") and Indian English ("two thousand four hundred", "two lakh");
- a `speak_amount` helper that gives words plus digits;
- parsing of spoken amount phrases already transcribed as digits or words ("ढाई हज़ार", "1.5 लाख");
- bigha↔acre conversion with a per-district factor table for Malwa districts (Indore, Dewas, Ujjain, Shajapur), stored canonically in acres.

**Blocked by:** 01

**Status:** done

**Owns:** `server/sarathi/domain/money.py`, `server/sarathi/domain/units.py`, their tests

**Refs:** PRD H-18, O-8, NF-22, NF-24; HLD §9

- [x] Golden tests with independent literals: 0, 99, 500, 2,400, 1,85,000, 10,00,000 (format and Hindi words)
- [x] Number words tested with literals in both `hi` and `en`; an unsupported locale falls back to `hi`
- [x] Parses "ढाई हज़ार" → 250000 paise, "डेढ़ लाख" → 15000000 paise, "500" → 50000 paise
- [x] Bigha conversion per district from a table; unknown district raises a typed error the caller turns into a question
- [x] 100% line coverage; no I/O; import-linter green

## Comments

Added `domain/money.py` (Paise, format_inr, number_words, speak_amount, parse_amount) and `domain/units.py` (bigha<->acre, UnknownDistrictError); 100% line coverage.
Left: the bigha factors are 0.25 acre placeholders for all four districts and need a real per-district source before Demo Day.
