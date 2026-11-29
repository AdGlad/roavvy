# M233 — App release pipeline (TestFlight dev → App Store prod)

**Phase:** Dev/Prod environments (M227–M233, ADR-187)
**Depends on:** M228
**Parallel:** Wave 2–3 (parallel with M231, M232)
**Status:** Todo
**Size:** M

---

## Scope

- **Fastlane in `apps/mobile_flutter/ios`:**
  - `beta_dev` builds the dev flavor → TestFlight for the **Roavvy Dev** App Store Connect app (internal testers only, never reviewed for the store).
  - `beta_prod` builds the prod flavor from a release tag → TestFlight (Roavvy) → `release_prod` submits for review.
- **Versioning:** the marketing version comes from the tag `app-vX.Y.Z`; the build number is auto-incremented from App Store Connect.
- **Signing:** match or App Store Connect API key (the existing key AP3WC9VUSF); certificates are not stored in the repo.
- **Runs:** locally to start (`fastlane beta_dev`). An optional GitHub macOS runner job comes later because of cost.
- **App and backend compatibility:** the app release checklist confirms the backend it needs is already promoted to prod (backend first, app second).
- **Owner:** create the "Roavvy Dev" app record in App Store Connect and add internal testers.

## Definition of done

- [ ] A dev build reaches TestFlight via one command; a prod build is cut from a tag.
