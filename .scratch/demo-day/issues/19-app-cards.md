# 19: App: cards

**What to build:** a Card renderer registry (card_type → widget) and one widget per P0 Card type in HLD §8.3, rendered from `protocol/fixtures`:

- `entry_confirm` with confirm, cancel and edit, and in-place update via `replaces`;
- `entry_saved` with a 10 s undo bar;
- `clarify` with tappable options;
- price, balance, summary, diagnosis, remedy, escalate (tap-to-call KCC), roundup, briefing and notice.

Also `core/format/` (₹ `en_IN` grouping, Hindi dates, "as of" labels) and the ARB keys for every Card label in `hi` and `en`. Payloads carry values only, and labels come from ARB. Every Card has a "सुनाओ" button that sends `ui.speak`.

**Blocked by:** 03

**Status:** done

**Owns:** `apps/mobile/lib/features/cards/`, `apps/mobile/lib/core/format/`, `apps/mobile/lib/app/l10n/`

**Refs:** PRD V-3, H-2, H-3, R-5, C-5, NF-22, NF-23, NF-24; HLD §8.3

- [x] Widget test per Card type from its fixture; golden images for `entry_confirm`, `price_today` and `diagnosis`
- [x] Confirm and undo taps emit the right `ui.action` messages (fake channel)
- [x] The undo bar disappears after 10 s; the undo tap within the window emits `undo`
- [x] Each Card renders in both `hi` and `en` from the same fixture (widget test per locale)
- [x] ₹1,85,000 formatting and Hindi date formatting tested with literals

## Comments

Built `buildCard(CardMessage, CardActions)` + `applyCard` (replaces) in `features/cards/`, `core/format/format.dart`, ARB keys `card*` in hi/en; added `url_launcher` for tap-to-call. 113 app tests green.
Left: goldens use the test (Ahem) font so they are blocky; Android `<queries>` for `tel:` not touched; Orb (18) must supply `CardActions(send: ...)`.
