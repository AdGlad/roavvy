# M298: The price updates live on the tee screen

Part of [M295–M301](m295-m301-plan.md). ADR-192. Area: `apps/mobile_flutter`
(tee buy bar, option controls, `shopify_pricing_repository.dart`).

## Goal
The buyer always sees what this exact shirt costs, and what each option
adds, before adding it to the cart.

## Design
- **`MerchPrices` gains the table** (garment × sides × size), plus
  `priceFor(garment, size, sides, markFree)`. An older server's response
  (no table) falls back to today's single price.
- **Buy bar:**
  - The big price is `priceFor(...)` for the current choices. It animates
    briefly when it changes.
  - Below it: "Front & back · L" and **What's included ⓘ**.
- **Option deltas, relative to the current choice:**
  - Back: None ↔ a zone shows "+A$10" or "Save A$10".
  - Size chips show "+A$5" on 2XL (and on any size whose price differs).
  - Remove mark shows "+A$5".
- **What's included** is a sheet with the itemised build-up:
  - base with one print;
  - back print;
  - size;
  - no mark;
  - total;
  - "Shipping calculated at checkout."
- **Back-print nudge:** when there's no back print, one line under the
  price: "Add a back print for A$10 more". It's dismissible, once per
  session, and never shown for a design that has no back variant.
- **Add to cart** stores the shown price on the cart item (`shownPrice`) so
  M299 can detect changes.
- **Accessibility:** price changes are announced (Semantics live region),
  and deltas are read as "plus ten dollars".

## Acceptance
- Widget tests: toggling the back moves A$39.99 ↔ A$49.99; 2XL adds A$5;
  removing the mark adds A$5; the sheet totals match; old-server fallback.
- Golden screenshots for 375 px and 430 px widths.
