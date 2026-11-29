# M219 — Orders on Printful v2 + order status in the app

**Phase:** Roavvy Tee v3 (M215–M226, ADR-186, `docs/product/tee-workflow-v3.md`)
**Depends on:** M215 (go), M218
**Parallel:** Wave 3
**Status:** Todo
**Size:** M

---

## Scope

- If M215 is a go: build v2 order creation (`source: catalog`, `placements[].layers[]`, draft → confirm) behind the server flag `PRINTFUL_ORDERS_V2`, with v1 kept as the fallback. Keep idempotency (`external_id`, OR-13 equivalent).
- Printful order webhooks (`order_created`, `package_shipped`, `order_failed`, `order_canceled`) → `merch_configs` status + tracking URL.
- App Orders screen shows Printing / Shipped (tracking link) / Problem. A push notification on shipped (existing notification service).

## Definition of done

- [ ] A dev order goes through v2 end to end; status updates reach the app; v1 fallback is tested.
