# M261: Passport stamps: every trip, an entry and an exit, one size

Owner goal (2026-12-09): "The original passport stamp design was working
well with entry and exit and correct distribution and sizing of stamps. Look
for the original logic and apply to app. At the moment we are missing entry
and exit sometimes and the stamp sizes are different. If I go from South
Africa to Mozambique and then back to South Africa and then leave, I would
get 6 stamps, 3 entry and 3 exit."

Part of the plan in [m259-m261-plan.md](m259-m261-plan.md).

## The original logic

`apps/mobile_flutter/lib/features/cards/passport_layout_engine.dart`
(M61 `e90f6631`, M64 `346a54b1`, M74 `d7a7246b`):

- **Two stamps per trip:** entry dated `startedOn`, exit dated `endedOn`.
  Only the same country on the same start day is deduped, so every return
  visit is kept.
- **Distribution:** seeded shuffle, then a grid with one cell per stamp,
  ±jitter, clamped to the margins and clear of the title.
- **One size for all:** `45·√(20/n)` clamped to 6–100. Print mode has no
  per-stamp variation. Below a legible minimum it switches to entry-only and
  reports it (`wasForced`), and never shrinks further.

## Why the tee design differs today

- **Default "Latest trip":** `groupPassportTrips` with `years == null` takes
  only each country's latest trip, so ZA→MZ→ZA gives 4 stamps, not 6.
- **Year range:** keeps only the latest 12 trips (`kMaxPassportTrips`).
- **The pack allows `stampMode: entryOnly`,** so Lab variations can drop
  exits.
- **Sizing per square cell box:**
  - wide rectangular stamps look smaller than round ones;
  - `variety` 0.9–1.1 and pack `clip.scale` 0.9–1.1 add more variation;
  - the built-in fallback stamp is drawn at 0.92 with different geometry.

## Design

One layout, in `packages/design_forge_render`, used by both
`SvgFlagResolver.resolvePassportCollage` and `PassportStampFallback`. The
Lab and the app therefore match.

1. **Trips:** `groupPassportTrips` (and the single-country passport) stamp
   **every trip** of the chosen countries, oldest first. Each gives an entry
   and an exit. Dedupe on (country, start day). A country with no trip gets
   one undated entry stamp.
2. **No fixed cap:**
   - Compute the uniform size the original way.
   - If it falls below the print minimum, switch to entry-only and flag it.
   - If it is still too small, keep the latest trips that fit and flag it.
   - Never a silent 12.
3. **Distribution:** the original seeded shuffle and one-cell-per-stamp grid
   with jitter, inside the stamp area.
4. **One size:** each PNG is trimmed to its visible pixels before sizing, and
   every stamp is scaled so its **ink height** matches the uniform size.
   Very wide stamps are limited by the cell width. Print rendering has no
   `variety`. The fallback stamp uses the same rule.
5. **The pack:** `passport_stamps.pack.json` fixes `stampMode` at `entryExit`
   and `clip.scale` at 1.0 (recipes generated afterwards).
6. **Dates:** the trip date stays at each stamp's metadata position, with no
   border (as before).

## Boundary with M260

M260 decides which codes and trips are passed in (the year filter). M261
owns what `groupPassportTrips` and the renderer do with them. The `years:`
parameter keeps its meaning.

## Tests

- **ZA→MZ→ZA:** 6 stamp refs, 3 `_entry` and 3 `_exit`, in date order.
- **Equal sizes:** rendered stamp ink heights are equal within 2% (a round
  and a wide stamp).
- **Many trips:** forces entry-only and flags it; no silent cap.
- **No exits dropped:** the pack never yields entry-only.
- **Fallback:** a missing PNG uses a fallback stamp of the same size.

## Not done here

- Wrong or missing stamp artwork (ZA, KW, MS entry) is reported only. No
  image assets are deleted or replaced.

## Built

- **Shared layout:** `packages/design_forge_render/lib/src/clip/passport_layout.dart`
  (`PassportLayout`, exported). `parseTrips` (moved from `ClipStage`; an
  undated segment now gives one entry stamp), `plan` (original radius
  `45·√(20/n)` clamped 6–100 per 400-px short side, capped by the row;
  seeded shuffle + one cell per stamp + jitter; `entryOnlyForced` below
  radius 12, then `dropped` keeps the latest `maxLegibleStamps` = 281),
  `fit` and `alphaBounds`.
- **Resolver:** `SvgFlagResolver.resolvePassportCollage` uses the plan; each
  PNG is trimmed to its ink (cached per slug) and drawn so its ink height is
  the plan's height (very wide stamps limited by the cell width). No
  per-stamp `variety`. New public `passportStamp(...)`.
- **Fallback:** `PassportStampFallback.build` uses the same plan;
  `single(ref, inkHeight, maxWidth:)` sizes the built-in stamp by its ink box.
- **App:** `groupPassportTrips` stamps every trip (years null = all; a range
  filters), dedupes (country, start day), no 12-trip cap. `kMaxPassportTrips`
  is kept (documented legacy) for the screen text, which M260 owns.
- **Packs:** `passport_stamps` and `passport_stamp` no longer vary
  `clip.stampMode` or `clip.scale` (base `entryExit`, 1.0). Recipes are
  derived from the packs at runtime; the Storage copy is updated by
  `scripts/publish-signature-packs.sh`, which was **not** run (no deploys).
- **Not done:** the single-country passport still takes the latest trip
  (its provider belongs to M260); the "Latest trip" label and the
  "(the latest 12)" note on the tee screen are M260's to update.
- **Tests:** `design_forge_render/test/m261_passport_layout_test.dart`,
  `mobile_flutter/test/features/studio_v2_commerce/m261_passport_entry_exit_test.dart`;
  M251/M255 expectations updated to every trip.
