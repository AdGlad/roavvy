# M325: Journey model, seen store and analytics

Part of [M325–M344](m325-m344-plan.md). ADR-197. Phase 1. Area: `apps/mobile_flutter` unless noted.

## Scope
- **`JourneyModel`** (new, `lib/features/journey/model/`, pure Dart, no Flutter).
  - Inputs: `List<TripRecord>`, achievement unlock rows with `unlockedAt`
    (`AchievementRepository.loadAllRows`), `XpState`, visited heritage sites,
    and the seen set.
  - Output: `List<JourneyItem>`, newest first. The item types are `next`,
    `sectionHeader`, `trip`, `milestone`, `cluster` and `record`;
    `tripUnit` and `sideQuest` are reserved for later milestones.
  - Today's on-screen logic for first visits, the running unique count and
    achievement placement moves here and is unit-tested.
- **`journeyModelProvider`** (Riverpod) composes `tripListProvider`,
  `unlockedAchievementIdsProvider`, `xpNotifierProvider` and
  `visitedHeritageProvider`. `TravelTimelineScreen` and the painter take
  their data from it, with no visual change in this milestone.
- **`JourneySeenStore`**: the trip and achievement ids already shown on
  Journey, kept in shared_preferences.
  - On first launch after the update it seeds everything as seen, so
    nothing is flagged "new" by mistake.
  - It exposes `newSinceLastView` and `markViewed()`.
- **Analytics backbone.**
  - Add `firebase_analytics` (dev and prod) behind the existing
    `IAnalyticsLogger`, which World Leap already uses.
  - Events: `journey_open`, `journey_node_tap` (type),
    `journey_share`, `journey_next_tap` (goal id), `celebration_shown`
    (tier) and `celebration_skipped`.
  - No personal data or country lists in the parameters.
  - Analytics collection is switched off until consent, the same as
    Crashlytics.
- Remote Config flag `journey_v2_phase1` (default false in prod, true in
  dev).

## Acceptance
- `JourneyModel` unit tests cover: empty; one trip; same country twice;
  achievement at a crossing; several achievements on one day; out-of-order
  trip dates.
- The screen renders exactly as before (golden or screenshot comparison).
- Events are visible in DebugView on dev.
- Privacy label changes are written down for M331.
