# M282: Multi-item cart: end-to-end test, rollout and release

Part of [M274–M282](m274-m282-plan.md). ADR-190.

## Order (server first, so released apps never break)
1. **Dev, end to end.** With the dev store and dev Printful (draft orders),
   cover:
   - 1 tee;
   - 2 tees in different designs;
   - tee + tank + micro-rib with quantities (2, 1, 1);
   - mark-free on one item;
   - an item removed before checkout;
   - Checkout abandoned and retried.
   For each case check: one Shopify order; one Printful draft with every item
   and the right print files; shipping in Shopify = Printful's N-item rate;
   tracking replay updates every item; My Orders shows one card.
2. **Prod functions** (owner approval): `createCartCheckout`, plus the updated
   `createMerchCart`, `shopifyOrderCreated`, `printfulOrderWebhook` and
   `getShippingQuote`. Check with the review account (as on 2026-12-14) that
   **legacy** single-item orders from 1.1.x still work: a replayed legacy
   order payload builds the same Printful payload.
3. **Prod shipping** (owner approval): M277 `--apply` against prod. Check with
   unpaid checkouts for AU, GB and NZ.
4. **App release:** a new version (1.2.0) with M278–M281, built with
   `scripts/build_ios_release.sh --commerce`, then TestFlight, the owner's
   test order with 2 designs, then App Store review.
5. **Website and store copy:** add an FAQ to roavvy.com ("Order several tees
   and save on shipping"), and update the App Store description if purchasing
   is public by then.
6. **Clean-up, later:** remove the per-item `CartItemCheckoutScreen` and
   `createMerchCart`'s Shopify-cart branch once 1.1.x has under 5% of
   sessions. That gets its own milestone.

## Done when
- Steps 1–4 pass.
- The owner's real two-design order arrives as one parcel and is charged the
  2-item shipping rate.
