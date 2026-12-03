# M245 — Service Ribbons (medal ribbon rack)

**Goal:** a medal service ribbon rack of all (or chosen) countries, built on
the Flag Grid. It defaults to the chest, and any front or back zone can be
chosen.

## Design

- Each country is a **ribbon**: its flag's main colours as symmetric
  vertical stripes (`RibbonStripes`, pure Dart).
  - The biggest colour is the centre stripe; the others flank it outward by
    area.
  - Colours under 4% of the flag (emblems, edges) are dropped, near shades
    are merged, and there are at most 4 colours.
  - Examples: Japan is a white centre with red flanks; Germany is
    black/red/gold; Brazil is green/yellow/blue.
- **Rack:** 3 across (`fixedColumns`), with the short row on top and centred
  (`shortRowFirst`), the way ribbons are worn. The first country is
  top-left.
- **Fabric:** woven grosgrain threads (`weave`), a top-light/bottom-shade
  bevel (`bevel`), and a fine grey edge.
- **Variations:** 3 or 4 across, plus bevel and weave amounts.
- **Placement:** the pack's layout is `front: leftChest`. The tee page's
  placement control can move it to any front or back zone. Print files are
  trimmed to the ink (M234), so the wide, short rack fills the zone.

## Engine (extends M244 FlagGrid)

- New `FlagGrid` fields:
  - `cellStyle` (`flag` | `ribbon`);
  - `fixedColumns`, `shortRowFirst`;
  - `bevel`, `weave`;
  - `cellAspect` now allowed up to 6.
- `FlagGridLayout`: a fixed rack width, and the short row first.
- `FlagGridStage._ribbons`: draws the ribbon cells.
- The pack `service_ribbons` (draft, 2–60 countries) is written by
  `tool/flag_grid_pack.dart`, which also rewrites `flag_grid`. flag_grid's
  ids changed because FlagGrid now writes the new fields; it is a draft, so
  its locks were simply regenerated.

## App

- "Countries together":
  - **All my countries** (or "First N countries") picks every country,
    oldest first;
  - **Clear** empties the picks;
  - the first suggestion is the whole set, oldest first.
- `groupTitle` names the first three of a big group: "France, Italy, Spain
  & 4 more".

## Remote designs (M243)

- Engine level 3: the publish script's `FEATURE_LEVEL` has `cellStyle: 3`,
  and the app's `engineLevel` is 3.
- A level-2 app (dev only) skips flag_grid and service_ribbons and keeps
  every other design.

## Tests

- `design_forge/test/service_ribbons_test.dart`: stripes, rack layout,
  codec, pack.
- `design_forge_render/test/service_ribbons_render_test.dart`: real flag
  colours, symmetry, racks inked. Set `RIBBON_PREVIEW_DIR` to write previews.
- `mobile_flutter/test/features/studio_v2_commerce/m245_service_ribbons_test.dart`:
  suggestions, title, chest layout, All/Clear.
