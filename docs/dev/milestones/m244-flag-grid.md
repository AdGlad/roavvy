# M244 — Flag Grid signature (many countries)

**Goal:** a new multi-country tee design: the traveller's flags in a grid
that flows over as many rows as it needs.

## Design

- Every country gets an equal 4:3 cell (the flag art is flag-icons 4:3), in
  list order, in rows that wrap like text. A short last row is centred.
- Column count: the widest grid (up to `maxColumns`, 8) whose flags are
  within 12% of the biggest possible size
  (`FlagGridLayout.widthPreference`). So 3 flags are 2+1, not a stacked
  list, and 48 flags are 6×8.
- Rounded corners, plus a neutral-grey hairline so white-field flags (Japan,
  Korea) keep an edge on a white shirt.
- Pennant-shaped flags (Nepal) are drawn bare, with no box and no outline.
- Variations (envelope): seed, `tiltJitter` 0–4°, `cornerRadius` 0–0.14,
  `gap` 0.10–0.22.

## Code

- **Engine (design_forge):**
  - `FlagGrid` recipe section (`DesignRecipe.flagGrid`; omitted when null, so
    existing recipe ids don't change);
  - `FlagGridLayout` geometry, pure Dart.
- **Renderer (design_forge_render):** `FlagGridStage`, after `HeartWallStage`.
- **Pack:** `flag_grid.pack.json` (draft, `countries: n`, `minCountries: 2`,
  locks at the sample lists), written by
  `dart run tool/flag_grid_pack.dart ../design_studio/assets/signature`;
  added to `index.json`.
- **App:** no app changes. It's a list pack, so it appears wherever group
  designs do: pair/group tees, "Countries together", and the Wear-it offer for
  2+ countries.

## Rollout

- It's a new engine feature, so the design itself needs an app release.
  Older apps can't draw `flagGrid`.
- **Safe to publish to Storage (M243) any time.** This milestone adds
  per-pack engine levels:
  - The publish script writes `needs: {"flag_grid": 2}` into the remote index
    (its `FEATURE_LEVEL` table).
  - The app (`SignaturePackStore.engineLevel = 2`) skips any pack that needs
    more than it has and keeps every other design.
  - Builds from before this change (M243 only, never shipped to prod) would
    reject an index that lists `flag_grid`. On dev, just update the dev app.
- **For the next new engine feature:** add its recipe key to `FEATURE_LEVEL`
  at level 3 and bump `engineLevel` to 3 in the same PR.
- Draft: hidden in release builds until the owner approves it in the Lab.

## Tests

- `packages/design_forge/test/flag_grid_test.dart` (layout, codec, pack
  locks);
- `packages/design_forge_render/test/flag_grid_render_test.dart` (every flag
  inked, deterministic). Set `FLAG_GRID_PREVIEW_DIR` to write previews.
