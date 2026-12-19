# M345: One recap

Part of [M345–M354](m345-m354-plan.md). ADR-198. Phase A. Area: `apps/mobile_flutter` unless noted.

Builds on M339 (Year in Travel, branch `feat/journey-v2`).

## Architecture
- Add `openYearRecap(context, year, source)` in
  `lib/features/journey/year_recap_launcher.dart`. Sources: `map_banner`,
  `stats_card`, `journey_node`, `notification`, `archive`.
- Remote Config flag `year_recap_v2` (dev on, prod off). With it on:
  - the Map banner's **View** opens Year in Travel, not Year in Review;
  - the Stats "{year} in Review" goal card becomes tappable and opens the
    recap; the separate Year in Travel card on Stats is removed (one card);
  - the 1 January notification opens the recap at launch, wherever the user
    lands: call `getLaunchYearInReviewYear` from the app shell, not the
    Map tab;
  - "See your travel story" (M310) is no longer reachable from the recap.
- `year_recap_v2` also lifts the Year in Travel dependency on
  `journey_v2_phase3` for the recap only.
- With the flag off nothing changes.

## UX
- One name everywhere: **"Your {year} in Travel"** (banner, card,
  notification, share subject). "in Review" is retired.
- The banner keeps its ✕ (hides for that year).

## Acceptance
- Widget tests: every source opens the same screen for the same year; with
  the flag off the old flow is unchanged.
- Notification tap from a cold start opens the recap on any tab.
- No duplicate year cards on Stats.
