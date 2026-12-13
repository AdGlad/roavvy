# M273: Shipped orders get fulfilled in Shopify, with tracking, automatically

The #1027 incident (2026-12-13) showed the gap. We create Printful orders
through the API ourselves, and Printful's Shopify sync is off on purpose (the
M250 duplicates). So nothing told Shopify when a parcel shipped:

- the order stayed "Unfulfilled";
- the customer got no shipping email;
- the app knew only "bought".

## Server

- `printfulOrderWebhook` (onRequest, `apps/functions/src/index.ts`) takes these
  Printful v2 events:
  - `shipment_sent`, `shipment_delivered`, `shipment_returned`;
  - `order_failed`, `order_canceled`, `order_put_hold`, `order_remove_hold`.
- Security: Printful webhooks are unsigned.
  - The URL carries `?t=` with the `PRINTFUL_WEBHOOK_TOKEN` secret, compared in
    constant time. A missing or wrong token gets 401.
  - The payload is never trusted. The order is re-read with
    `GET /orders/{id}` using our store's key, and only that is used.
  - For order-level events, Printful's status must confirm the event.
- Logic lives in `fulfilment.ts`, which is pure and has its deps injected.
  - `shipment_sent` → Shopify Admin GraphQL:
    - `order.fulfillmentOrders`, then one `fulfillmentCreate` over every
      OPEN / IN_PROGRESS fulfillment order;
    - with `trackingInfo {number, url, company}` and `notifyCustomer: true`,
      so Shopify emails the customer;
    - this also covers the mark-free add-on line.
  - Repeats do nothing: no open fulfillment orders, or the same tracking
    number already recorded.
  - `shipment_delivered` records delivery only.
  - Failed, cancelled, on hold or returned:
    - recorded with Printful's reason;
    - logged as `[M273_ALERT]`;
    - nothing is cancelled or refunded automatically.
  - Hold removed → `in_production`.
  - Fields written to the MerchConfig and its cart items:
    - `fulfilmentStatus`, `printfulOrderStatus`, `fulfilmentUpdatedAt`;
    - `carrier`, `trackingNumber`, `trackingUrl`;
    - `shippedAt`, `deliveredAt`, `fulfilmentReason`.
- Shopify Admin access (`shopifyAdmin.ts`):
  - client-credentials grant using `SHOPIFY_CLIENT_ID` (`.env.<project>`) and
    the existing `SHOPIFY_CLIENT_SECRET`;
  - 24 h tokens, cached; Admin API `2026-10`.
- Index: a collection-group override for `merch_configs.shopifyOrderId`
  (`firestore.indexes.json`).
- Registration: `scripts/printful/order-webhooks.sh <dev|prod> register|show`.
  - It sets each event on its own (`POST /v2/webhooks/{event}`), so the default
    URL and `mockup_task_finished` stay untouched.
  - `replay <event> <printfulOrderId>` sends one event to the function. That's
    the backfill, and it is safe because the order is re-read.

## App

My orders (`merch_orders_screen.dart`):

- badge from `fulfilmentStatus`: Being made, Shipped, Delivered, Cancelled,
  Problem; without one, the old status;
- the detail screen shows "Tracking: carrier · number" and a **Track parcel**
  button (shipped or delivered);
- a problem shows "There's a problem with this order — we're on it…".

## Shopify apps (done 2026-12-13)

- Version `m273-fulfilment` adds `read/write_merchant_managed_fulfillment_orders`
  to "Roavvy Dev" (applied automatically) and "Roavvy Firebase" (the owner
  approved it on the roavvy store).
- Prod `SHOPIFY_CLIENT_SECRET` v2 is the app's real secret. v1 was wrong,
  which is why the orders/create HMAC check is bypassed.

## Tests

- `fulfilment.test.ts`:
  - parsing and tracking choice;
  - fulfils every open fulfillment order with tracking and notify;
  - repeats;
  - fulfilled by hand;
  - not our order / not Roavvy;
  - no tracking;
  - delivered;
  - each problem;
  - hold removed;
  - an unconfirmed event.
- `shopifyAdmin.test.ts`: the token request, the cache, errors, the GraphQL
  endpoint.
- `merch_orders_screen_test.dart` group "M273": fields, badges, Track parcel,
  the problem text.
- Live on dev:
  - 401 without a token;
  - `fulfillmentCreate` on dev order #1006 → FULFILLED with tracking, and a
    repeat gave `already`;
  - events replayed through the deployed function.

## Deploy

- Dev: the index, the function, `PRINTFUL_WEBHOOK_TOKEN` and the event
  registration are all done.
- Prod (needs owner approval):
  - create `PRINTFUL_WEBHOOK_TOKEN`;
  - deploy `firestore:indexes` and `functions:printfulOrderWebhook`;
  - `order-webhooks.sh prod register`;
  - `replay shipment_sent 195160303` (#1027) once it ships.
- The app change ships with the next release.

## Follow-ups

- A log-based alert on `[M273_ALERT]` that emails the owner.
- Re-enable the orders/create HMAC check with the correct secret, then rotate
  the prod secret (v2 was shown in chat) and revoke the old one.
