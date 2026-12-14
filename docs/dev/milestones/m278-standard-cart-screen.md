# M278: Standard cart screen

Part of [M274–M282](m274-m282-plan.md). ADR-190. Area: app
`lib/features/merch/` (`merch_cart_screen.dart`, `merch_cart_item_card.dart`,
`merch_cart_repository.dart`, `merch_cart_item.dart`).

## Goal
The cart behaves like a normal shop's cart: every item is visible, quantities
can be changed, items can be removed, there's a subtotal, one **Checkout**
for everything, and **Continue shopping**.

## Design
- **Item row.**
  - The mockup thumbnail: the Printful mockup, or the dimmed design while
    waiting, from M268.
  - The design title, then garment · colour · size.
  - The line price (unit price × quantity).
  - A **quantity stepper** (1–5). Setting it to 0 asks to remove the item.
  - **Remove** (the trash icon, or a swipe) deletes at once with a SnackBar
    **Undo** (5 s), instead of today's confirm dialog. Undo restores the
    document.
- **Cart item gains `quantity`** (default 1). Changing it writes only the
  cart item; the server reads it at checkout (M274).
- **Summary footer**, pinned:
  - Subtotal (Σ unit × quantity, in the price currency from
    `getMerchPrices`).
  - "Shipping calculated at checkout".
  - With 2 or more items: "Ships together: extra items cost less to ship."
    Optional: "about A$1.90 per extra item to Australia", from
    `getShippingQuote` with a new `additional` field.
  - Primary **Checkout (N items)**; secondary **Continue shopping**, which
    goes to Tees (`CommerceEntry`).
- **Readiness.** An item still waiting for its mockup shows "Preparing your
  preview…". Checkout stays disabled, with the message "1 item is still being
  prepared", until every item is ready or the waiting one is removed (M269
  rule).
- **Empty state.** "Your cart is empty" with **Design a tee**.
- **Hidden statuses.** Purchased and failed items stay hidden, as today.
  Failed items show in a small "Couldn't prepare" group with Remove.
- **Limits.** At most 10 items: a full cart blocks Add to cart with "Your cart
  is full".
- **Old per-item screen.** `CartItemCheckoutScreen` is no longer reached from
  the list. Tapping an item opens the full-screen preview (zoom).

## Tests (widget)
- The stepper changes the quantity and the subtotal; quantity 0 asks to
  remove.
- Remove, then Undo, restores the item.
- Checkout is disabled while an item is preparing, and enabled once it's
  ready.
- Continue shopping goes to Tees. The empty state shows. The saving hint
  appears only with 2 or more items.

## Done when
- The widget tests pass.
- On the dev simulator: add 3 designs, change quantities, remove one, undo,
  and the subtotal is right.
