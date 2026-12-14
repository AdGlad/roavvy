# M275: A multi-line Shopify order becomes one Printful order

Part of [M274–M282](m274-m282-plan.md). ADR-190. Area: `apps/functions`
(`shopifyOrderCreated`, `printfulOrder.ts`).

## Goal
When a paid Shopify order holds several designs, send Printful **one** order
with one item per design. Printful then ships them together and bills
first-plus-additional shipping.

## Design
- **Two order shapes** are recognised by `parseOrderDesigns(order)`, which
  returns `[{configId, quantity}]`:
  1. **Multi (new):** line items whose `properties` include `_merchConfigId`.
     Lines are grouped by configId. The tee line gives the quantity; the
     mark-free add-on line gives none.
  2. **Legacy (1.1.x apps):** the cart-level `note_attributes.merchConfigId`,
     with the quantity from the config. This is today's path, unchanged.
- **One Printful order.**
  - Load every config, then refresh its signed print-file URLs.
  - `items = configs.flatMap(c => printfulOrderItems(c.variant, qty, c.files))`.
  - `external_id = shopifyOrderId`, and the recipient comes from the Shopify
    shipping address, as today.
  - `printfulOrderItems` is already per design, so it needs only a loop.
- **Record per order.** Write a new doc `merch_orders/{shopifyOrderId}` =
  `{uid, shopifyOrderId, orderName, configIds, printfulOrderId, status, country, createdAt}`.
  Each config gets `status:'ordered'`, `shopifyOrderId`, `printfulOrderId`
  and `orderGroupId = shopifyOrderId`.
  `markCartItemsPurchased` runs for every config, and the checkout session is
  marked `paid`.
- **Idempotency.** Skip if `merch_orders/{id}.printfulOrderId` is already set,
  or if every config already has a printfulOrderId. Keep the current
  duplicate-cancel step for the Printful Shopify sync.
- **Partial failure.**
  - If one config's print file can't be fetched or is invalid, submit the
    other items.
  - Mark that config `designStatus:'print_file_error'` and log
    `[M273_ALERT] partial order`, naming the Shopify order and the config.
  - If none are valid, record the failure on every config, as today.
  - Nothing is refunded automatically.
- **Ownership.** Every config must belong to the same uid. A config that
  doesn't, or doesn't exist, is skipped with an alert and never sent to
  Printful.

## Tests
- `parseOrderDesigns` covers the multi shape, the legacy shape, a mark-free
  add-on line, and a line without the attribute (ignored).
- Building the Printful payload: 3 configs give 3 items with the right files
  and quantities.
- Idempotency (the webhook fires twice), partial failure, and a config from a
  different uid.
- The legacy order regression test gives exactly the payload it gives today.

## Done when
- On dev, a Shopify test order with 2 designs (one tee, one tank) creates
  **one** Printful draft order with 2 items.
- Printful's draft shows one shipment, and its shipping cost equals the
  2-item rate.
