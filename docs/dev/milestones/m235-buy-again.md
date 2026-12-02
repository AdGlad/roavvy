# M235 — Buy again from My orders

**Status:** Built (PR pending review). Not deployed.

## Why

Owner: "Should be able to repurchase the same t-shirt design from the purchase
history. Selecting should send you to the design screen with the design,
allowing you to change size and colour etc. before repurchasing through the
standard workflow — e.g. you buy a tee, someone says 'I like that, can you get
me one'."

## Plan

1. My orders: each Signature tee order gets **Buy again** (on the list card and
   the order detail). It opens the Signature tee page through
   `CommerceEntry.openTeeReorder` (one seam, so the future TeeFlow, M217, can
   repoint it), prefilled with what was bought: design (pack), country or
   pair (in print order), print layout (zones + sizes), Roavvy mark choice
   (M234), shirt colour, size. Anything can be changed; it is bought through
   the normal Add to cart → checkout flow.
2. Persist what is needed at add-to-cart time — today it isn't.
3. Gates: commerce on; legacy "Design again" only for legacy orders and only
   with `ROAVVY_LEGACY_MERCH` (M216); friendly message when a design is gone.
4. Debug-log events like other commerce events.

## What was persisted before M235

| Where | Fields | Enough to rebuild? |
|---|---|---|
| `users/{uid}/merch_configs/{id}` (what My orders reads) | variantId (→ store colour + size), selectedCountryCodes, quantity, status, mockup | No: no design, no layout, no mark, no title |
| `users/{uid}/cartItems/{id}` (same id) | colour (store name: Black/White/Blue/Grey/Red), size, selectedCountryCodes, title (`Iceland · Torn Flag`), `studioV2.faces[].recipeId` | Partly: design findable by recipe id or title; layout, mark and exact shirt (Navy vs Dark Heather…) lost |

## As built

**Saved now** — `teeDesign` (`TeeReorder.forOrder`) on the cart item AND on the
order (`merch_configs`, via an optional `teeDesign` field of `createMerchCart`):

```json
{ "v": 1, "packId": "torn_flag", "countries": ["IS"],
  "layout": { "back": { "zone": "fullBack", "scale": 1 }, "mark": false },
  "garmentHex": "#0E0E0E", "garmentName": "Black",
  "size": "XL", "quantity": 1, "title": "Iceland · Torn Flag" }
```

- App: `GarmentCartRequest.designRef` (pack + countries), set by
  `buildSignatureTeeCartRequest`; `StudioV2CartService` adds shirt, size,
  quantity and layout and writes/sends `teeDesign`. Only Signature tees carry a
  `designRef`; other Studio designs save nothing.
- Server: `sanitizeTeeDesign` (`apps/functions/src/teeDesign.ts`) keeps it only
  if it is a plain object with 1–2 two-letter countries and ≤ 4 KB, else
  stores null. Stored, never acted on; older servers ignore the field.

**Rebuilding** — `TeeReorder.fromSaved(config:, cartItem:)`:

- A saved `teeDesign` (order first, then cart item) → `complete`.
- Older orders (no `teeDesign`) whose cart item has `studioV2` → rebuilt from
  the older fields, `complete = false`: countries, store colour (mapped to the
  first orderable Studio shirt, e.g. Blue → Navy), size (or both from the
  variant id), title; the design is matched by printed recipe id, then by the
  pack title in the order title. Layout falls back to the pack's default.
- No `teeDesign` and no `studioV2` (legacy V1 merch, or the cart item is gone)
  → no Buy again. Legacy "Design again" remains for those, only while legacy
  merch is on (it was shown unconditionally before).

**Tee page** (`SignatureTeeScreen(reorder:)`): opens on the saved shirt and
size (size only if still sold), the design (resolved once the catalogue
loads) and its layout; a one-line note under the title:

- complete: "Buying again: same design, shirt and size. Change anything you like."
- older order: "Buying again: we've matched your design. Check the shirt, size and print layout."
- design gone: "That design is no longer available, so here's {country}'s current one." (country has no tees at all: "This design is no longer available.")
- mark-free where the add-on isn't sold (prod today): the mark is put back on
  and the note says so — a mark-free order can never be placed where removal
  isn't sold.

My orders reads `cartItems` once (≤ 100, best-effort) alongside
`merch_configs` to find older orders' details; the product name now prefers the
saved title.

**Events (debug log):** `BuyAgainOpened`, `BuyAgainDesignUnavailable`,
`BuyAgainAddToCart`.

**Not done / notes**

- Quantity is not restored: the tee page has no quantity control, so a reorder
  is one tee ("get me one"). Saved for later use.
- Orders whose cart item was deleted before purchase completed can't be
  rebuilt (nothing left that names the design).
- Buy again is offered on every Signature entry in My orders, including
  checkouts not completed (the list already shows those as "In progress").

## Tests

- `test/features/studio_v2_commerce/m235_buy_again_test.dart` (24): save/read
  round trip (single, pair order, layout, mark off, shirt, size), malformed
  data, older-order fallbacks (cart item, variant id, legacy V1 = none),
  design matching (pack id, recipe id, title, retired pack), the tee page
  prefilled → cart, changing before adding, design gone, mark-free not sold,
  pair, My orders list/detail buttons, commerce off, legacy gating.
- `studio_v2_cart_service_test.dart`: `teeDesign` on the cart item and in the
  `createMerchCart` payload; nothing for a design without a `designRef`.
- Functions `teeDesign.test.ts`: kept / dropped cases.
