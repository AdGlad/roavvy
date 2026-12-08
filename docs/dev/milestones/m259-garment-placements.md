# M259: Each garment offers only the print areas Printful has

Owner goal (2026-12-09): "the tank top styles may not support back designs.
Check with Printful which print options each style has and only allow those
in the purchase flow. If a tank only allows front, disable the back options
and show only a front mockup from Printful."

Part of the plan in [m259-m261-plan.md](m259-m261-plan.md).

## What Printful says (checked 2026-12-09)

These come from `GET /v2/catalog-products/{id}` and
`GET /mockup-generator/printfiles/{id}`. Every variant has the same set.

| Garment | Printful | Front | Back | Label |
|---|---|---|---|---|
| tee | 71, Bella+Canvas 3001 | 12×16 | 12×16 | outside (3×3) |
| tank | 857, Next Level 1533 racerback | 12×16 | **10×12** | **inside only** (2×0.75) |
| rib | 780, Bella+Canvas 1012 micro-rib | 7×8 | 7×8 | inside + outside |

**Both tanks can print a back.** The app has always sent the back face, and
nothing drops it today. What's wrong is that the purchase flow hard-codes
these options: every garment gets the tee's presets and zones, and the cart
collage joins front and back even when one side is blank.

## Design

One table per side, kept in step by a test.

- **Dart:** `packages/design_studio/lib/src/garment_kind.dart`
  - `GarmentKind.placements`: `{front, back}` for all three today.
  - `GarmentKind.label`: `inside` / `outside`.
  - `GarmentKind.printArea(side)`: inches. This already exists as the file
    size.
- **Server:** `apps/functions/src/garments.ts`
  - `GARMENT_PLACEMENTS: Record<Garment, {faces, label, areas}>` replaces the
    `=== 'tank'` checks (`index.ts` around 97 and 1126).
- **Shared fixture:** `apps/functions/src/assets/garment_placements.json` is
  the source of truth. The TS imports it, and a Dart test reads it and
  checks the enum against it.
- **Verifier:** `scripts/check_printful_placements.mjs`, run by hand. It
  fetches the three products from Printful and prints any difference from
  the fixture, so a Printful change shows up.

## Changes

1. **Layout controls:** `PrintLayoutControls` takes the `kind`.
   - Presets and zones that use a face the garment lacks are hidden.
   - A zone that doesn't fit the garment's print area for that face is hidden.
   - The Front/Back/Both preview switch (`TeeView`) only offers faces the
     garment has.
   - Switching garment while a layout uses a face the new garment lacks
     falls back to the nearest allowed preset, with a one-line note.
2. **Print spec and label:** `tshirtPrintSpec` and `renderLabelFile` read the
   table instead of `kind == tank`.
3. **Mockup shows the faces that print:**
   - Front only: request only the ghost front, and show it alone in the cart.
   - Back only: request the ghost back alone.
   - Both: keep the collage. Never join a blank side.
   - Set the back layer's position explicitly from the back area.
4. **Cart function:** rejects a face the garment doesn't allow (400 with a
   clear message). This guards against a stale app.
5. **Tests:**
   - Dart: the enum matches the fixture; presets and zones are filtered for a
     front-only fake garment; the preview switch hides Back.
   - Jest: mockup styles per design faces; a disallowed face is refused;
     the label comes from the table.

Today no garment loses an option: both tanks keep front and back. A future
front-only style only needs a change to the table.

## Out of scope

- Adding sleeves or DTF placements.
- Changing prices.
