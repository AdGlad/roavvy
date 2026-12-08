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
