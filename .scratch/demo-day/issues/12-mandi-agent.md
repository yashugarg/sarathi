# 12: Mandi agent

**What to build:** the Mandi agent package:

- Tools `get_prices_today`, `get_price_trend` and `compare_mandis`, with Cards `price_today`, `price_trend` and `mandi_compare`, built on `domain/prices.py` and the store;
- the agent's prompt section, with Hindi examples;
- `summary_today()`, used by the Roundup.

This is the first full vertical slice: a spoken price question → a Card on the phone.

**Blocked by:** 10. Tool tests use the in-memory store with hand-written Price series; the live smoke criterion also needs 11 (data in Firestore).

**Status:** ready-for-agent

**Owns:** `server/sarathi/agents/mandi/`

**Refs:** PRD M-1, M-2, M-3, M-6, M-9, R-3; HLD §7.4, §10.2, §15.2

- [ ] Tool tests via the registry with the in-memory store: today, trend (7/30/90), ranking and a Stale price day all produce the expected Card payload literals and `speak`
- [ ] `FakeVoiceProvider` e2e: "आज सोयाबीन का भाव क्या है?" scripted Tool call → `price_today` + `mandi_compare` Cards
- [ ] Live smoke (`-m live`): the same question spoken via `live_cli.py` triggers `get_prices_today` and the reply's numbers match the Card
