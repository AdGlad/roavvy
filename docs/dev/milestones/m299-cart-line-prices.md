# M299: Real prices in the cart and orders

Part of [M295–M301](m295-m301-plan.md). ADR-192. Area: `apps/mobile_flutter`
(`merch_cart_screen.dart`, `merch_cart_item_card.dart`, My Orders).

## Goal
The cart's lines and subtotal match what Shopify will charge.

## Design
- **Line price** is `priceFor(garment, size, sides(item), markFree)` × the
  quantity. `sides` comes from the item's design (front and back layout),
  using the same rule as the server.
- **Subtotal** is the sum of lines. With a discount code (M293), the
  server-priced total stays the truth.
- **Price changed:** when an item's `shownPrice` differs from today's price,
  the line shows "Price updated to A$49.99" once.
  - "Updated" covers both directions.
  - The flag clears after it's been seen.
- **My Orders** shows the paid total from `merch_orders.totalPrice`
  (unchanged).

## Acceptance
- A cart with a one-side tee, a front-and-back tee in 2XL and a
  front-and-back rib with no mark totals A$39.99 + A$54.99 + A$59.99 + A$5.00 = A$159.97.
- That matches the dev Shopify cart.

## Status (2026-12-15) — built, PR open (branch `feat/m298-m299-app-prices`)
- `cartUnitPrice` = `priceFor(garment, size, sides(item), markFree)`; line =
  unit × quantity; subtotal = sum. The M293 discount row (server-priced
  total) is unchanged and stays the truth. Older server: the single price
  per garment, as before.
- The acceptance cart (one-side tee L + front&back tee 2XL + front&back rib
  with no mark) shows AU$159.97 — unit test in `m298_price_table_test.dart`
  and widget test in `merch_cart_screen_test.dart`.
- Not done: the "Price updated to …" notice (needs `shownPrice`, M298);
  matching against the dev Shopify cart is an on-device check.
