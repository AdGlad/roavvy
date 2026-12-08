# M260: The year filter on the Tees screen greys out, and shapes every design

Owner goal (2026-12-09): "I do not see the year slider for the t-shirt
design. It should be applied in the Tees screen. When the slider creates a
filter of years, only display shirt options for the countries within the
filter, i.e. grey out options for countries not in the range, and for
multi-country designs only show the design for the specific years and
countries."

Part of the plan in [m259-m261-plan.md](m259-m261-plan.md). This builds on
M257 (PR #246, same branch).

## Why the owner can't see it

PR #246 was never merged. No TestFlight build has the slider.

`TeeYearsBar` also hides itself when all trips start in a single year.

## Design

The filter is one value, `teeYearsProvider` (null means all years). One
derived provider reports which countries are in range:

- `teeYearsScopeProvider` gives `{inRange: Set<cc>, trips: List<TripRecord>}`.
  `trips` holds only the trips that start inside the range.

Every list reads that scope.

| Surface | Today (#246) | M260 |
|---|---|---|
| Single-country grid (`myTeesProvider`) | out-of-range removed | **shown greyed out**, not tappable, caption "No trips in 2019–2022" |
| Group chooser chips (`pairCountriesProvider`) | removed | **greyed out and disabled**; picks outside the range are dropped when the range narrows |
| Suggested journeys | removed | hidden if any country is out of range |
| Two-country designs (`heroPair`) | ignore years | only when both countries are in range |
| Group list designs (`heroList`) | ignore years | only the in-range countries |
| Group passport (`groupPassportTrips`) | out-of-range countries print undated stamps | only in-range countries, only in-range trips |
| Single-country passport | falls back to a trip outside the range | only in-range trips; the tile is greyed out if there are none |

More changes:

- **A visible filter:** the slider also sits at the top of `PairTeesScreen`
  (same provider), so the range is visible where group designs are chosen.
- **Hand-added countries:** a country with no dated trip shows with all
  years, and is greyed out ("no trip dates") once a range is set.
- **The bar shows whenever there is at least one dated trip.** With a single
  year it reads that year and has no handles.

## Boundary with M261

M261 owns the internals of `groupPassportTrips`: which trips become stamps,
the cap, and the layout.

M260 only decides **which codes and trips go in**: the in-range codes and
the trips filtered to the range. It doesn't change `groupPassportTrips`
itself.

## Tests

- Providers:
  - out-of-range countries are flagged, not removed;
  - picks are pruned when the range narrows;
  - `heroPair` only appears when both countries are in range.
- Group passport gets only the in-range codes and trips.
- Single-country passport has no fallback outside the range.
- Widget test: a greyed tile is not tappable and shows the caption.

## Ship

- Merge, then make a TestFlight build so the owner can see it.
- The version bump goes in the release PR, not here.

## Built (2026-12-09)

- `signature_tees.dart`:
  - `TeeYearsScope` / `teeYearsScope()` / `teeYearsScopeProvider`, with
    `inRange`, `dated`, in-range `trips`, `contains` and `greyedCaption`
    ("No trips in 2019–2022" or "No trip dates").
  - `prunePicks()`.
  - `myTeesProvider` and `pairCountriesProvider` no longer filter.
  - Suggestions drop any group with an out-of-range country.
  - `teesForPair(scope:)`: `heroPair` only when both countries are in range;
    `heroList` and the group passport get only the in-range codes, and the
    passport gets `scope.trips`. The body of `groupPassportTrips` is
    untouched.
  - Single-country passport: no fallback outside the range. It stamps every
    trip in range (all of them for all years), oldest first. It does this
    through `groupPassportTrips([cc], …)` via `teesFor(passportTrips:)`.
- `my_tees_screen.dart`:
  - Out-of-range tiles are greyed out, not tappable, and carry a caption.
  - `TeeYearsBar` shows with one dated year: it reads that year and has no
    slider.
  - Slider values are clamped to the trip years.
- `pair_tees_screen.dart`:
  - `TeeYearsBar` sits at the top.
  - Out-of-range chips are disabled, with the caption as a tooltip.
  - Picks are pruned when the range narrows.
  - "All my countries" picks only in-range countries.
- `signature_tee_screen.dart` (years note only): `TeeYearsNote` reads
  "Stamps every trip", or "Stamps every trip in YYYY–YYYY" with "All years".
- Tests are in `m260_tee_years_filter_test.dart`, and
  `m257_tee_years_test.dart` is updated to the grey-out behaviour.
