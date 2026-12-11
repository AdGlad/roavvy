# M270: Ship-to country, shipping cost, delivery time, and no unshippable orders

From the shipping review (2026-12-11): the prod store sells to 49 countries
and charges Printful's own rates there (customers pay ~1.7% less than Printful
charges, an FX gap). But the app let anyone design and add to cart wherever
they were, the racerback can't ship to Ukraine though the store sells it
there, and nothing showed shipping or delivery time before Shopify's checkout.
Full table: `~/Desktop/roavvy-review/shipping-by-country.csv`.

## Server

- `apps/functions/src/shippingQuote.ts`, callable `getShippingQuote
  {countryCode}` returns `{country, sold, currency, dutiesMayApply,
  garments: {tee|tank|rib: {ships, rate, currency, minDays, maxDays}},
  soldCountries}`.
  - `sold` / `soldCountries`: Shopify Storefront
    `localization.availableCountries` (follows Markets; cached 1 h).
  - Per garment: Printful `POST /shipping/rates` for Black / M (cached 6 h);
    a refusal (400) means it doesn't ship there.
  - `dutiesMayApply`: outside the EU, UK, US, AU, NZ, CA and JP.
- `createMerchCart` refuses (`failed-precondition`) a country the store
  doesn't sell to, or a garment Printful can't ship there, before anything is
  written or charged. A lookup failure doesn't block the order.

## App

- Ship-to country (`shipToCountryProvider`): the phone's region until the
  traveller picks one in "Ship to … ▾" (searchable, every country; ones not
  sold marked "Not shipping here yet"); remembered. Prices and the cart order
  use it.
- The tee page's bar: "A$29.99 + A$7.69 shipping", "Size M · Ship to
  Germany ▾", "Arrives in about 3–6 days" (and "import tax may apply").
  Not sold there, or this garment can't go there: the reason in red and Add
  to cart off; the other garments stay available.
- The checkout screen's order details: "Shipping: Calculated at checkout".

## Owner steps (Shopify admin)

1. Markets → International: add countries; Shipping and delivery → the
   apparel profile: a zone for them with Printful-calculated rates.
2. Markets → International → local currencies (needs Shopify Payments).
3. Settings → Policies → Shipping policy: the drafted paragraph.

## Tests

- Functions `shippingQuote.test.ts`: sold country with rates and days; not
  sold; racerback to Ukraine; cache; rate parsing; duties.
- App `m252_tank_screen_test.dart` group "M270": shipping, delivery and
  country shown, the order carries the ship-to; not sold disables Add to
  cart; racerback to Ukraine off, tee on; import tax flagged; changing the
  country re-quotes.

## Deploy

Functions: dev deployed with this change; prod needs owner approval.
