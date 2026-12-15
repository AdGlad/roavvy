# M219 — Orders on Printful v2 + order status in the app

**Phase:** Roavvy Tee v3 (M215–M226, ADR-186, `docs/product/tee-workflow-v3.md`)
**Depends on:** M215 (go), M218
**Parallel:** Wave 3
**Status:** v2 orders built, on dev (2026-12-15); order-status UI not started
**Size:** M

---

## Scope

- If M215 is a go: build v2 order creation (`source: catalog`, `placements[].layers[]`, draft → confirm) behind the server flag `PRINTFUL_ORDERS_V2`, with v1 kept as the fallback. Keep idempotency (`external_id`, OR-13 equivalent).
- Printful order webhooks (`order_created`, `package_shipped`, `order_failed`, `order_canceled`) → `merch_configs` status + tracking URL.
- App Orders screen shows Printing / Shipped (tracking link) / Problem. A push notification on shipped (existing notification service).

## Definition of done

- [ ] A dev order goes through v2 end to end; status updates reach the app; v1 fallback is tested.

## Status (2026-12-15)

**v2 order creation: built, on dev.** Order status in the app and the
shipped push are not part of this change.

- `PRINTFUL_ORDERS_V2` (`defineBoolean`, env.ts, default false): `true` in
  `.env.roavvy-dev`; prod's file does not set it, so prod stays on v1.
- `buildPrintfulOrderBodyV2` (orderPipeline.ts) is built from the same
  `printfulOrderFiles` list as the v1 body: same files, placements, label
  rule (mark label only without a back; label from garment_placements.json),
  external id, recipient, packing slip and gift (under `customization`).
- `submitPrintfulOrderV2` (printfulV2.ts): `POST /v2/orders` (always a
  draft); confirms with `POST /v2/orders/{id}/confirmation` only when
  `printfulShouldConfirm` (the v1 rule: prod + PRINTFUL_CONFIRM_ORDERS + not a
  test order), after Printful has processed the placements and costs; a
  failed confirmation is retried once, then recorded
  (`merch_orders.printfulConfirmError`) and alerted. The response is
  normalised to the v1 shape; v2's duplicate external_id → OR-13; on a
  duplicate with confirm on, an existing draft is confirmed (crash healing).
- Unchanged: claimOrder, findPrintfulOrderId (v1 lookup finds v2 orders),
  M250 duplicate-cancel, partial failure, fulfilment webhooks (store-level
  v2 events; re-read with v1 works for v2 ids), print files, marks, mockups.
- Tests: `printfulV2.test.ts` (v1⇔v2 payload parity for one-side,
  front+back, mark-free, back-only, tank, rib, multi-item; normalisation;
  submit/confirm; the flag) and v2 cases in `orderPipeline.test.ts`.
- Dev: `shopifyOrderCreated` deployed to roavvy-dev; a synthetic Shopify
  test order with three designs made one v2 draft with the right placements
  (see `docs/dev/printful-compatibility.md`), then was cleaned up.

**To turn v2 on in prod:** add `PRINTFUL_ORDERS_V2=true` to
`apps/functions/.env.roavvy-prod`, deploy `shopifyOrderCreated` to
roavvy-prod, then watch the first real order: Printful dashboard shows it
confirmed (not draft) with the right placements, and no `[M273_ALERT]`
"NOT confirmed" log. To roll back: set it to false (or remove it) and
redeploy.
