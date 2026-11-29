# M227 — Bring roavvy-dev up to parity with prod

**Phase:** Dev/Prod environments (M227–M233, ADR-187)
**Depends on:** —
**Parallel:** Wave 1 (parallel with M229, M230)
**Status:** Todo
**Size:** M

---

## Scope

roavvy-dev already has Functions, but **no Firestore database, no registered apps and no extensions**.
- **Firestore:** create the `(default)` database in the same location as prod. Deploy `firestore.rules`, `firestore.indexes.json` and `storage.rules` to dev.
- **Auth:** the same providers as prod (Apple, Google, Facebook, anonymous/email if used). Authorised domains as needed.
- **Extensions:** install `delete-user-data` with the same config.
- **Remote Config:** export the prod template and import it to dev (script `scripts/rc-sync.sh export|import|diff`). Dev keeps `studio_v2_fulfilment_enabled` on for testing.
- **Register apps in Firebase:** iOS `com.roavvy.dev` (Roavvy Dev), Android `com.roavvy.dev`, Web. Download the config files (used by M228).
- **App Check:** register App Attest/DeviceCheck for `com.roavvy.dev`; add debug tokens for simulator/dev phones.
- **Push:** not needed. The app uses no remote push, and prod has no Push capability.
- **Seed data:** `scripts/seed-dev.ts` creates test users with synthetic visits/trips. **Never copy prod user data.**
- **Owner (Apple Developer):** register the bundle ID `com.roavvy.dev` with Sign in with Apple, App Attest and Push, plus a Sign in with Apple service ID for dev. (The App Store Connect tool can create the bundle ID once you approve.)

## Definition of done

- [ ] A dev build can sign in, scan, sync to Firestore and call functions on roavvy-dev only.

## Progress

- 2026-11-29: bundle ID `com.roavvy.dev` ("Roavvy Dev", iOS, ASC id `MN782C34WZ`) registered via the App Store Connect API, with Sign in with Apple (primary app consent) and In-App Purchase (default).
- Owner enabled **App Attest** on `com.roavvy.dev` and created the App Store Connect app **Roavvy Dev** (id `6840499476`).
- Sign in with Apple **Service ID**: deliberately skipped. Native iOS sign-in only needs the App ID. Create `com.roavvy.dev.signin` (return URL `https://roavvy-dev.firebaseapp.com/__/auth/handler`) only if web or Android Apple sign-in is needed on dev.
