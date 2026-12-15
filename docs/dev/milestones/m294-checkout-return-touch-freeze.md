# M294: Touches freeze after Shopify checkout; closing checkout unpaid spins forever

Owner report (2026-12-15, 1.2.1 (29)):
1. After paying, the "Order placed" screen shows, but no button responds.
2. Closing Shopify's checkout without paying leaves "Finish paying in the
   checkout" spinning forever.

## Cause
- **The freeze** came from `AppDelegate.cleanupStuckShareSheet`, a workaround
  for a stuck Messages share sheet.
  - It ran on every `applicationDidBecomeActive` while *anything* was
    presented over the app.
  - Paying in the in-app checkout (`SFSafariViewController`) takes the app
    inactive and active again (Face ID / Apple Pay, password autofill, a
    bank's 3-D Secure app, the "Open in Roavvy?" prompt).
  - The workaround then disabled touches on every non-Flutter window
    subview, which is the container the app returns into after the browser
    closes, and force-dismissed the checkout.
  - Every Roavvy screen drew normally afterwards but ignored taps.
  - This was also behind "Track in My Orders can't be pressed" (1.2.0) and
    the unresponsive simulator during the dev test of #1007.
- **The spinner:** url_launcher doesn't report when the user closes the
  browser, so the cart waited for the 10-minute payment timeout. Its
  "I didn't finish" button was also frozen by the bug above.

## Fix
- `cleanupStuckShareSheet` runs only when the presented controller is a
  `UIActivityViewController` (the share-sheet case it was written for).
- A new `roavvy/checkout_browser` channel answers `isOpen`: whether an
  `SFSafariViewController` is presented.
  - While waiting for a payment, the cart polls it every second.
  - When the browser has closed, the screen says "Checking for your order…".
  - If no order arrives within 20 s, the cart abandons the checkout and the
    items are ready again. `_abandon` re-checks the session first, so a
    payment that went through is never undone.
- Tests: the cart returns after closing unpaid, and an order that lands in
  the grace period is still confirmed.
