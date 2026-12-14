# M280: Tee screen says "Shipping calculated at checkout"; add-to-cart sheet

Part of [M274–M282](m274-m282-plan.md). ADR-190. Area: app
(`tee_screen_controls.dart` `TeeBuyBar`, `signature_tee_screen.dart`
`_offerCart` and `TeeAddedSheet`, `shipping_quote.dart`).

## Goal
Stop quoting a single-item shipping price up front, which is wrong for
multi-item orders. Use the standard wording, and make the step after adding to
the cart a clear choice between **Checkout** and **Continue shopping**.

## Design
- **TeeBuyBar.**
  - The price line changes from "A$39 + A$10.89 shipping" to "A$39 ·
    Shipping calculated at checkout".
  - **Kept:** "Ship to Australia ▾" (choosing the country keeps currency and
    availability right), "Arrives in about 4–7 days", "Import tax may apply",
    and the block when a garment can't ship to the chosen country. These
    still come from `getShippingQuote`, so the server is unchanged; only the
    price is no longer shown.
- **TeeAddedSheet** (M265).
  - Title: "Added to your cart", with the mockup or preview and
    "N items in your cart · subtotal".
  - Primary **Checkout**: opens the cart, which runs M279's checkout.
  - Secondary **Continue shopping**: closes the sheet and stays on the tee
    screen, or goes back to Tees.
  - With 2 or more items: "Extra items cost less to ship when you check out
    together."
- **Copy is the same everywhere:** cart, tee screen, website FAQ (M282) and
  the shipping policy (M277).

## Tests
- The buy bar shows "Shipping calculated at checkout" and no shipping amount;
  delivery days and the ship-to picker are still shown.
- An unshippable country still blocks Add.
- The sheet buttons route correctly. The existing m252 and m266 tests are
  updated.

## Done when
- On the dev simulator, the tee screen and the sheet match the design above,
  and the store screenshots for the next release are captured with the new
  copy.
