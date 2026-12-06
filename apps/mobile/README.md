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

## Release

A version tag builds the release-signed `demo` APK and publishes it as a GitHub Release ([`.github/workflows/release.yml`](../../.github/workflows/release.yml)):

```
git tag v0.1.1 && git push origin v0.1.1
```

- The build name is the tag without the `v` and without any `-suffix` (`v0.1.1-demo` builds `0.1.1`); the build number is the workflow run number.
- The asset is `sarathi-<tag>.apk`. The notes carry install steps, the APK SHA-256 and the signing-certificate SHA-256.
- Tags containing `-rc` or `-beta` are pre-releases. Every other release is marked latest, which is what `/releases/latest` points to. Each release also carries the same APK as `sarathi.apk`, so `/releases/latest/download/sarathi.apk` is a stable direct-download link.
- The job fails, without publishing, if a signing secret is missing or the APK's signer is not the release key. It never ships a debug-signed APK, whose SHA isn't registered in Firebase and would break phone OTP.
- CI builds on Java 21. Release lint is off (`checkReleaseBuilds = false`) because AGP's lint crashes on `firebase_core`.
- To rebuild an existing tag, run the workflow by hand (Actions → release → Run workflow) with that tag. It replaces the asset.

One-time secret setup, from the machine that holds the keystore. Nothing is printed:

```
base64 -i ~/.android/sarathi-release.jks | gh secret set ANDROID_KEYSTORE_BASE64 -R yashugarg/sarathi
gh secret set ANDROID_KEYSTORE_PASSWORD -R yashugarg/sarathi < ~/.android/sarathi-release.pass
gh secret set ANDROID_KEY_ALIAS -R yashugarg/sarathi --body sarathi
```

The store and key passwords are the same. Fork PRs never receive these secrets, and the workflow runs only on tags pushed by maintainers (or a manual run by someone with write access).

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
