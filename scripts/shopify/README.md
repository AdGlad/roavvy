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
| over 1800 g | 10-item rate (cap) |

Rates are Printful quotes for 1–10 Bella+Canvas 3001 tees (variant 4017),
requested in the shop currency (AUD) for each country in the profile's zones.
When a zone holds several countries, it gets the highest rate at each count.
The rate name shows the delivery window, for example "Standard (4–7 business
days)".

### Run

```sh
# Dry run: reads Printful and Shopify, prints current vs. proposed. Changes nothing.
node scripts/shopify/shipping-tiers.mjs prod
node scripts/shopify/shipping-tiers.mjs dev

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
  `PRINTFUL_API_KEY`). The key is never printed.

### Tests

```sh
node --test scripts/shopify/__tests__/*.test.mjs
```

The tier builder (`shippingTiers.mjs`) is pure and unit-tested; the I/O lives
in `shipping-tiers.mjs`.
