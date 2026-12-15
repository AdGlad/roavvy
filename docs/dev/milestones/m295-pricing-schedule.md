# M295: The pricing rule and schedule, as data

Part of [M295–M301](m295-m301-plan.md). ADR-192. Area: `apps/functions/src/pricing/`,
`scripts/shopify/`.

**Status: built (2026-12-15), PR pending review.** `pricing.json`, `pricing.ts`
(+ `src/__tests__/pricing.test.ts`), `scripts/pricing/check-margins.mjs` and
`pricingRules.mjs` (+ node tests). Live check passes. Notes: margins are rounded
down to the cent (the plan's table rounds, so a few cells read 1¢ lower);
Heather Grey tees are in Printful's cheaper tier (A$14.75 / A$17.75), so the
colour-tier check fails only on a colour that turns *dearer*, and notes cheaper ones.

## Goal
One file says what every option costs the buyer. A check proves each price
covers Printful's live cost with the agreed margin.

## Scope
- **`apps/functions/src/pricing/pricing.json`**, the single source:
  ```json
  {
    "version": 1,
    "currency": "AUD",
    "rule": { "gst": 1.10, "tidy": [4.99, 9.99],
              "floorMargin": 15.00, "floorPercent": 0.30,
              "exceptions": { "tee.one": "13.00 until M302" },
              "cardFee": { "percent": 0.029, "fixed": 0.30 } },
    "markFree": "5.00",
    "garments": {
      "tee":  { "printful": 12,  "sizes": { "S-XL": {"one": "39.99", "both": "49.99"}, "2XL": {"one": "44.99", "both": "54.99"} } },
      "tank": { "printful": 857, "sizes": { "XS-XL": {"one": "39.99", "both": "49.99"}, "2XL": {"one": "44.99", "both": "54.99"} } },
      "rib":  { "printful": 780, "sizes": { "XS-XL": {"one": "49.99", "both": "59.99"}, "2XL": {"one": "54.99", "both": "64.99"} } }
    }
  }
  ```
  Prices are written out, not computed at run time, so a price changes only
  by a reviewed commit.
- **`pricing.ts`:**
  - Pure helpers:
    - `tidyUp(amount)`;
    - `minimumPrice(cost)` = tidyUp(max((cost×1.10 + 0.30 + 15) / 0.971,
      (cost×1.10 + 0.30) / 0.671));
    - `margin(retail, cost)`;
    - `priceFor(garment, size, sides)`.
  - Tests cover the ladder (33.38→34.99, 42.73→44.99, 49.93→49.99,
    50.00→54.99) and the minimums: front-and-back tee A$26.70 → A$49.99,
    one-side tank A$18.45 → A$39.99.
- **`scripts/pricing/check-margins.mjs`:**
  - Reads `pricing.json`.
  - Fetches Printful v2 catalog prices in AUD (variants, plus placement
    prices for the second area and the labels).
  - For every garment × stocked colour × offered size × sides, computes the
    cost, including the mark's label for one side, and the rule price.
  - Prints a table: cost, rule price, schedule price, margin.
  - Exits non-zero when a schedule price is below the floor, or when a
    stocked colour has moved to a different Printful tier.
- **Owner decisions** (plan §Decisions) are recorded in the file's header
  comment.

## Acceptance
- On live data, `check-margins` reproduces the plan's schedule table and
  passes.
- Unit tests for the helpers.
