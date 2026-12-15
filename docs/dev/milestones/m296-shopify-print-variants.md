# M296: Shopify catalogue, a "Print" option priced from the schedule

Part of [M295–M301](m295-m301-plan.md). ADR-192. Area: `scripts/shopify/apply-pricing.mjs`,
the Shopify dev and prod stores.

**Status: dev applied (2026-12-15): tee 50, tank 84, rib 72 variants, all priced;
Storefront carts verified for every garment × (M/XS, 2XL) × sides; re-run is a
no-op; `variants.dev.json` committed. The 103 new variants were moved into
"Roavvy apparel" by the script. Prod: dry run only — awaiting owner approval (M301).**
Implementation note: the option is created with `LEAVE_AS_IS` and "Front & back",
then the One side variants are made with `productVariantsBulkCreate` so they copy
their sibling's settings (rather than `variantStrategy: CREATE`).

## Goal
Shopify can charge exactly the schedule's price for any garment, size and
number of printed sides.

## Scope
- **`apply-pricing.mjs <dev|prod> [--apply]`.** It's dry-run by default.
  `--apply` asks for the store domain to be typed (the same as
  `shipping-tiers.mjs`).
  1. For "Roavvy Travel Tee", "Roavvy Travel Tank" and "Roavvy Micro-Rib
     Tank": add product option **Print** with values **Front & back** and
     **One side** (`productOptionsCreate` with `variantStrategy: CREATE`).
     The existing variants become "Front & back".
  2. Create the "One side" variant for every colour and size.
  3. Set every variant's price from `pricing.json`
     (`productVariantsBulkUpdate`).
  4. Copy each new variant's settings from its sibling:
     - weight 200 g, the shipping-tiers counter (M277);
     - not tracked and Shop location only (M277 fix);
     - SKU suffix `-1S`;
     - `requiresShipping`.
  5. Keep the products on the **Roavvy Headless** publication only.
  6. Write `apps/functions/src/assets/shopify/variants.<env>.json`: for each
     garment × colour × size × sides, the variant GID. The server reads it
     (M297).
- **Dry run** prints the plan: variants to add, price changes old → new,
  and checks (weights, publication, inventory).
- **Order:** dev first, then the owner reviews checkout prices on the dev
  store, then prod with approval (M301).
- **Printful sync:** the new variants have no Printful sync variant. That's
  fine, because orders go through the API. Confirm Printful's Shopify app
  doesn't import them (M250); mark them ignored if it does.

## Acceptance
- On dev:
  - every product has 2× its variants, all priced per the schedule;
  - a Storefront cart with each (garment, size, sides) shows the schedule
    price;
  - shipping is unchanged for 1 to 3 items.
- Running it again changes nothing.
