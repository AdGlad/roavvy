# M234: Maximise the tee print area, plus the Roavvy mark option

**Issue:** #192 · **Status:** built, PR open (not merged, not deployed)

## Why

The Iceland Torn Flag printed at about 9.6" × 12.1" on a 12" × 16" print area. Three things shrank it:

1. The Roavvy mark reserved 1.4" at the top of the back.
2. Designs were drawn at 4:5, while Printful's area is 3:4.
3. Each design had its own empty border, about 8–9% per side.

## Owner decisions (2026-12-02)

1. **The Roavvy mark (`roavvy.com` under the collar) is on by default for every tee.**
   - On a tee with a back print, the mark is drawn into the back print file, as before.
   - The reserved clearance is cut from 1.4" to 1.05", just clear of the mark box, which ends at 1.0".
2. **Removing the mark is a paid option (+$5 per tee).**
   - Shown as "Remove Roavvy mark (+$5)" in the tee layout. The displayed price includes the add-on.
   - Charged as a Shopify add-on line, "Mark-free upgrade".
3. **On a front-only tee, the mark prints as Printful's own `label_outside`** (outside back-neck label, 3" × 3").
   - This applies to the order and the mockup.
   - It is never sent alongside a back print, because Printful refuses `label_outside` with `back`.
4. **Tee designs render at Printful's 3:4 print-area aspect.** This is in shared packages, so the Lab and the app match.
5. **The design's empty border is not printed.**
6. **The size slider's maximum is the full area:**
   - 12" × 16" without the mark;
   - about 12" × 15" with the mark (14.95", shown rounded to the half inch).

   Each pack's approved default size is unchanged.

## As built

### Shared packages (Lab and app)

- **`design_forge`**
  - `canvasAspectOf` is the one aspect convention: `kPortraitCanvasAspect = 3/4` and `kLandscapeCanvasAspect = 4/3` (was 4:5 / 5:4).
  - `HeartPairLayout.ofRecipe` and `HeartWallLayout.ofRecipe` now use it instead of their own 0.8 / 1.25.
- **`design_studio`**
  - `RenderService.dimsFor` renders previews at 3:4.
  - `ProductionRenderer.aspectOf` delegates to `canvasAspectOf`.
  - **`ArtworkBounds`** (new) finds a design's ink above alpha 10 and pads it by 0.5% of the canvas.
    - **Print file:** `ProductionRenderer` makes a cheap 600 px probe render and measures the ink. It then renders the design at the size where the ink, not the canvas, fills the zone's area, and places only the ink region. Torn and brush edges stay inside the measured box, so nothing is clipped.
    - **Preview:** `RenderService.trimmedImageFor`, used by `ShirtPreview`, crops the preview artwork the same way, so the on-shirt preview matches the print file.
    - This works for all 16 packs with no change to any recipe, so recipe ids and approved packs are untouched.
  - `PrintLayout` (mark rules):
    - `markClearInches` is 1.05 (was 1.4).
    - `markPossible` is false only over a back-neck design.
    - `printsMark` is true whenever the mark is on and possible, including front-only tees.
    - `printsMarkOnBack` means the mark is drawn into the back file. `printsMarkAsLabel` means a front-only tee carries it as `label_outside`. The two are never both true.
    - `chargesMarkFree` means the mark is off where it would have printed.
    - `labelFileInches` (3" × 3") and `labelMarkInches` give the label file's size and where the mark sits in it.
  - `BrandMarkLabel.render` draws the 450 × 450 px label file with the same `BrandMark` code as the back mark and the preview.
  - `PrintLayoutControls`:
    - The mark switch is now "Remove Roavvy mark (+price)", key `layout-remove-mark`, and is on when the mark is removed.
    - Two new parameters: `markFreePrice` (the label suffix) and `markRemovable`. When `markRemovable` is false, a mark that is on can't be removed.

### App (`apps/mobile_flutter`)

- **Pricing:** `MerchPrices` gains `tshirtMoney`, `markFreeMoney`, `markFreeAvailable`, `markFreeSurcharge` (`+AU$5.00`) and `teePrice(markFree:)`.
  - `teePrice` adds the add-on only when both prices are in the same currency. Otherwise it returns null, shown as "confirmed at checkout".
  - `fromJson` is now public, for tests.
- **Signature tee screen:** the price and the Add to cart label include the add-on when the mark is removed.
  - The switch is offered only when the store sells the add-on (`markFreeAvailable`).
- **`StudioV2CartService`:** for a front-only tee with the mark on, renders and uploads `label_files/<configId>.png` and sends `labelOutsideStoragePath`.
  - Sends `markFree: true` when `layout.chargesMarkFree`.
- **`production_print_specs.dart`:** the back-file mark follows `printsMarkOnBack`. `renderLabelFile` makes the label.

### Functions (`apps/functions`)

- **`catalogue.ts`:**
  - `DEV_MARK_FREE_VARIANT_GID = gid://shopify/ProductVariant/48056037834841`.
  - `PROD_MARK_FREE_VARIANT_GID = null`. This is a **config gap**: the product doesn't exist in the prod store.
  - `markFreeVariantGid()` returns the GID for the current environment.
- **`cartLines.ts`:**
  - `buildCartLines` returns the tee line, plus one add-on line per tee when `markFree` is set.
  - A non-boolean `markFree` is refused with `invalid-argument`.
  - `markFree` without an add-on product (prod) is refused with `failed-precondition`, before any side effects.
- **`createMerchCart`:**
  - Uses those lines.
  - Signs and stores `labelOutsidePrintFileStoragePath`, but only for a `label_files/…` path with no back file.
  - Passes the label to the mockup task.
  - Records `markFree` on the MerchConfig.
- **`getMerchPrices`** also returns `markFreePrice`. It is null where the add-on isn't sold, so the app keeps the mark on.
- **`printfulOrder.ts`:**
  - `printfulOrderFiles` adds `label_outside` only without a back file.
  - `printfulOrderItems` returns exactly one item, the tee, built from the MerchConfig and never from the Shopify line items. **The add-on is never sent to Printful.**
  - `shopifyOrderCreated` uses both and refreshes the label's signed URL.
- **`mockupPlacements.ts`:** `buildMockupPlacements(…, labelOutsideUrl)` adds a `label_outside` placement (3" × 3") only when there is no back.

### Shopify (dev)

- **"Mark-free upgrade"** on `roavvy-dev.myshopify.com`: product `9759441420377`, variant `48056037834841`.
  - $5.00 (the store currency is AUD), SKU `ROAVVY-MARK-FREE`.
  - No shipping, inventory not tracked.
  - Published to Online Store and Shop. It is visible through the Storefront API.
- Recorded in `infra/shopify/roavvy-dev/README.md`.

## Before and after

The real Iceland Torn Flag back print file: 1800 × 2400 px at 150 dpi, black shirt, cart path. The measurement comes from `test/features/studio_v2_commerce/m234_print_area_test.dart`.

| | Before (origin/main) | After (M234) |
|---|---|---|
| Mark on | 9.57" × 12.06" at (1.11, 2.56) | **11.69" × 14.71"** at (0.15, 1.16) |
| Mark off | 9.85" × 12.40" at (0.97, 1.69) | **11.83" × 14.89"** at (0.09, 0.55) |

That is about 49% more printed area with the mark on, and 44% with it off. The Torn Flag's own shape (about 0.79 width to height) is what limits it now: it fills the width; it can't fill both dimensions.

## Not done, and open items

- **Prod add-on product:** not created (no prod changes in this milestone). Until it exists, prod keeps the mark on and hides the paid option. To enable it:
  1. Create the product in `roavvy.myshopify.com`.
  2. Set `PROD_MARK_FREE_VARIANT_GID`.
  3. Deploy the functions.
- **Lab approval:**
  - Every pack now renders at 3:4 and trimmed to its ink, so heroes look bigger on the shirt and slightly taller.
  - The owner should review all 16 packs in the Lab (Signatures → shirt panel) before prod.
  - Pair layouts (curtain split, diagonal split, shared heart, twin hearts, heart wall) change composition with the taller canvas.
- **`label_outside` in the mockup:** Printful's catalogue confirms that style 24458 (front and back collage) supports `label_outside` on product 12 (checked 2026-12-02). Still to be confirmed by eye on the first front-only dev mockup.
- **Label position in the preview:** the in-app preview shows the label at the back-mark spot, which is approximately where Printful prints `label_outside`.
- **Vertical alignment:** a trimmed design narrower than the area's aspect is centred vertically in the zone, as before. With the mark off, the Torn Flag starts 0.55" from the top.
