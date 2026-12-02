# M237–M241 — The two-country designs, for any number of countries

**Owner goal:** use the current two-country designs and expand them to cover any number of countries: the same approach for each design, parameterised to take more than two countries.

## Designs
| Pack | Today (2) | Any count (K) | Max K |
|---|---|---|---|
| Curtain Split | A and B in one block, B drawn across A along a curved torn seam | K vertical strips; each later flag is drawn across the one before along its own curtain seam (K−1 seams) | 6 |
| Diagonal Split | two upright flags, cut corner to corner by a garment-colour channel | K upright flags in K diagonal bands, with K−1 parallel channels | 5 |
| Shared Heart | one heart, A in the left lobe and B in the right | one heart cut into K slices by K−1 seams | 5 |
| Twin Hearts | two hearts side by side | a row of K hearts with alternating tilt (two rows beyond 3, like Heart Wall) | 6 |

**Rules:**
- At K = 2 every design is today's design. Converted, each two-country hero has exactly the same `recipeId` as before (verified for all 6 locks of all 4 packs). Only the variations reshuffle, because their seed includes the key (`"a,b"` instead of `"a+b"`). All four packs are still drafts awaiting Lab approval.
- Countries keep the order given: the first prints on the left (or top).

## Milestones
- **M237, the pack model.** List packs (`"countries": "n"`) gain `minCountries`/`maxCountries` (defaults 1/60) and `sampleLists`. The four pair packs become list packs (`flags: "{{countries}}"`, min 2). Each stays capped at `maxCountries: 2` until its design draws more. `samplePairs` become 2-country `sampleLists`, and locks are re-keyed. The pack generator, codec, validation and Lab sample keys follow.
- **M238, the split designs for K.** `SplitPairLayout` and `SplitPairComposer` take K flags, with K−1 seams and K regions; the cap is raised to 6 or 5.
- **M239, the heart designs for K.** `HeartPairLayout` shared (K slices) and twin (K hearts) take K flags; the cap is raised to 5 or 6.
- **M240, the Lab and QA.** A custom country-list picker for list packs (any countries, any order, reverse). `PairQa` is generalised to K regions (balance, seams, reverse). Sample sheets cover 2..max.
- **M241, the app.** Tees for groups of 2..N countries: the Pick any two screen becomes pick 2 or more, the suggestions take the whole journey, the title reads "Greece, Italy & Spain", and the reverse action replaces swap. `TeeReorder` and the functions `teeDesign` accept up to 60 countries. Wear it: three or more new countries offer a group tee.

## M237 — done
- `SignatureRecipe`: `minCountries`/`maxCountries`/`sampleLists` (list packs only, validated, in the codec); `accepts(n)`, `firstList`, `sampleListsOrDefault`, `asGroupPack()`, `groupLockKeys()`.
- Packs: `tool/group_packs.dart` (caps in `tool/src/group_caps.dart`, all 2 for now) converts and re-locks the four packs. `tool/heart_pair_packs.dart` writes Shared Heart and Twin Hearts as group packs, and Heart Wall with `minCountries: 3` (two countries is Twin Hearts).
- Lab: group packs keep the A/B picker and the inspector's swap button (picked pairs are `"a,b"` lists). Their two-country cells keep the pair QA and the swapped-order check. Sheets use the 32 default sample pairs plus the standard sample lists within the pack's bounds.
- App: `pairPacksProvider` offers every pack that `accepts(2)`, and group packs resolve with `heroList`.
- Tests: `packages/design_forge/test/group_pack_test.dart`.

