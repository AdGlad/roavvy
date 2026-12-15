# M285: Stats core (TypeScript)

Part of [M283–M292](m283-m292-plan.md). ADR-191. Area:
`apps/web_marketing/src/me/stats/`, plus a generator in
`packages/shared_models/tool/`.

## Goal
One tested module turns the user's Firestore docs into every number the
dashboards show, and agrees exactly with the app.

## Data loading (`useTravelData`)
- One `getDocs` per collection, in parallel: `inferred_visits`,
  `user_added`, `user_removed`, `trips`, `unlocked_achievements`. Later,
  `stats/summary` (M290) and `public_stats/global` (M291), if present.
- No live listeners: the data changes only when the phone syncs. A
  **Refresh** button re-reads.
- Parse ISO strings to dates, ignore unknown fields, and drop malformed docs
  with a console warning.
- `lastSynced` is the max `syncedAt`, shown as "Last synced …".

## Generated reference data (no hand copies)
- Add a `dart run tool/export_web_data.dart` script in `shared_models`. It
  writes `apps/web_marketing/src/me/stats/generated/*.json`:
  - `continents.json`, from `kCountryContinent`, plus
    `continent_subregion_map`;
  - `rarity.json`, from `kCountryRarity` and its tier thresholds;
  - `achievements.json`: id, title, description, category and rule
    parameters, from the 54-entry catalogue;
  - `xp_levels.json`: thresholds and labels. Move these into `shared_models`
    first; they're in the app today.
  - the world country list (the set the app treats as countries, for the
    "% of world" denominator).
- CI runs the exporter and fails if the committed JSON is stale.

## Computations (pure functions, `stats.ts`)
- `effectiveVisits = (inferred ∪ added) − removed`, ported from the
  `effective_visit_merge.dart` rules.
- **Countries:**
  - the count;
  - the % of world;
  - per continent: visited / total;
  - per country: first visit, last visit, trip count, days and rarity tier.
- **Trips:** these come from `trips` as-is (the app already inferred them),
  restricted to effective countries.
  - Days per trip = endedOn − startedOn + 1, using calendar days in UTC, as
    the app does.
  - Per year: trips, days abroad, countries, and new countries (first visit
    that year).
  - Records: longest trip, most-visited country, busiest year, longest gap
    between trips.
- **Achievements:**
  - unlocked, with dates from `unlocked_achievements`;
  - progress toward locked ones, where the rule uses only countries,
    continents or trips;
  - the others show "Keep exploring" with no number.
- **Level (M290):** from `stats/summary.xpTotal` when present; otherwise
  hidden.

## Tests
- **Unit tests** (Vitest): every function, including edge cases: removed
  overriding inferred, added-only countries, trips in removed countries,
  same-day trips, year boundaries, empty data.
- **Parity test:**
  - A shared fixture set lives in `packages/shared_models/test/fixtures/web_parity/*.json`.
  - A Dart test computes the expected summary with the real engine and
    writes it.
  - The TS test asserts the same numbers.
  - Both run in CI.

## Acceptance
- On the owner's prod data (read locally, not committed), the web numbers
  equal the app's map and stats screens: 17 countries, 5/6 continents,
  29 achievements.
