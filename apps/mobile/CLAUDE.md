# apps/mobile/ — Sarathi Android app

Flutter (stable) · Riverpod · go_router · Firebase. Android first; iOS must stay possible (NF-17). Screen list and packages are in `docs/HLD.md` §6.

## Rules

- **The app displays; it doesn't compute.** Totals, balances and price changes arrive computed, from Firestore projections or card payloads. The app only formats them (`core/format/`).
- **Firestore is read-only from the app.** Every action goes over the WebSocket (`ui.action`) or REST (`core/api/`).
- **Code is feature-first.** Shared pieces live in `lib/core/`; screens live in `lib/features/<feature>/`. A feature imports `core`, never another feature.
- **OS-specific code goes in `lib/platform/`** (widgets, notifications, audio session), behind a Dart interface with a fake for tests.
- **Protocol models in `lib/core/protocol/` mirror `/protocol` schemas.** Update them in the same PR as the schema change.
- **All UI copy lives in ARB files** (`lib/app/l10n/app_hi.arb` and `app_en.arb`, via `gen_l10n`). Use ICU placeholders and plurals and never concatenate strings. Card and Feed labels come from ARB keys; payloads carry values only. Body text is ≥ 16 sp, with an icon beside every label (NF-22). ₹ uses `en_IN` grouping.
- Every screen is usable by voice alone (NF-23), and every critical action also works by touch.

## Tests

- **Widget tests** (most of the suite): render each card type from `/protocol/fixtures`, and test LiveSession transitions with a fake channel.
- **`integration_test/`**: full flows against `FakeLiveServer`, which replays scripted server messages. No real network.
- Run them with `flutter test` and `flutter test integration_test` (emulator).

## Build flavours

- `dev` points at a local server through `adb reverse tcp:8080 tcp:8080`.
- `demo` points at Cloud Run and is distributed through Firebase App Distribution.
