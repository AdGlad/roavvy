# Printful compatibility matrix (M215, ADR-186 decision 4)

Probed on the **dev** Printful store (19154001) on 2026-12-15 with
`scripts/printful/v2-probe.mjs`. Every order was a draft, never confirmed, and
deleted at the end. Costs are Printful's own (AUD, Sydney address, standard
shipping A$10.89 for one item).

The probe builds each order with the functions' own code
(`buildPrintfulOrderBody` for v1, `buildPrintfulOrderBodyV2` +
`submitPrintfulOrderV2` for v2), sends the same real dev print files to both
APIs, and reads both orders back through `/v2/orders/{id}/order-items`.

Re-run it with:

```sh
(cd apps/functions && npm run build)
node scripts/printful/v2-probe.mjs            # all cases, deletes its drafts
node scripts/printful/v2-probe.mjs --only=tee_front_back --keep
```

## Orders: v1 vs v2, same input

| Garment (variant) | Placements sent | v1 `/orders` | v2 `/v2/orders` | v2 kept every placement + file | Same placements as v1 | v1 subtotal | v2 subtotal |
|---|---|---|---|---|---|---|---|
| Tee, Gildan 64000 Black/M (505) | front + back | ok | ok | yes | yes | A$26.70 | A$26.70 |
| Tee | front + label_outside (mark) | ok | ok | yes | yes | A$22.85 | A$22.85 |
| Tee | front only (mark-free) | ok | ok | yes | yes | A$17.85 | A$17.85 |
| Tee | front + **label_inside** (M302) | **refused**: "Unsupported file type: label_inside" | ok | yes | — | — | **A$20.84** |
| Tank 857 Black/M (22546) | front + back | ok | ok | yes | yes | A$26.20 | A$26.20 |
| Tank | front + label_inside (the tank's mark label) | **refused**: "Unsupported file type: label_inside" | ok | yes | — | — | A$18.45 |
| Micro-rib 780 Black/M (20145) | front + back | ok | ok | yes | yes | A$34.25 | A$34.25 |
| Micro-rib | front + label_outside (mark) | ok | ok | yes | yes | A$29.25 | A$29.25 |
| Multi: tee ×2 (front+back) + tank (front+label_inside) | — | **refused** (the tank's label_inside) | ok | yes | — | — | A$71.85 (shipping A$14.69) |

Tee placement extras over the front-only A$17.85: back +A$8.85,
label_outside +A$5.00, label_inside +A$2.99.

## What else the probe proved

- **Same ids across APIs.** A v2-created order has one id that v1 also uses:
  `GET /orders/{id}` and `GET /orders/@{external_id}` (v1) both return it, with
  the same item ids as v2's `order_items`. So `findPrintfulOrderId`, the M250
  Shopify-sync duplicate check, the `printfulItems` parcel mapping and the
  fulfilment webhook (which re-reads with v1) work unchanged for v2 orders.
- **The variant id is the same number.** v1 `variant_id` = v2
  `catalog_variant_id` for every garment (505, 22546, 20145).
- **Idempotency.** A second `POST /v2/orders` with the same `external_id` is
  refused (HTTP 400, "external_id must be unique per store"), which
  `normalizeV2CreateResponse` maps to v1's `OR-13`.
- **Packing slip and gift** survive under `customization`
  (`custom_order_id`, `message`, `email`, `store_name`, `logo_url`, `gift`).
- **v2 is asynchronous.** Right after the POST the order reads with no
  placements and costs `calculating`; 0–8 s later every placement is there.
  Once (the first front+back run; two re-runs were fine) costs read `done` with only the front priced (A$17.85
  for front+back) and corrected themselves seconds later. The old note in
  index.ts ("v2 silently discards placements", 2026-06-24) was a read made
  before Printful had processed the order. `confirmPrintfulV2Order` therefore
  waits for both the cost calculation and every item's placements before it
  confirms.
- **Positions.** v1 orders store no layer position (Printful fills the print
  area). v2 orders store the fitted area: front/back = the whole print area
  (tee 12×16, tank back 10×12, rib 7×8 in); label_outside 3×3 in;
  tee label_inside 1.13×1.13 in at left 0.935 (Printful's inside-label box on
  the 64000); tank label_inside 1.99×0.75 in. The files themselves are the
  same bytes and URLs.
- **Webhooks are per store, not per API.** The dev store's webhook config
  (`GET /v2/webhooks`) registers shipment_sent / shipment_delivered /
  shipment_returned / order_failed / order_canceled / order_put_hold /
  order_remove_hold once for the store, and `printfulOrderWebhook` already
  parses the v2 event format (`data.order.id`), then re-reads the order with
  v1 `GET /orders/{id}`, which works for v2 orders (above). A real shipment
  event for a v2 order has not been seen yet (drafts never ship).

## End to end on dev (M219)

`shopifyOrderCreated` deployed to roavvy-dev with `PRINTFUL_ORDERS_V2=true`.
A synthetic Shopify **test** order with three probe designs (tee one-side,
tee front+back, tank one-side) produced one v2 **draft**
(`merch_orders.printfulApi = 'v2'`, status `submitted`, three
`printfulItems`), with:

| Item | Variant | Placements |
|---|---|---|
| tee one-side | 567 | front + label_outside |
| tee front+back | 567 | front + back (no label: the mark is in the back file) |
| tank one-side | 22546 | front + label_inside |

Subtotal A$68.00 (= 22.85 + 26.70 + 18.45), packing slip `ROAVVY-99215`, the
v1 lookup by external id found it, and the item ids matched
`merch_orders.printfulItems`. The draft and the probe Firestore docs were
deleted afterwards.

## Not verified

- `POST /v2/orders/{id}/confirmation` — never called (it would print and
  ship). Its path and the wait-then-confirm logic are covered by unit tests
  with a fake Printful only.
- A real shipment/cancel webhook for a v2-created order.
