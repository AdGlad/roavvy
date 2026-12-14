# M277: Shipping calculated at checkout, with the multi-item saving

Part of [M274–M282](m274-m282-plan.md). ADR-190. Area: Shopify admin
configuration (dev store first, then prod with owner approval), plus a new
`scripts/shopify/shipping-tiers.mjs`.

## Problem (prod, 2026-12-14)
- **Two profiles.** The tee is in "Printful: Tshirts" and the tanks are in
  "Roavvy apparel", so a mixed cart pays **two** shipping fees.
- **Flat rates.** Each profile charges a flat rate per order, whatever the
  number of items.
- **Printful's real cost is first item plus each extra item.** AU A$10.89 +
  A$1.90, GB £3.53 + £1.01, NZ NZ$13.19 + NZ$2.30.
- **No live carrier rates** on the Basic plan.

## Design (default: weight tiers that mirror Printful)
1. **One apparel profile.** Move the tee, the tank and the micro-rib tank into
   "Roavvy apparel" (`deliveryProfileUpdate`, `variantsToAssociate`). The
   "Printful: Tshirts" profile is left empty, and the owner deletes it.
2. **Every apparel variant weighs 200 g in Shopify.** This weight is only an
   item counter, not Printful's real weight (`productVariantsBulkUpdate`,
   `inventoryItem.measurement.weight`). The mark-free add-on variant is set
   to `requiresShipping: false`, so it adds no weight.
3. **Per-zone weight-tier rates (AU, GB, NZ):**
   - "Standard" for 0–0.2 kg is the 1-item rate;
   - 0.2–0.4 kg is the 2-item rate, and so on up to 10 items;
   - one more tier above that is capped at the 10-item rate.
   Rates are in AUD, from Printful quotes requested with `currency: AUD` for
   each destination, so the converted GB and NZ amounts match what Printful
   bills. The rate name shows the delivery window, for example "Standard
   (4–7 business days)".
4. **The script** `scripts/shopify/shipping-tiers.mjs <dev|prod> [--apply]`:
   - queries Printful `/shipping/rates` for 1–10 tees per sold country (from
     Storefront localization);
   - prints the tier table and the difference from the current Shopify rates;
   - with `--apply`, replaces the zone's method definitions through
     `deliveryProfileUpdate` (the CLI auth has `write_shipping`).
   It is safe to re-run when Printful changes its prices.
5. **The shipping policy text** (Settings → Policies) gains "Order several
   items together and pay less shipping: each extra item adds only a small
   amount."

## Alternative (owner decision)
Upgrade to Advanced, or buy the carrier-calculated add-on, and register a
carrier service (a `shopifyShippingRates` onRequest) that returns Printful's
live rate for the real items. It is exact, and handles size and weight
differences, but adds a monthly cost and a callback in the checkout path.

## Tests
- The script has a pure tier builder: input `{country: [rate1..rate10]}`,
  output Shopify method definitions. It's unit-tested in
  `scripts/shopify/__tests__`.
- A dry run against prod prints the plan without changing anything.

## Done when
- **Dev:** a checkout with 1 tee, 2 tees, and tee + tank (AU address) shows
  one shipping line equal to Printful's 1- and 2-item rates (±1 cent of FX).
- **Prod:** applied only after the owner approves, and checked the same way
  with checkouts that aren't paid.
