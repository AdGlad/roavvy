# M229 — Separate backend secrets and stores per environment

**Phase:** Dev/Prod environments (M227–M233, ADR-187)
**Depends on:** —
**Parallel:** Wave 1 (parallel with M227, M230)
**Status:** Todo
**Size:** M

---

## Scope

Today **dev and prod Functions share one gitignored `.env`**, so dev uses the **same Shopify store and Printful key as prod**: a dev test order could print and ship for real.
- Move secrets to **Secret Manager per project** (`defineSecret`): `SHOPIFY_*`, `PRINTFUL_API_KEY`, `PRINTFUL_WEBHOOK_SECRET`.
- Dev points at a **Shopify development store** plus a **separate Printful store** (or the prod Printful key with orders forced to `confirm=false` drafts in dev, enforced by an `IS_DEV` param).
- Webhooks are registered per environment URL (Shopify `orders/create` and Printful mockup/order webhooks → dev or prod function URLs).
- Non-secret params stay in `.env.roavvy-dev` / `.env.roavvy-prod` (`COMMERCE_ENABLED`, `PRINTFUL_CONFIRM_ORDERS`).
- **Security clean-up:**
  - `firebase.json` contains the **Facebook app secret in git**: remove it and rotate it in Meta.
  - Check that the committed `firebase_options.dart` holds only public keys (expected) and that API keys are restricted by bundle ID in Google Cloud.
- **Owner:** create the Shopify dev store and the Printful dev store, and rotate the Facebook secret.

## Definition of done

- [ ] Dev functions cannot reach the prod store or create confirmed Printful orders (test); no secrets in git.
