# M236 — A different design on the front and the back

**Goal (owner):** on the tee design screen, choose a different design for the front and the back.

## Behaviour
- When the print layout prints **both faces** (Crest + back, Front + back, Front + neck, or a custom pair of zones), a **Front design | Back design** switch appears above the design row. The row then picks the design for that face, and the shirt turns to show it.
- By default both faces print the same design. Choosing the same design for the front as for the back puts it back to one design.
- A new **back** design keeps the front as it was and keeps the arranged layout. Before, changing design reset the layout to that design's default.
- If the layout drops to **one face**, that face keeps the design chosen for it, and it becomes the tee's only design.
- The title names both designs, back first: "Torn Flag + Passport Stamp · Japan" (also the cart and order title).
- **Buy again** saves `frontPackId` in `teeDesign`, and the order reopens with both designs. The id is resolved lazily, because a design that needs a trip is only offered once the trips have loaded. If a saved front design is no longer offered, the tee falls back to one design.

## Implementation
- No pipeline change was needed: `GarmentDesign(front:, back:)`, `renderPrintFiles` (`c.frontFace` / `c.hero`) and `TeeSidesPreview.backRecipe` already handled separate recipes per face.
- `buildSignatureTeeCartRequest(frontTee:)` ignores the front design when the layout leaves the front blank.
- `TeeReorder.frontPackId` and `designRef(frontPackId:)` are added. The server's `sanitizeTeeDesign` keeps the extra field unchanged, so there is no functions change.
- Tests: `test/features/studio_v2_commerce/m236_front_back_designs_test.dart`.
