# M218 — Printful placement + mockup correctness, webhook security

**Phase:** Roavvy Tee v3 (M215–M226, ADR-186, `docs/product/tee-workflow-v3.md`)
**Depends on:** M215
**Parallel:** Wave 2
**Status:** Todo
**Size:** M

---

## Scope

Server `apps/functions`:
- **Fix full-front:** `front` must pass the full-canvas file through. The 3.5″ chest compositing applies only to the legacy base64 path. Zone → placement from the M215 matrix (`front`, `back`, chest zones baked into pixels; label_inside if adopted).
- **Mockups per layout:** build mockup-task placements and styles from the request's faces/zones, not the fixed front-logo + back.
- **Pricing:** apply the M215 rule (e.g. a Shopify "+ back print" line item or a separate variant set). The client shows the right total.
- **Security:** enforce Shopify HMAC (remove the TEMP bypass). Verify the Printful webhook signature (v2 webhook secret, `PRINTFUL_WEBHOOK_SECRET` already exists). Reject unsigned requests.
- Jest tests for `shopifyOrderCreated`, `printfulMockupWebhook` and the mockup/placement builders (currently untested).

## Definition of done

- [ ] Every PrintLayout zone produces a correct print file + mockup on dev; the HMAC/signature tests fail closed; jest green.
