# M248 — Chest designs hang from the top of the chest box

## Problem

A chest crest prints in the 3.5″ × 3.5″ left/right-chest box (3″ down the
12″ × 16″ Printful print area, centred 4″ from the shirt's centre line —
M167). The production renderer contain-fitted the design into that box and
**centred it vertically**, so a wide, short design dropped to the middle of
the box. The Service Ribbons bar (the default chest design since M246) started
4.26″ down the print file — about 5.3″ below the collar on Printful's Gildan
64000 template, ~1.2″ lower than the shirt Printful actually printed in June
(order 164103338, design top at 3.1″) and ~2″ below Printful's "about 3 inches
below the neckline" left-chest guidance.

## Research (2026-12-05)

- Printful catalogue (prod key): all 25 Roavvy variants are product 12
  (Gildan 64000), front printfile 1 = 1800 × 2400 px @ 150 dpi (12″ × 16″).
- Orders send a v1 `front` file with no position: the full-area file is
  printed as drawn, so placement is whatever the pixels say.
- Printful's front template puts the print area's top ~1″ below the collar.
- Fulfilled order 164103338: front ink at x 8.3–11.7″, y 3.1–4.5″ of the area,
  on the wearer's left chest in Printful's own mockup.

## Change

- `PrintZone.alignsTop` (left/right chest) and `PrintLayout.alignsTop(side)`.
- `ProductionRenderSpec.alignTop` → `ProductionRenderer.fitInside(alignTop:)`
  hangs the design from the box's top edge, still centred across.
- `tshirtPrintSpec` sets it from the Signature tee's `PrintLayout`.
- Preview matches: `GarmentMockupSpec.artworkAlignTop` →
  `GarmentMockupPainter` and `FabricPrint` (bake cache key includes it);
  `ShirtPreview.alignTop`, passed by `TeeSidesPreview` (app and Lab).
- Unchanged: full front/back, upper back, back neck, and the legacy Studio V2
  path without a `PrintLayout` (still centred).

Result: the US Service Ribbons chest print now starts at 3.03″ (454 px)
instead of 4.26″ (639 px).

## Tests

- `packages/design_studio/test/m248_chest_top_align_test.dart` — zones,
  `fitInside`, spec through tint, painter pixels (top vs centred).
- `apps/mobile_flutter/test/features/studio_v2_commerce/m248_chest_top_align_spec_test.dart`
  — real Service Ribbons print file ink top in 449–456 px; full front and
  pre-layout Studio path stay centred.
