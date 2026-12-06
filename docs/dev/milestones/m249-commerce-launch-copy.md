# M249 — Tees in the listing, site and Terms (flag still off)

Goal (owner, 2026-12-06): release the commerce build with `feature_flags/commerce`
off for the public, while the App Store listing, website and legal pages already
say T-shirts can be bought, so the owner can turn them on at any time without a
new build or review.

## Changes

- In-app commerce Terms v1.3 (above the free Terms 1.2, so everyone re-accepts):
  accurate merchandise, Shopify checkout and delivery clauses; removed
  subscription, promo-code and social clauses the app doesn't have.
- www.roavvy.com: tees available (Features, Home, Support FAQ, About, Footer,
  meta tags); Terms §7–8, Privacy (Shopify/Printful data flow, order data,
  date), Refund intro; App Store link set; "coming soon" iOS copy removed.
- App Store v1.1.0 listing text: `docs/product/app_store_listing_v1_1.md`.
- App Review demo account `appreview@roavvy.com` added to prod
  `feature_flags/commerce.allowedUids`; password in Secret Manager.
- v1.1.0 build 17.

## Owner steps

Upload build 17 (Xcode Organizer); update App Privacy labels (see listing doc);
rename the Shopify product "Roavvy Test Tee".
