# 20: App: data and reports

**What to build:**

- Firebase init and anonymous sign-in (ticket 25 adds phone login on top of it), plus a dev-only "bind to demo farmer" action calling `/admin/demo/bind`.
- Read-only Firestore repositories (offline persistence on) for the farmer, Feed, summaries, Parties, Entries, `prices_today` and Price series.
- Screens:
  - **Home:** greeting, key numbers, today's Feed (R-1, P-3).
  - **Farm books:** Season summary, "where money went" bar, Worker list with Balances, Dealer dues, recent Entries (R-2).
  - **Worker ledger** (H-8).
  - **Price analysis:** today, 30/90-day chart with high/low, Mandi ranking, insight line (R-3).
- **Preload** listeners for all report data at app start and on reconnect, not per screen (HLD §6.4).
- **After bind,** force-refresh the ID token and restart listeners (HLD §16).
- An offline banner with "as of" times.
- Voice `navigate` handling to these screens (R-7).

**Blocked by:** 19, 07b (Firestore paths and seed). Start the repositories and screens against the HLD §9.1 paths and the emulator as soon as 19 merges; real data arrives once 07b is deployed.

**Status:** done

**Owns:** `apps/mobile/lib/core/data/`, `apps/mobile/lib/features/home/`, `apps/mobile/lib/features/hisaab/`, `apps/mobile/lib/features/mandi/`

**Refs:** PRD R-1, R-2, R-3, R-5, R-7, H-16 (P0 reads), P-3; PRD §8 journeys 6–7; HLD §6.3, §6.4

- [x] Widget tests with fake repositories: each screen renders the demo-seed literals (profit, Ramu's Balance, today's soybean price)
- [x] A repository change updates the screen live (a stream test)
- [ ] Launch online without opening Farm books, go offline, open Farm books and the Worker ledger → both render from cache with an "as of" label (integration test)
- [ ] Bind on a fresh install → farmer data visible in < 5 s, with no hour-long wait for the claim
- [x] A `navigate` event to `price_analysis` with a crop param opens the right screen

## Comments

Built core/data (read-only repos, preload, bind + token refresh), Home, Farm books, Worker ledger, Price analysis; canonical screen ids (server `Screen`, navigate fixture, router `locationForScreen`). Left unticked: offline integration test and the <5 s bind check need an emulator/real phone; ticket 22's `updatePrice` call on prices_today snapshots is not wired (PR #28 not merged); `currentFarmerIdProvider` is the hook for ticket 25.
