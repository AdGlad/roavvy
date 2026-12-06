# App Store listing — Roavvy v1.1.0 (T-shirts)

**Milestone:** M249 · **ADR:** 189 (Firestore commerce flag) · **Build:** 1.1.0 (17)

v1.1.0 is the commerce build. Tees are compiled in, and who sees them is decided at
runtime by `feature_flags/commerce` in prod Firestore. It launches with the flag **off for
the public**: only `allowedUids` (the owner and the App Review demo account) see tees.
The listing, website and legal pages already describe T-shirt ordering, so the owner
can set `enabled: true` at any time with no new build or review.

The fields below were set on App Store Connect version 1.1.0 by the ASC API.

## Promotional text (170)

> Scan your photos, watch every country you've visited light up on your own world map,
> and turn your travels into a T-shirt. Your photos never leave your phone.

## Description

> Roavvy turns the photos you already have into a living map of everywhere you've been.
>
> SCAN ONCE, SEE EVERYTHING
> Roavvy reads the location and date stored in your photos and works out which countries you
> visited and when. The scan runs entirely on your iPhone. Your photos are never uploaded.
>
> YOUR WORLD MAP
> Every country you've been to lights up. Add or remove countries by hand at any time.
>
> TRIPS AND MEMORIES
> See your trips on a timeline, rediscover journeys you'd forgotten, and get a gentle reminder
> on the anniversary of a trip.
>
> ACHIEVEMENTS
> Earn badges for countries, continents and UNESCO World Heritage Sites as your map grows.
>
> DAILY UNESCO CHALLENGE
> A new World Heritage puzzle every day. Keep your streak going.
>
> TRAVEL REPLAY
> Watch your travels play back year by year on a spinning globe.
>
> TRAVEL CARDS
> Turn your countries into a shareable card: flags, passport stamps or a timeline. Share it
> anywhere.
>
> WEAR YOUR TRAVELS
> Order a T-shirt designed from the countries on your own map. Choose a design, colour and
> size, see exactly where it will print on the front and back, and check out securely.
> Every shirt is printed to order and shipped to your door. T-shirt availability varies by
> country.
>
> PRIVATE BY DESIGN
> Photo scanning happens on your device. Only the list of countries and dates is synced, so
> your map is safe if you change phones. Delete your account and data at any time in Settings.
>
> Roavvy is free to use, with no subscriptions or ads. T-shirts are an optional purchase.

## Keywords (100)

```
travel,map,countries,visited,tracker,world,photos,passport,trips,unesco,tshirt,shirt,flags,globe
```

## What's New

> Wear your travels. You can now order a T-shirt designed from the countries on your own
> map, printed to order and shipped to your door. Plus updated Terms and many small fixes.

## App Review

- Demo account: `appreview@roavvy.com`. The password is in Secret Manager
  (`APP_REVIEW_DEMO_PASSWORD`, roavvy-prod) and in the ASC review details. Its uid
  `NJXJ1DGfQPhM8c1M9wzeDv4KZYi1` is in `feature_flags/commerce.allowedUids`.
- The notes explain that T-shirt ordering is being switched on for customers gradually by
  account, server-side, and that the demo account has it on.
- Physical goods are paid for through Shopify checkout (guideline 3.1.3(e)), not IAP.

## App Privacy (owner, website only: no API)

Add these to the published labels before submitting:

| Data type | Linked to user | Tracking | Purpose |
|---|---|---|---|
| Purchases: Purchase History | Yes | No | App Functionality |
| Contact Info: Name | Yes | No | App Functionality (order delivery, via Shopify) |
| Contact Info: Physical Address | Yes | No | App Functionality (order delivery, via Shopify/Printful) |
| Contact Info: Email Address | already declared | | |
| Financial Info: Payment Info | Yes | No | App Functionality (collected by Shopify's checkout) |

## Owner follow-ups

- The prod Shopify product is titled "Roavvy Test Tee", and that title shows at checkout.
  Rename it in Shopify admin, for example to "Roavvy Travel Tee", before turning the flag on.
- `previewDrafts: true` shows draft designs to allow-listed accounts (the reviewer too).
- Turning tees on for everyone: set `feature_flags/commerce.enabled = true` in prod Firestore.
