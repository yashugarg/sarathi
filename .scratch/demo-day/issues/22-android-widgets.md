# 22: Android widgets

**What to build:** two home-screen widgets via `home_widget` and Kotlin `AppWidgetProvider`s (RemoteViews):

- **Bolo mic:** one large button that opens `sarathi://talk`. The app goes straight to listening (HLD §15.3).
- **Mandi price:** main crop, best Mandi Modal price, ▲/▼ vs the previous day, and the "as of" date. It is updated by the app whenever `prices_today` changes, and by the FCM `prices_updated` background handler.

Both work in light and dark mode, at Hindi text sizes, and on the demo phones' launcher. The Dart side sits behind `platform/widgets/` with a fake.

**Blocked by:** 18, 20

**Status:** done

**Owns:** `apps/mobile/lib/platform/widgets/`, `apps/mobile/android/app/src/main/kotlin/**/widgets/`, widget XML and layouts

**Refs:** PRD W-1, W-2; HLD §14

- [ ] Widget tap on a cold-started app reaches listening in ≤ 2 s on the demo phone (measured, in Comments)
- [ ] The price widget updates within 1 minute of a `prices_updated` push with the app in the background
- [x] Dart unit test: the bridge writes the expected keys and values for a `prices_today` fixture
- [ ] Screenshots of both widgets in light and dark mode attached in Comments

## Comments

Built both widgets (Kotlin providers, light/dark layouts, values/ + values-hi/ strings), `platform/widgets/` interface + fake + `home_widget` bridge; dev APK builds. Unticked: cold-start timing, push-update latency and screenshots need a real phone. Ticket 20 must call `ref.read(homeWidgetsProvider).updatePrice(PriceWidgetData.fromPriceToday(card, lang))` on each `prices_today` snapshot and in the FCM `prices_updated` handler (TODO(20) left in `home_widgets_provider.dart`).
