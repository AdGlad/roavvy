# M257 — One year range for every tee design

Owner request (2026-12-08): instead of a year range on the group passport tee
page only (M255), put a dual-ended slider at the beginning, for every design,
so that sliding it keeps only the countries within the range.

## Change

- **Tees tab:** a "Years" dual-ended slider at the top (`TeeYearsBar`), over
  the years the traveller's trips started in. It shows "All years
  (2015–2023)" by default, has an "All years" reset, and is hidden with fewer
  than two trip years.
- **One shared state,** `teeYearsProvider` (null = all years). It filters:
  - the Tees grid (`myTeesProvider`), the group chooser
    (`pairCountriesProvider`) and its suggested journeys
    (`pairSuggestionsProvider`): only countries with a trip in the range;
  - group passports: every trip in the range, entry and exit, at most 12;
  - single-country passports: the latest trip in the range, or the latest
    trip overall when the country has none in it, so the design never
    vanishes.
- **Tee page:** M255's per-group picker is replaced by a note, "Stamps from
  trips in 2019–2023", with an "All years" button, shown on stamp designs.
- An empty range says "No trips in 2019–2020. Widen the years…".

## Tests

`test/features/studio_v2_commerce/m257_tee_years_test.dart` (4) and the
migrated M255 tests.
