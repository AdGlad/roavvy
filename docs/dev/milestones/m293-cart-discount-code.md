# M293: Discount code in the app cart, and the order-placed actions

Owner request (2026-12-15): enter a discount code in the app, not only on
Shopify's checkout page. Also, "Track in My Orders" on the order-placed
screen was below the fold and couldn't be reached.

## Server (`createCartCheckout`, ADR-190 contract extended)
- **New optional inputs:**
  - `discountCode` (trimmed, printable ASCII without spaces, ≤ 64 characters);
  - `preview: boolean`.
- **The code goes on the Shopify cart** (`cartCreate.discountCodes`).
  - Only when a code is sent, the signed-in user's email goes in
    `buyerIdentity.email`, so customer-only codes can be checked.
  - Without a code the cart is exactly as before.
- **New outputs:**
  - `total`: after discounts, before shipping;
  - `discount`: `{code, applicable}` | null.
  - The checkout session records `discountCode`.
- **`preview: true`** prices the cart and checks the code. It creates a
  throwaway Shopify cart with no `checkoutSessionId`, writes no session and
  changes no config.
- An unknown code still checks out, reported as `applicable: false`.
  Shopify's checkout has the final say. An unapplied code never blocks a
  purchase.

## App
- **Cart footer:**
  - "Add a discount code" opens a sheet. The code is normalised: upper case,
    no spaces.
  - The code then shows as a chip (tap to edit, ✕ to remove) with its status:
    "Checking…", "−A$119.96", "Doesn't apply to this cart", or "Applied at
    checkout" while items are still being prepared.
  - When it applies, a "Total before shipping" row appears.
- The cart is previewed again when it changes (quantity, remove or add).
- Checkout sends the code. It's kept in memory while the app runs and
  cleared once an order is placed.
- **Order-placed screen:** Track in My Orders, Back to my map and Share are
  pinned in a bottom bar, so they're always on screen. The content above is
  tighter.

## Compatibility
- 1.2.0 and older apps send neither field, so nothing changes for them.
- A 1.2.1 app needs this server (a preview against an older server would
  start a real checkout session), so deploy the server first.
