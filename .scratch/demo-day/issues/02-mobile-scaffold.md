# 02: Mobile scaffold

**What to build:** a Flutter app in `apps/mobile/` (`flutter create --org in.sarathi --project-name sarathi --platforms android,ios .`; keep the existing `CLAUDE.md`). Add `dev` and `demo` flavours with different API base URLs, Riverpod, go_router with routes for Home, Orb overlay, Farm books, Price analysis, Diagnosis and Briefing (placeholder screens), l10n via `gen_l10n` with `app_hi.arb` (default) and `app_en.arb`, a locale provider (farmer profile → device fallback) and bundled Noto Sans + Noto Sans Devanagari, the theme (large type, high contrast), and the `lib/` layout from HLD §5. Wire `flutter analyze`, `flutter test` and a debug APK build into CI.

**Blocked by:** None (needs Part A8: Flutter installed)

**Status:** in-progress

**Owns:** `apps/mobile/` skeleton, the mobile job in `.github/workflows/`

**Refs:** HLD §6; NF-17, NF-22, NF-24

- [ ] `flutter run --flavor dev` shows the Home placeholder in Hindi on an emulator
- [x] Deep link `sarathi://talk` routes to the Orb placeholder (widget test on the router)
- [x] Switching the locale provider to `en` re-renders Home in English (widget test); no hard-coded user-facing strings (a lint or test checks it)
- [x] `flutter analyze` clean; `flutter test` green; CI builds a debug APK artefact
- [x] `lib/platform/` exists with one example interface + fake, showing the pattern

## Comments

Scaffold done (applicationId/namespace `in.sarathi.app`, flavours dev/demo, router, l10n hi/en, Noto fonts, tests, `.github/workflows/mobile.yml`); analyze, tests and `flutter build apk --debug --flavor dev` verified locally; CI workflow itself not yet run.
Left: `flutter run --flavor dev` on an emulator not verified (none running); device locale `en` resolves to English per HLD §6.5, so Hindi shows by default only on `hi` or unsupported device locales; demo API URL is a PLACEHOLDER in `lib/app/flavor.dart`.
