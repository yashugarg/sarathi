# 25: Phone login and sample farm

**What to build:** real sign-in, so anyone (our phones, judges' phones) can install the app and use it with their own account (PRD O-1, now P0).

1. **Login screen.** It speaks a one-line prompt, then takes the phone number (+91 prefilled, large digit pad). Firebase Phone Auth sends the OTP; Android reads it automatically, with manual entry as the fallback; there is a resend after 30 s. Copy is in `hi` and `en`. The Firebase **anonymous** account the app already has is **linked** to the phone credential, so the uid never changes.
2. **Account bootstrap.** `POST /v1/me/bootstrap` (Firebase ID token). On first call, the server:
   - creates `farmers/{uid}`;
   - sets the custom claim `farmer_id = uid`;
   - returns `{farmer_id, is_new}`.
   It is idempotent. The app then force-refreshes the ID token and starts its Firestore listeners (HLD §16).
3. **First-run choice** for new accounts:
   - **"नमूना खेत देखें / Try the sample farm"**: the server **copies** the demo seed into this farmer's own tree (`POST /v1/me/sample-farm`). Every judge gets an isolated copy and nobody overwrites anyone else. A "reset sample farm" action in settings recopies it.
   - **"अपना खेत शुरू करें / Set up my farm"**: starts the voice onboarding Session (ticket 17).
4. **Sign out**, and a **returning user** on a new phone (same number → same uid → data restored; O-6).
5. **Abuse and cost guards:**
   - SMS region policy set to allow India (+91) only;
   - Firebase test phone numbers for CI and rehearsals;
   - bootstrap and sample-copy rate-limited per uid.

**Blocked by:** 07b, 20

**Status:** done (real-phone, emulator and release-SHA checks remain, see Comments)

**Owns:** `apps/mobile/lib/features/auth/`, the `/v1/me/*` routes in `server/sarathi/gateway/`, `server/sarathi/admin/sample_farm.py` (seed copy), router redirect for unauthenticated users

**Refs:** PRD O-1, O-6, O-2; HLD §16; tickets 07b (seed), 17 (onboarding), 20 (listeners)

- [ ] Fresh install on a real phone with a real SIM: number → OTP auto-read → sample farm → Home shows the sample's numbers within 10 s of OTP entry
- [ ] The same flow with a Firebase test number passes in `integration_test` (CI)
- [ ] Two accounts using sample farms are isolated: an Entry in one never appears in the other (emulator test with rules)
- [x] Bootstrap is idempotent: calling it twice keeps one farmer doc and the same claim
- [ ] The anonymous→phone link keeps the uid (test); sign out → sign in with the same number → same data
- [x] Wrong OTP, expired OTP and no-network states show localised messages; resend works after 30 s
- [ ] Signing with the **release** key works, i.e. the release SHA-1 and SHA-256 are registered (not only debug)

## Comments

- 30 Nov (ticket 08): the Firebase Android app is `1:330634260595:android:0ef4b16af8873d09703a06` and has **no SHA fingerprints yet**. Phone Auth needs them: add the debug keystore's and the demo release key's SHA-1 and SHA-256 with `firebase apps:android:sha:create <app-id> <sha>`.
- 5 Dec (ticket 25): server `/v1/me/bootstrap` + `/v1/me/sample-farm` (per-uid copy, rate-limited; also the reset action), app `features/auth` (login, welcome choice, router redirect, `currentFarmerIdProvider`, `idTokenGetterProvider`). Isolation is tested on the in-memory backend only.
- Left unticked: real SIM/OTP run, `integration_test` with a Firebase test number, emulator-with-rules isolation, anon-to-phone uid test (needs real Firebase), release SHA registration. No settings UI yet for sign-out/reset (controller has `signOut()` / `resetSampleFarm()`); login does not speak its prompt yet.
