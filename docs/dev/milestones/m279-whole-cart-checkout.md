# M279: Check out the whole cart

Part of [M274–M282](m274-m282-plan.md). ADR-190. Area: app
(`merch_cart_screen.dart` CheckoutLauncher, `checkout_order_watch.dart`,
`studio_v2_cart_adapter.dart`). Needs M274 and M275 on the server.

## Design
- **Checkout tap.**
  1. Call `createCartCheckout` with every ready item and its quantity, and
     the ship-to country.
  2. If `notReady` isn't empty, highlight those items and stop.
  3. Otherwise mark the items `checkoutStarted` and open `checkoutUrl` with
     the existing launcher (in-app browser and `return_to`).
- **Add to cart.** The adapter calls `createMerchCart(prepareOnly: true)`, so
  no Shopify cart is made per item. It still writes the cart item
  (`id = configId`) and keeps the mockup and preview behaviour.
- **Order watch.** `CheckoutOrderWatch` watches
  `users/{uid}/checkoutSessions/{sessionId}` instead of one cart item:
  - `paid` → "Sending to print";
  - `merch_orders/{shopifyOrderId}.printfulOrderId` → "Submitted", then the
    thank-you screen listing every item;
  - partial print failure → "We're printing N of M; we'll contact you about
    <design>".
  The M269 timeouts stay (payment not seen after 10 min; Printful
  unconfirmed after 90 s).
- **Abandon or back.** The session stays `open`; the items go back to their
  ready status. The next Checkout always makes a fresh session and Shopify
  cart, so cart edits are never lost or stale.
- **Thank-you screen** (`MerchPostPurchaseScreen`) shows every item, the
  order number, and "Track in My Orders".

## Tests
- A fake callable and fake Firestore cover: 3 items → one call with the
  quantities; `notReady` → highlighted, launcher not called.
- Session paid → submitted → thank-you with 3 items. Partial failure message.
- Abandon → items ready again. The existing M269 tests are adapted.

## Done when
- On dev, a checkout of 2 designs × quantities (2, 1) opens one Shopify
  checkout with 3 units.
- After a test payment, the app shows one thank-you with both designs.
