# M215 — Printful v2 verification + compatibility matrix

**Phase:** Roavvy Tee v3 (M215–M226, ADR-186, `docs/product/tee-workflow-v3.md`)
**Depends on:** none
**Parallel:** Wave 1 (parallel with M216, M217)
**Status:** Todo
**Size:** S–M

---

## Scope

Prove what Printful accepts **before** changing the server.
- Read Printful's own data for product 12 (Gildan 64000): `GET /v2/catalog-products/12`, `/catalog-variants`, `/mockup-styles`, placements and print areas (front, back, front_large, label_inside, sleeves) and availability by region. Check the 1800×2400 @150 DPI canvas against each placement's print area.
- **Spike:** a v2 draft order (`confirm=false`, dev store) with a `placements` array (front + back layers from signed URLs), on a test-only script `apps/functions/scripts/printful_probe.ts`.
  - Does v2 keep placements now?
  - What does it cost: order estimation for 1 vs 2 placements?
  - Delete the draft afterwards.
- v2 mockup tasks per placement, plus the mockup styles for front-only, back-only and both.
- Output: a **compatibility matrix** at `docs/dev/printful-compatibility.md`, covering zone → placement name → print area → mockup style → extra cost. Record the go/no-go for v2 orders in ADR-186.
- Decide with the owner: stay on Gildan 64000, or switch to Bella+Canvas 3001 (softer; mockups were tuned on it). Make the orderable colour list = the shown colours.

## Definition of done

- [ ] Matrix committed; probe script runs against dev; ADR-186 updated with the v2-orders decision and the price rule for 2 placements.
