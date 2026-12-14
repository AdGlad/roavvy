# M274: One Shopify checkout for many designs

Part of [M274–M282](m274-m282-plan.md). ADR-190. Area: `apps/functions`.

## Goal
Add a callable that turns the buyer's whole cart, meaning many designs each
with a quantity, into **one** Shopify cart and one `checkoutUrl`. Nothing
changes for apps already released.

## Design
- **New callable** `createCartCheckout` (onCall, `STOREFRONT_SECRETS`).
  - Input: `{ items: [{ configId: string, quantity: 1..5 }], buyerCountry?: string }`.
  - Limits: 1–10 items, no duplicate configIds, total quantity ≤ 20.
- **Gates**, the same as `createMerchCart`: signed in, `COMMERCE_ENABLED`,
  `assertCommerceAllowed(uid, country)` (ADR-189), the country in the store's
  sold list, and every garment shippable there (`shippingQuote`).
- **Ownership and readiness, checked per item.**
  - `merch_configs/{configId}` exists, belongs to `uid`, and has
    `status != 'ordered'`.
  - It has a variant and print files.
  - Its Printful mockup is present (`frontMockupUrl`), the M269 rule on the
    server.
  - The response names the items that fail any of these, so the app can point
    at them.
- **Lines.**
  - Each design gets one line: `merchandiseId = config.variantGid` with the
    requested quantity, plus the line attribute `_merchConfigId = configId`.
    The leading underscore hides it in checkout.
  - If `config.markFree`, an add-on line with the same quantity and the same
    `_merchConfigId`, built by reusing `buildCartLines` per design.
  - The cart attribute `checkoutSessionId = <new id>`. There is no cart-level
    `merchConfigId`, which marks the multi-item shape.
- **One `cartCreate`** with `@inContext(country)`, through
  `storefrontHeaders(token, buyerIp)` (PR #273).
- **Session record.** Write `users/{uid}/checkoutSessions/{sessionId}` =
  `{items, shopifyCartId, checkoutUrl, country, status:'open', createdAt}`.
  The app watches this record (M279).
- **Quantity.** Store the requested quantity on each merch_config
  (`quantity`), because Printful orders are built from configs (M275).
- **Returns** `{checkoutUrl, sessionId, subtotal: {amount, currencyCode}, notReady: [configId]}`.
- **`createMerchCart` is unchanged** for old apps. It takes a new optional
  flag `prepareOnly: true`: write the config and the mockup but skip the
  Shopify cart, and return `{merchConfigId}`. New apps pass the flag.

## Tests (`__tests__/cartCheckout.test.ts`, pure helpers with deps injected)
- Building lines: 3 designs, one of them mark-free, gives 4 lines with the
  right quantities and attributes.
- Refusals: someone else's config, an ordered config, a missing mockup, an
  unshippable garment, more than 10 items, a quantity over 5, duplicates.
- The session record is written, and the quantity is copied onto each config.
- `createMerchCart` with `prepareOnly` creates no Shopify cart, and without it
  behaves exactly as today. That is the regression test.

## Done when
- The functions test suite is green.
- On dev, a manual call with 2 configs returns one checkoutUrl whose cart has
  2 lines.
- No prod deploy happens until M282.
