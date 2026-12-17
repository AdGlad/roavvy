# M337: Quokka guide

Part of [M325–M344](m325-m344-plan.md). ADR-197. Phase 2. Area: `apps/mobile_flutter` unless noted.

## UX
- The Quokka (existing Lottie files: idle, wave, point, celebrate, think,
  dance) stands beside the next node.
  - It idles, waves on the first open each day, points at the next node
    when a goal is close, and celebrates during moments.
  - A small speech bubble shows the goal hint. Copy is short, warm and
    never guilt-inducing.
- The user can hide it (long-press, then "Hide guide"; also in Settings).

## Architecture
- `QuokkaGuide` widget over the existing `QuokkaSprite` and
  `QuokkaAnimation`, with a small state machine driven by `JourneyModel`
  and `CelebrationQueue` events.

## Acceptance
- No frame drops on the path (profile on iPhone 12).
- Hiding it persists; Reduce Motion shows a still pose.
