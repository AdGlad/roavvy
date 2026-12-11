# M269: Checkout waits for the mockup, shows the shirt, and checks the order

Owner (2026-12-11):
- "Do not let the user check out until the mockup is received."
- "On the confirmation screen the black t-shirt is on a black background so
  you can't see it, when you have already fixed this in the cart."
- "After checkout you must check that the order has been fully submitted.
  If not, return an appropriate message. At the moment if you select back or
  cancel I get 'Checking your order' and it just spins."

## Changes

### No checkout before the mockup
- `canCheckOut(item)` (`merch_cart_screen.dart`): ready status, AND
  Printful's `frontMockupUrl`. The cart only offers "Checkout →" then.
- The checkout screen's Proceed needs the mockup too. While it's on its way
  it says "Checkout opens as soon as the official Printful preview is
  ready." (not the old red "regenerate it" error, which is kept for a
  missing checkout link).

### A visible shirt
- `cartMockupBackdrop(colour)` (`merch_cart_item_card.dart`) exposes the
  cart's backdrop: light stone behind dark shirts, charcoal behind light
  ones. The checkout screen puts the mockup (and the waiting view) on it.

### A real order check, never a dead spinner
`CheckoutOrderWatch` (`checkout_order_watch.dart`) follows the order:

| Stage | Seen when | Screen |
|---|---|---|
| awaitingPayment | checkout opened | "Finish paying in the checkout", with **Back to checkout** and **I didn't finish – back to my cart** |
| sendingToPrint | cart item `status: purchased` (Shopify webhook) | "Payment received · Sending your shirt to print…" |
| submitted | merch config `printfulOrderId` set | the thank-you page |
| printFailed | merch config `designStatus: print_file_error` | "Paid, but your shirt didn't reach the printer" (don't order again) |
| printUnconfirmed | paid, no Printful id within 90 s | "Payment received · still being sent to print" |
| paymentNotSeen | no payment within 10 min | "We haven't received your order", with Back to checkout / Back to my cart |

- The awaiting screen is never locked: the system back gesture and "I didn't
  finish" put the item back to ready (`markCheckoutAbandoned`) and say
  "No order was placed. Your shirt is still in your cart."
- "I didn't finish" first reads the cart item: if it was in fact paid, it
  goes on to "Payment received" instead of undoing the order.
- Firestore listeners replace the old 3-second polling loop.

The legacy poster/shirt flow's `MerchOrderConfirmationScreen` (reached only
from `local_mockup_preview_screen.dart`) is unchanged.

## Tests

`test/features/merch/merch_cart_screen_test.dart`, groups "M269" and
"CheckoutOrderWatch": no checkout without the mockup (cart and screen); the
black shirt's backdrop; leaving unpaid says no order was placed and resets
the item; paid + Printful id reaches the thank-you page; a print failure
says so; "I didn't finish" after paying keeps the order; no payment in time
shows a message, not a spinner; the watch's stage order and print timeout.
