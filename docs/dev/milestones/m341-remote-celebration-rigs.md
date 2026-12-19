# M341: Remote celebration rigs

Part of [M325–M344](m325-m344-plan.md). ADR-197. Phase 3. Area: `apps/mobile_flutter` unless noted.

## Architecture
- Celebration animations become content, like the signature packs
  (ADR-188):
  - a Storage folder `celebrations/` with an index and an engine level;
  - downloaded, cached and validated all-or-nothing;
  - bundled defaults for offline use.
- The format is decided in the milestone's spike: **Rive** (state machines;
  a new dependency) or **parameterised Lottie** (no new dependency).
- Inputs are `continent`, `tier` and `isFirstVisit`, with randomised
  secondary motion for variety.
- Art comes from existing or licensed assets only. Images are never
  generated.

## Acceptance
- A new rig published to dev appears without an app update.
- An older app ignores a rig above its engine level.
- Size budget: each rig under 300 KB.
