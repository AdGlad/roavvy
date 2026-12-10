# M265: After adding a tee, offer the cart; never a blank cart picture

Owner report (2026-12-11):
- After adding a tee, the same purchase button comes back. It should offer to
  go to the cart.
- The cart should be reachable from the purchase screen.
- Straight after adding, the cart picture is blank while Printful makes the
  mockup. It should show a waiting animation and say so.

## Changes

- **Cart outcome:** `StudioV2CartAdapter.addToCart` returns whether the tee is
  now in the cart. `TeeAddToCart` passes that back to the page.
- **Added panel:** the tee page shows "Added to your cart" with View cart and
  Keep designing (`TeeAddedSheet`).
- **Cart button:** a new `CartButton` (merch/cart_button.dart) shows the cart
  with its item count. It is in the tee page app bar and on My tees, and every
  tee opener in `CommerceEntry` passes `openCart`.
- **Waiting picture:** while a recently added item has no `frontMockupUrl`,
  the cart card shows `MockupWaiting`: the thinking quokka and "Waiting for the
  official Printful mockup · It only takes a few seconds". The badge reads
  "Generating…" instead of "Ready to checkout".
  - After 3 minutes it shows the plain placeholder again.
  - The mockup download shows a spinner.
- **Checkout screen:** follows the live cart item, so the mockup appears there
  when it arrives.

## Tests

- `signature_tees_test.dart` "M265: once added, the page offers the cart".
- `merch_cart_gallery_test.dart`: the waiting state, and the end of waiting.
- All app tests pass (2,698).
