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

## Progress (code part, branch feat/m229-backend-secrets)

**Done in code:**
- **`apps/functions/src/env.ts`:** every backend setting is now a `firebase-functions/params` param.
  - Secrets (`defineSecret`, Secret Manager per project): `SHOPIFY_STOREFRONT_TOKEN`, `SHOPIFY_CLIENT_SECRET`, `PRINTFUL_API_KEY`. Each is bound with `secrets: [...]` only on the functions that use it:
    - `getMerchPrices`: storefront token.
    - `createMerchCart`: storefront token and Printful key.
    - `shopifyOrderCreated`: client secret and Printful key.
  - Non-secret params, set in the committed `.env.roavvy-dev` / `.env.roavvy-prod`: `SHOPIFY_STORE_DOMAIN`, `ROAVVY_ENV`, `PRINTFUL_CONFIRM_ORDERS`, `ROAVVY_LOGO_URL`, and the existing `COMMERCE_ENABLED`.
  - `dotenv.config()` is removed, so the shared gitignored `.env` is no longer read at runtime.
  - Unused and not migrated: `SHOPIFY_CLIENT_ID` (no code reads it), and `PRINTFUL_WEBHOOK_SECRET`, because Printful v2 mockup webhooks have no signature.
- **Dev guard, which fails closed:**
  - The environment counts as prod only when the project is `roavvy-prod` **and** `ROAVVY_ENV=prod`.
  - `printfulOrderUrl()` returns a confirmed order only in prod, for a non-test Shopify order, with `PRINTFUL_CONFIRM_ORDERS=true`. Every other case is `?confirm=false`.
  - Outside prod, `allowedShopifyStoreDomain()` refuses `roavvy.myshopify.com`.
  - Covered by `src/__tests__/env.test.ts`.
- **`scripts/secrets/set-secrets.sh roavvy-dev|roavvy-prod`:** prompts for each secret. Nothing has been set yet.
- **`firebase.json`:** the `facebookSignIn` block, including the app secret, is removed. The Facebook provider is configured in the Firebase console (Authentication → Sign-in method) instead.
- **`firebase_options.dart`:** checked. It holds only public Firebase client API keys.
- **`extensions/delete-user-data.env` (prod bucket) and `.env.roavvy-dev` (dev bucket):** committed. They contain no secrets.

**Shopify dev store (2026-11-30):**
- Done:
  - dev store `roavvy-dev.myshopify.com` and the "Roavvy Dev" app (`infra/shopify/roavvy-dev/`);
  - `SHOPIFY_CLIENT_SECRET` and `SHOPIFY_STOREFRONT_TOKEN` set in roavvy-dev Secret Manager;
  - `SHOPIFY_STORE_DOMAIN` set in `.env.roavvy-dev`.
- Outside prod, both live store domains are refused: `roavvy.myshopify.com` and `z8utts-zq.myshopify.com`.
- **Per-env catalogue** (`apps/functions/src/catalogue.ts`):
  - Internal tables stay keyed by prod GIDs, and incoming dev GIDs are mapped back to them.
  - Cart lines use this store's GID.
  - Posters are prod-only. On dev, `getMerchPrices` returns `posterPrice: null` (the app shows "Price confirmed at checkout"), and a poster cart fails with `failed-precondition`.
- **Pending (owner):** the Printful dev store. `PRINTFUL_API_KEY` is **not yet set** on roavvy-dev.
- **Follow-up after M228 / PR #185 merges:** `apps/mobile_flutter/lib/features/merch/merch_variant_lookup.dart` hard-codes prod GIDs. It should pick dev GIDs from `AppEnv`. Until then, dev functions accept prod GIDs and map them.

**Owner steps (before the next functions deploy to either project):**
1. **roavvy-prod:**
   - Run `scripts/secrets/set-secrets.sh roavvy-prod` with today's values from `apps/functions/.env`.
   - Then delete the secret lines from `apps/functions/.env`, or the whole file. The CLI rejects a name that is both a `.env` var and a secret.
   - **A prod functions deploy fails until this is done.**
2. **roavvy-dev:** the Shopify part is done. Still to do: create a separate Printful store (or reuse the prod key, since dev orders are always drafts), then run `firebase functions:secrets:set PRINTFUL_API_KEY --project roavvy-dev`.
3. **Webhooks:** register each environment's `orders/create` (Shopify) and mockup (Printful) webhooks to that project's function URLs.
4. **Facebook:**
   - Rotate the app secret in Meta: App settings → Basic → App secret → Reset.
   - Paste the new secret into Firebase console → Authentication → Facebook (prod).
   - The old secret is in git history, so rotation is required. Merge the `firebase.json` removal first, so no `firebase deploy` can push the old secret back.
5. **Google Cloud → APIs & Services → Credentials:** restrict each Firebase API key by iOS bundle ID or Android package (`com.roavvy.prod`, `com.roavvy.dev`).
