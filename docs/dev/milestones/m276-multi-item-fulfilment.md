# M276: Tracking and status for every item in an order

Part of [M274–M282](m274-m282-plan.md). ADR-190. Area: `apps/functions`
(`printfulOrderWebhook`, `fulfilment.ts`).

## Goal
Make M273's fulfilment sync work when one Shopify order, and so one Printful
order, covers several designs.

## Design
- **Find every config for the order.** `printfulOrderWebhook` looks up
  `merch_orders/{shopifyOrderId}` (from M275) to get every configId. Legacy
  orders fall back to today's single-config query.
- **Write the update everywhere.** Status and tracking (`fulfilmentStatus`,
  carrier, tracking number and URL, shipped and delivered times, reason) go to
  `merch_orders/{id}`, to every config, and to every config's cart items.
- **Shopify fulfilment is unchanged.** `fulfillmentCreate` already covers
  every OPEN fulfillment order, so one shipment fulfils all lines.
- **Printful splits shipments.** If a shipment covers only some items
  (`shipment.items`), record tracking only on the configs it includes. The
  order is "Shipped" when every item has shipped and "Partly shipped" before
  that.
- **Firestore index.** Add `merch_orders` with `uid` + `createdAt desc`, for
  M281.

## Tests
- `shipment_sent` for a 3-design order updates all 3 configs and the order
  doc. A split shipment gives "Partly shipped".
- `order_failed` marks all configs. A legacy single-config order behaves
  exactly as today.

## Done when
- On dev, replaying `shipment_sent` for the M275 test order (with
  `order-webhooks.sh replay`) updates both items and the order doc.
- Shopify shows the order fulfilled once.