## M239 — done
- `HeartPairLayout.computeAll(p, codes:)` lays out any number of countries in order (first = left / top); `ofRecipe` and `HeartPairStage` pass every flag. Two countries go through the unchanged `compute(a, b)` path. A `seams` list holds all K−1 seams; `seam` is still the first.
- **Shared Heart (cap 5):** one heart cut by K−1 seams, each shaped like the pair's seam (`seamCurve` bow, `seamLean` lean; `seamPosition` shifts them all by (p − 0.5)·width/(K−1)). The seams are bisected so every slice holds 1/K of the heart's **area**, which makes the middle slices (down to the tip) narrower than the lobes. Slot 0 fills the left of the first seam, and each later slot is painted over the right of the seam before it, so no seam shows a hairline. In a slice, `fitSlice` replaces cover-and-squeeze: an emblemless flag is stretched in whole, so a tricolour keeps all its bands; an emblem flag keeps its true proportions, is scaled until the emblem fits the slice, and sits where its emblem sits (a canton at the top). Then `fitInHeart` nudges the flag toward the slice's centroid.
- **Twin Hearts (cap 6):** K equal hearts, one row up to 3, else two rows (3+3, 3+2, 2+2; short row centred). Tilt alternates along each row (−tilt, +tilt, …). Each neighbour pair is spaced so its tilted outlines are exactly as close as today's pair's (same overlap, measured on the outlines), and the second row as close under the first. The group is then scaled to the largest size that fits the canvas (99% × 97%, with stroke margin) and centred.
- **K = 2 unchanged:** `test/heart_pair_k2_test.dart` checks the geometry against a fixture recorded before M239 (48 cases: 8 pairs × 6 parameter sets). The rendered image hashes of all 12 two-country heroes were identical before and after. All 2-country lock recipeIds are unchanged; the regenerated packs only add the 3..max locks.
- Packs regenerated (`heart_pair_packs.dart` then `group_packs.dart`): shared_heart 2..5 (9 locks), twin_hearts 2..6 (10 locks).
- Tests: `design_forge/test/heart_pair_k_test.dart` (order, equal area, no slivers, emblems in view, rows/tilt/spacing, on canvas, deterministic) and `design_forge_render/test/heart_pair_k_stage_test.dart` (K = 3 and max painted, deterministic).
- Left for M240: `PairGeometry`/`PairQa` still assess two regions (the first seam only).

## M238 — done
- `SplitPairLayout` takes K flags (K = `content.flags.length`): K regions in the given order (first = left), K − 1 `seams` (`SplitSeamLine`: position, slant, curve), `seamXAt(i, t)`, `seamPointsOf(i)`, `regionOf(slot, gaps:)` (one gap per seam), `of(..., aspects:)`. `seamAt`/`seamPoints`/`renderSeam` stay the first seam's, so `PairGeometry`/`PairQa` are unchanged for two flags (M240 generalises them).
- **K = 2 is unchanged:** the two-flag branch is the old code; `test/split_pair_many_test.dart` checks it against a verbatim copy of the old layout (`test/support/legacy_split_pair_layout.dart`) for the 32 sample pairs, five seam settings and both orientations (block, seam, every placement and region). The existing split tests pass unmodified, and every two-country lock `recipeId` is the same.
- **K > 2 rules:** every seam has the pack's shape. Curtain seams sit at i/K, their travel scaled by 2.4/K (no end-strip slivers), with a subtle per-seam variation of position, travel and curve from the seed (dropped if it would narrow any strip). Diagonal seams are parallel and placed so each band gets 1/K of the block's area; their travel eases off by 3/K beyond three flags. `seamPosition`'s offset applies as 2/K of it. The focus rule reads the end flags (the top goes to a first or last canton flag; both → straight seams). The block widens with K (0.3·K unturned, 0.2·K turned) so each strip shows enough of its flag. Flags always cover their region (no shrink-to-fit, which left bare garment mid-block); a flag whose emblem shows poorly is tried larger and slid both ways.
- Render: `SplitPairComposer` passes every flag's aspect, decides the look-alike channel per seam, shades each flag along its right seam (the next one lies on top), and brushes every channel.
- Caps: Curtain Split 6, Diagonal Split 5 (`tool/src/group_caps.dart`); `tool/group_packs.dart` re-run, adding locks for the first 3..max of the sample order.
- Tests: `packages/design_forge/test/split_pair_many_test.dart`, `packages/design_forge_render/test/split_pair_many_render_test.dart` (set `M238_PREVIEW_DIR` to write preview PNGs, K = 2..max plus mixed sets, on white and black).
- Previews: `/private/tmp/claude-501/m238-previews/`.
- Weak spots: a strip can't hold a whole wide emblem (Japan's disc, Brazil's globe, the Swiss cross are shown in part; emblem visibility ≥ 36% curtain, ≥ 26% diagonal over the tested sets); Nepal's pennant leaves bare garment around it; at 5–6 countries the curtain block is a landscape banner on the portrait print.

