# 06: Price analytics and briefing text

**What to build:** pure functions over a Price series:

- today's price with change vs the previous *reported* date;
- 7/30/90-day direction, % change, and high/low with dates;
- ranking of the Farmer's Mandis, with the gap from the best;
- Stale price detection;
- the Sale check (rate vs that day's Modal price);
- the Hindi insight line ("सोयाबीन 2 हफ़्ते में 6% ऊपर, आज इंदौर देवास से ₹120 ज़्यादा").

Also the Briefing text renderer: facts + locale → template from `sarathi/i18n/<locale>/briefing.yaml` (`hi` and `en`), no model involved (HLD AD-10). It should handle missing parts gracefully (no dues, Stale price, no follow-ups).

**Blocked by:** 01

**Status:** done

**Owns:** `server/sarathi/domain/prices.py`, `server/sarathi/domain/briefing.py`, `server/sarathi/i18n/*/briefing.yaml`, their tests

**Refs:** PRD M-1, M-2, M-3, M-6, M-9, H-21, P-1; HLD §10.2, §13

- [x] Golden series fixtures (hand-written, with gaps and missing days) → expected % change, high/low and direction literals
- [x] Ranking ties are stable; Stale price returns the last known date
- [x] Insight and Briefing strings match approved literals for 3 scenarios each, in both `hi` and `en`, including "कल का भाव" when the data is from yesterday
- [x] Phrasing gives information only, never "sell now" (M-9), and a test asserts no banned phrases

## Comments

Built `domain/prices.py` (same-day-only ranking per M-6, trend needs a baseline near the window start, duplicate day rows merged, whole % rounded once) and `domain/briefing.py` (templates passed in, money via `money.format_inr`, ties never called "highest"); hi/en `briefing.yaml`.
Outside Owns at review's request: `sarathi/i18n/__init__.py` (loader) and `yaml` in the `domain is pure` contract; left: fold `gateway/strings.py` into that loader, and a Malwa Hindi read of `hi/briefing.yaml`.
