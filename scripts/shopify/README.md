# scripts/shopify

## shipping-tiers.mjs (M277)

Shopify's Basic plan can't ask Printful for a live shipping rate. Instead, the
**"Roavvy apparel"** delivery profile charges by weight, and every apparel
variant weighs exactly **200 g** in Shopify. That turns the cart weight into
an item counter:

| Cart weight | Charged as |
|---|---|
| 0–200 g | Printful's 1-item STANDARD rate |
| 201–400 g | 2-item rate |
| … | … |
| 1601–1800 g | 9-item rate |
| over 1800 g | 10-item rate (cap; the highest of the ten quotes if that is higher) |

Rates are Printful quotes for 1–10 Bella+Canvas 3001 tees (variant 4017),
requested in the shop currency (AUD) for each **sold** country: the
Storefront's Markets countries (as `getShippingQuote` reads them) that sit in
a "Roavvy apparel" zone, or `--countries=AU,GB,NZ`. When a zone holds several
sold countries, it gets the highest rate at each count; unsold countries in
the same zone get the same tiers.

Printful's rate does not always rise with the count (AU, 2026-12-14: 9 items
A$26.09, 10 items A$24.39). Each tier still charges Printful's rate for its
count, and the script prints a NOTE for every such dip.
The rate name shows the delivery window, for example "Standard (4–7 business
days)".

### Run

```sh
# Dry run: reads Printful and Shopify, prints current vs. proposed. Changes nothing.
node scripts/shopify/shipping-tiers.mjs prod
node scripts/shopify/shipping-tiers.mjs dev
node scripts/shopify/shipping-tiers.mjs prod --countries=AU,GB,NZ   # quicker: just these

# Apply (owner approval only). Asks you to type the store domain first.
node scripts/shopify/shipping-tiers.mjs prod --apply
```

`--apply`:
1. moves every apparel variant (tee, tank, micro-rib tank) into "Roavvy apparel";
2. sets every apparel variant's weight to 200 g;
3. sets the mark-free add-on to `requiresShipping: false`;
4. replaces each apparel zone's method definitions with the 10 tiers.

After the first apply, delete the now-empty "Printful: Tshirts" profile in
Shopify admin, and check a checkout with 1 tee, 2 tees, and tee + tank (don't pay).

### When to run it

- **Whenever Printful changes its shipping prices**: dry run, compare, then apply.
- When a new apparel product is added to the store (it needs the 200 g weight
  and the apparel profile).
- When the profile's zones (countries) change.

### Prerequisites

- Shopify CLI ≥ 3.x authenticated for the store:
  `shopify store auth -s z8utts-zq.myshopify.com --scopes read_shipping,write_shipping,read_products,write_products,read_inventory,write_inventory`
  (dev: `roavvy-dev.myshopify.com`).
- `gcloud` access to the `PRINTFUL_API_KEY` secret in `roavvy-<env>` (or set
  `PRINTFUL_API_KEY`), and to `SHOPIFY_STOREFRONT_TOKEN` for the Markets
  countries (or set it; without it the script falls back to every country in
  the profile's zones, which is ~50 countries and takes several minutes).
  Secrets are never printed.

### Tests

```sh
node --test scripts/shopify/__tests__/*.test.mjs
```

The tier builder (`shippingTiers.mjs`) is pure and unit-tested; the I/O lives
in `shipping-tiers.mjs`.

## apply-pricing.mjs (M296, ADR-192)

Adds the product option **Print** ("Front & back" for the existing variants,
"One side" new) to the tee, tank and micro-rib, and prices every variant from
`apps/functions/src/pricing/pricing.json`. New variants copy their sibling:
200 g, not tracked, same locations, requiresShipping, taxable, inventory
policy, SKU + `-1S`, and go into the "Roavvy apparel" delivery profile. It
writes `apps/functions/src/assets/shopify/variants.<env>.json`, which the
functions read to pick the priced variant (M297).

```sh
node scripts/shopify/apply-pricing.mjs dev            # dry run (read-only)
node scripts/shopify/apply-pricing.mjs dev --apply    # type the store domain to confirm
node scripts/pricing/check-margins.mjs                # schedule vs live Printful costs
node --test scripts/shopify/__tests__/*.test.mjs scripts/pricing/__tests__/*.test.mjs
```

Re-running changes nothing. Scopes: `read_products,write_products,read_inventory,write_inventory,read_shipping,write_shipping`.
Prod needs owner approval (M301); until then prod has no `variants.prod.json`
and the functions keep using the existing variants.
