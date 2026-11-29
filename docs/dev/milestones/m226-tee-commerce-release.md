# M226 — Release: Roavvy Tee live

**Phase:** Roavvy Tee v3 (M215–M226, ADR-186, `docs/product/tee-workflow-v3.md`)
**Depends on:** M216–M225
**Parallel:** Wave 4
**Status:** Todo
**Size:** M + owner

---

## Scope

- Prod flags: server `COMMERCE_ENABLED=true` (prod), Remote Config `studio_v2_fulfilment_enabled=true`, `PRINTFUL_ORDERS_V2` per the M219 result, build with `ROAVVY_COMMERCE=true`.
- Store copy and screenshots (Tees), privacy/terms for purchases, support email for order problems.
- Monitoring: function error alerts, failed-order alert, mockup timeout rate, conversion funnel (entry → design → review → cart → paid).
- Kill switch tested (Remote Config `commerce_enabled=false` hides everything instantly).

## Definition of done

- [ ] A real paid order delivered; monitoring live; App Store build submitted.
