# M268: While Printful works, the cart shows your design

Owner (2026-12-11): the M265 waiting animation (thinking quokka, two lines,
progress bar) "is terrible. Change to something more simple." Five options
were rendered for review (spinner + one line, hanger shimmer, your design
dimmed, pulsing dots, placeholder + bar); the owner picked **your design,
dimmed**.

## What it does

- On Add to cart, the tee page snapshots the shirt preview as shown (front
  and back side by side) with `RenderRepaintBoundary.toImageSync` and passes
  it in `StudioV2PurchaseOptions.preview`.
- Once the cart item exists, `StudioV2CartAdapter` keeps it under the item's
  id: `CartPreviews.put` (in memory, and a PNG in the app support folder
  `cart_previews/<id>.png`, written in the background).
- `MockupWaiting` (cart card and checkout screen), while the official
  mockup hasn't come and the item is under 3 minutes old: the snapshot at
  55% opacity with a small "Official preview on its way" pill and spinner.
  The official mockup replaces it as soon as it arrives.
- No snapshot (an item from another device or before this change): a small
  spinner and "Preparing your preview…". The quokka is gone.

## Tests

- `merch_cart_gallery_test.dart`: the snapshot and note show, and give way
  to the mockup; a snapshot is written to disk and read back; no snapshot
  shows the simple spinner.
- `m236_front_back_designs_test.dart`: Add to cart passes a snapshot.