## M240 — done
- **Lab country-list picker** (`signature_screen.dart`): group packs (`SignatureSweep.isGroupPack`: list packs with `minCountries <= 2`) get a list picker in place of the A/B picker (pair packs keep A/B). Countries in order as chips (drag to reorder, ‹ › to move, × to remove), a searchable add box (`DropdownMenu` over the bundled codes and names, capped at `maxCountries`), Reverse, and Show (enabled within `minCountries..maxCountries`). `showList(codes)` adds the key after the samples and inspects it; `showPair(a, b)` is a thin wrapper for group packs. Inspector: "Reverse order" (`inspect-reverse`) for 3+ countries; 2-country keys keep `inspect-swap`.
- **Sheets** (`SignatureSweep.listKeysFor`): group packs sheet the 32 default sample pairs as 2-lists, then for each n in 3..max two lists (`groupSampleKeys(n)`): the first n of `SignatureList.sampleOrder`, and the first n of `groupMixedOrder` (Indonesia | Monaco and Romania | Chad side by side, Nepal, emblem flags). Deterministic.
- **K-country QA** (`GroupQa` in `pair_qa.dart`), run for every group-pack cell of 3+ countries (2-country cells keep `PairQa` unchanged):
  - `group_seam` (soft): each of the K−1 seams checked the same way as `pair_seam`.
  - `group_balance` (soft): each country's share of the ink must be 0.8–1.2 × 1/K (`minRegionShare`/`maxRegionShare`, derived from `PairQa.minHalfShare`; 40–60% at K = 2).
  - `pair_emblem` (hard) for every crop.
  - `group_reverse` (hard): the hero in reversed order fails.
- **Geometry** (`pair_geometry.dart`): `PairGeometry` gains `regions` (`GroupRegion`: an intersection of polygons in artwork space) and `allSeams`/`seams`, plus `PairGeometry.group` and `seamsFromRegions`, which traces the seams row by row from the regions. `PairGeometry.of` reports group geometry when `SplitPairLayout.flags` or `HeartPairLayout.slots` hold more than two flags. Twin-heart slots are turned about their pivots. Geometry for a different count than the key is used only for its emblem crops.
- **CLI**: `GROUPS=gr,it,es;us,co,mx,br` (and `LISTS=`, plus `PAIRS=` as 2-lists for group packs) via `SignatureSweep.cliKeys`.
- **Tests**: `apps/design_lab/test/signature_group_picker_test.dart`, `packages/design_forge/test/group_geometry_test.dart`, `packages/design_forge_render/test/group_qa_test.dart`.
- **TODO (M238/M239)**: K-country seams are traced from per-flag regions (`SplitFlagPlacement.region`, `HeartSlot.heart`/`region`). Once the layouts expose their own K−1 seam polylines and gaps, use those in `PairGeometry._splitPair` and `_heartGroup` (marked `TODO(M238)` and `TODO(M239)`).

## M241 — done
- `TeeGroup` (`signature_tees.dart`) is two or more countries in print order, with `a`, `b`, `rest`, `reversed` and `key`. `TeePair` is now a typedef for it, so pair code is unchanged. `groupTitle` gives "Greece, Italy & Spain".
- `pairPacksProvider` covers pair, group and many-country packs, and `groupMaxCountriesProvider` is the most countries any design takes. `teesForPair` offers each design that `accepts(n)` the group's size.
- **Chooser:** "Countries together" lets you pick two or more, up to that maximum (when full, the oldest pick makes way), with Reverse. Suggestions put each journey of 3+ countries first, whole.
- **Tee page:** `groupWith`, a "Greece · Italy · Spain" header with a reverse button, and the group title in the cart. `SignatureTeeArt(groupWith:)`.
- **Wear it:** 3+ new countries with one design for all of them get a `WearItPair` of the whole group.
- **Buy again:** `TeeReorder` keeps up to 60 countries (`groupWith`), and functions `sanitizeTeeDesign` accepts 1..60 (`TEE_DESIGN_MAX_COUNTRIES`).
- Tests: `apps/mobile_flutter/test/features/studio_v2_commerce/m241_group_tees_test.dart` and `apps/functions/src/__tests__/teeDesign.test.ts`.
