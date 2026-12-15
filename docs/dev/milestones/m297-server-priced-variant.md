# M297: The server picks the priced variant; one price table

Part of [M295–M301](m295-m301-plan.md). ADR-192. Area: `apps/functions/src/`
(`garments.ts`, `cartCheckout.ts`, `index.ts` `createMerchCart` /
`getMerchPrices`, new `pricedVariant.ts`).

**Status: built and deployed to dev (createCartCheckout, createMerchCart,
getMerchPrices), 2026-12-15; PR pending review.** Change from the design above,
agreed for rollout safety: where the env has no `variants.<env>.json` (prod until
M296 is applied there) or the map lacks a combination (logged), the cart uses the
existing variant, exactly as before; only a design with no variant at all is
refused. `getMerchPrices` adds top-level `currency`, `garments` and `markFree`
(no `tshirtFromPrice`; the app formats it in M298).

## Goal
Every checkout charges the schedule price for what is actually printed,
whatever app version made the design.

## Design
- **`sides(config)`:**
  - `both` when both front and back print files exist, otherwise `one`.
  - The Roavvy mark's label doesn't count as a side.
  - Never taken from the request.
- **`pricedVariantGid(garment, colour, size, sides, env)`:** looked up in
  `variants.<env>.json` (M296). The existing variant id or key from the app
  resolves to (garment, colour, size), through the current GID maps
  (`TANK_STORE_GIDS`, tee GIDs).
- **Used by:**
  - `createCartCheckout` (each line);
  - `createMerchCart` legacy mode (1.1.x carts);
  - `createMerchCart({prepareOnly})`, whose `totalPrice` is the priced
    variant × quantity, plus mark-free.
- **Printful item unchanged:** the Printful variant still comes from colour
  and size. The new Shopify variants map to the same Printful variant.
- **The mark and the artwork are unchanged** (plan §The Roavvy mark and the
  artwork). Pricing only picks the Shopify variant. `printfulOrderFiles`,
  the print files and the mockup request are untouched. A test asserts the
  Printful item's files are identical before and after. Moving the mark to
  the inside label is phase 2 (M302).
- **`getMerchPrices`** returns, from the Storefront API with
  `@inContext(country)`:
  ```json
  { "currency": "AUD",
    "garments": { "tee": { "one": {"S":"39.99",...,"2XL":"44.99"}, "both": {...} }, "tank": {...}, "rib": {...} },
    "markFree": "5.00",
    "tshirtFromPrice": "A$39.99" }
  ```
  The old fields stay, for 1.1.x and 1.2.0 apps, filled with the
  front-and-back price.
- **Guards:**
  - A missing variant for a combination returns `failed-precondition`
    ("This option isn't available"), never a wrong price.
  - Startup validation logs any combination the map lacks.

## Tests
- `sides`: front only, back only, both, and label only (one side).
- Resolution from legacy GIDs and keys.
- Checkout lines carry the priced variant.
- prepareOnly total.
- The price table's shape.
- A missing combination is refused.

## Acceptance
On dev, a 1.2.0 app's front-only tee checks out at A$39.99, and the same
design with a back print at A$49.99, with no app change.
