# M334: Year sections and trip units

Part of [M325–M344](m325-m344-plan.md). ADR-197. Phase 2. Area: `apps/mobile_flutter` unless noted.

## UX
- **Year section header:**
  - a full-width band: "2026 · 6 countries · 2 continents";
  - a small row of that year's records and badges (tap to scroll to them);
  - the year jump index is retired.
- **Trip units:** visits in a row with gaps of 3 days or less join into one
  multi-country unit.
  - It is a rounded card with a plain-language title (for example "Three
    weeks in South-East Asia", "Weekend in Paris") and the nodes inside,
    joined by a short line.
  - A single-country trip stays a plain node.

## Architecture
- Grouping is done in `JourneyModel`, configurable through Remote Config:
  `TripUnit {trips, start, end, title}`.
- Titles come from the existing `RuleBasedTitleGenerator`. The
  title-generation rules apply: never name a single country for a
  multi-country unit, and titles vary.

## Acceptance
- Model tests: the gap threshold, a unit spanning the new year, overlaps.
- The owner reviews 20 sample titles before release.
