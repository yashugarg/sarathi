# Sarathi Android app

The Flutter app for Sarathi: Home, the Talk screen, cards, reports, the Briefing player, crop photos and two home-screen widgets. It talks only to sarathi-api (WebSocket `/v1/live` plus a little REST) and reads Firestore through read-only listeners. Rules for working here are in [`CLAUDE.md`](CLAUDE.md); the design is in [`docs/HLD.md`](../../docs/HLD.md) §6.

## Flavours

| Flavour | Server                                              | Use                                  |
| ------- | --------------------------------------------------- | ------------------------------------ |
| `demo`  | Cloud Run (`demoApiBaseUrl` in `lib/app/flavor.dart`) | Phones, rehearsals, judges           |
| `dev`   | `http://localhost:8080` through `adb reverse tcp:8080 tcp:8080` | Against `make dev` on your laptop |

Both use the application id `in.sarathi.app`, which is the one Firebase Android app.

## Build

```
flutter pub get
flutter build apk --debug --flavor demo   # or --flavor dev
```

The APK lands in `build/app/outputs/flutter-apk/app-<flavor>-debug.apk`. CI on `main` uploads `app-dev-debug.apk` as the `sarathi-dev-debug-apk` artefact.

### Release build

```
flutter build apk --release --flavor demo
```

The APK lands in `build/app/outputs/flutter-apk/app-demo-release.apk`. Release signing reads `android/key.properties`, which is gitignored:

```
storeFile=/absolute/path/to/release.jks
storePassword=...
keyAlias=...
keyPassword=...
```

Without `key.properties`, the release build is signed with the debug key, so CI and fresh clones still build. Never commit the keystore or its passwords. The release key's fingerprints are in [`infra/README.md`](../../infra/README.md), runbook step 6.

Phone OTP login needs your debug key's SHA fingerprints in Firebase ([`infra/README.md`](../../infra/README.md), runbook step 6). "Try sample farm" works without them.

## Run

```
flutter run --flavor demo                 # a phone or emulator
adb reverse tcp:8080 tcp:8080 && flutter run --flavor dev   # with `make dev` running
```

## Test

```
flutter analyze
flutter test                              # widget, golden, contract and unit tests
flutter gen-l10n                          # after editing lib/app/l10n/app_*.arb
```

CI runs `flutter analyze` and `flutter test` on every PR that touches `apps/mobile/`.
