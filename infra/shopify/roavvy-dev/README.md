# Shopify — roavvy-dev (M229)

Development store and custom app used by the **roavvy-dev** Firebase project.

- **Store:** `roavvy-dev.myshopify.com` (Shopify development store, Partner org `210781579`).
- **App:** "Roavvy Dev". `shopify.app.toml` holds its CLI config; `client_id` is public.
- **Secrets:** `SHOPIFY_CLIENT_SECRET` and `SHOPIFY_STOREFRONT_TOKEN` are set in **roavvy-dev Secret Manager** (done 2026-11-30). Never commit them.
- **Catalogue:**
  - `prod_to_dev_gids.json` maps the prod tee product and its 25 variants to the dev store's GIDs.
  - The functions use a mirror at `apps/functions/src/assets/shopify/prod_to_dev_gids.json`. A test keeps the two identical, so update both together.
  - Posters were **not** copied, so they are prod-only.
  - **Mark-free upgrade (M234):** product `gid://shopify/Product/9759441420377`, variant `gid://shopify/ProductVariant/48056037834841`.
    - $5.00 (store currency, AUD), SKU `ROAVVY-MARK-FREE`, no shipping, inventory not tracked.
    - Published to Online Store and Shop.
    - Created 2026-12-02 via the Admin API.
    - It is the cart line added when a traveller removes the Roavvy mark.
    - The functions read it from `DEV_MARK_FREE_VARIANT_GID` in `apps/functions/src/catalogue.ts`.
    - **Prod has no equivalent yet** (`PROD_MARK_FREE_VARIANT_GID = null`). To enable it in prod, create the same product in `roavvy.myshopify.com` and publish it to the storefront. Then set its variant GID in `catalogue.ts` and deploy.

Redeploy the app config after editing `shopify.app.toml`:

```sh
cd infra/shopify/roavvy-dev
shopify app deploy
```
