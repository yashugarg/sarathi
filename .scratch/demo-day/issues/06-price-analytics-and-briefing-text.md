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

Built `domain/prices.py` (price_today, trend 7/30/90, rank_mandis, check_sale, insight_facts) and `domain/briefing.py` (render_insight, render_briefing, load_templates) with `hi`/`en` `briefing.yaml`. 50 unit tests, 100% coverage on both modules; lint, import-linter and `make test` green.

Decisions for a human to check:
- Prices are integer paise per quintal. A move under 1% reads as `flat` (M-2 gives no threshold). Spoken % is the one-decimal value rounded to a whole number.
- `check_sale` returns None when the mandi has no report on that exact day (no nearby-day fallback). HLD sketched a (crop, mandi, date) signature; the pure version takes the series.
- `briefing.load_templates` reads the packaged YAML via importlib.resources, so `domain/` depends on PyYAML (added to pyproject). Callers pass names already localised (crop, mandi, party, plot); the briefing reads at most 2 dues and 2 follow-ups.
- Ranking mixes dates if mandis last reported on different days; the briefing headlines the best price with its own date.
- Hindi phrasing (e.g. "रामू को ₹2,400 देना बाक़ी है", "कल का भाव: ...") is mine and needs a native-speaker pass.

Review fixes (PR #1): only mandis at the latest reported date are ranked and compared (M-6), staler ones follow with `gap_paise=None`; templates are loaded by `sarathi.i18n.load_templates` and passed into the renderers, and `yaml` is now forbidden in `domain/`. `PricePoint` allows `min_paise == 0`.
