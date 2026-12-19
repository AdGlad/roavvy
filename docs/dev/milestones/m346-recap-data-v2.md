# M346: Recap data v2 (one source, more to learn)

Part of [M345–M354](m345-m354-plan.md). ADR-198. Phase A. Area: `apps/mobile_flutter`, `packages/shared_models`.

## Architecture
- `YearInTravelData` becomes the only year-number source.
  `YearInReviewService` is deleted once M345's flag is retired; until then
  the Stats card reads `YearInTravelData`.
- New fields (pure Dart, unit-tested):
  - `previous`: last year's country, trip, nights and first-visit counts
    (null for a first year);
  - `continentProgress`: per continent visited this year, visited-ever /
    total (from `kCountryContinent`);
  - `worldShare`: all-time countries / 195;
  - `monthNights`: 12 ints (nights away per month);
  - `busiestMonth`;
  - `photoCount` per trip unit and for the year (`TripRecord.photoCount`);
  - `distanceKm`: an estimate, the great-circle sum of first and last
    points between consecutive located trips in date order; null with fewer
    than two located trips;
  - `northernmost` / `southernmost`: country code and latitude band;
  - `topCountry`: the country with the most photos (the old service
    computed it and never showed it).
- `TravellerPersona` (shared_models) gains `reason(data)`: a one-line,
  data-backed explanation ("because you spent 9 nights in one place").

## Acceptance
- Unit tests for each field, including empty years, undated and unlocated
  trips, a trip spanning New Year, and a first-ever year.
- Year in Travel, the Stats card and the banner show the same counts for
  the same year.
- Distance is never shown for unlocated data and is always "at least".
