# M272: App Store and website screenshots of the purchase flow

Owner goal (2026-12-11): "Create screenshots from the simulator and update
the Apple app page and website with the new purchasing functionality and
images."

## Capturing

`scripts/capture_store_screenshots.sh [simulator-id]` (default: the iPhone
17 Pro Max simulator, 1320x2868, the App Store's 6.9" size):

- runs `integration_test/screenshots/store_screenshots_test.dart` with
  `flutter drive` on the simulator: the REAL tee designer, cart and
  checkout, so designs and shirts render as for travellers; prices,
  shipping and the cart are stand-ins (no Firebase, Shopify or Printful);
  cart pictures are real Printful mockups made on dev;
- the test prints `STORE_SHOT:<name>` and holds the screen; the script's
  watcher then takes the simulator's own screenshot (`simctl io
  screenshot`), status bar included (9:41, full battery, dark mode), into
  `apps/mobile_flutter/build/screenshots/`.

Shots: 10 tee designer, 11 where the front design prints, 12 micro-rib
tank, 13 cart, 14 checkout.

## Fix found by the screenshots

The "Front · Left chest" / "Back · Full back" captions under the shirts used
the theme's text colour, nearly invisible on the light backdrop behind dark
shirts. They now take ink from the backdrop (`signature_tee_screen.dart`).

## App Store (1.1.1)

Three of the ten screenshots (UNESCO list, Daily Challenge, Traveller
levels) replaced by 10, 11 and 13; a tee shot moved to third place.

## Website (www.roavvy.com)

- Features → Travel T-shirts: front/back designs, print spots, three
  garments, shipping cost and delivery time shown first, shipping to the
  UK, Australia and New Zealand (was "shipped worldwide"); images are the
  designer and the cart.
- Home: T-shirt card copy; designer and cart added to the screenshot strip.
- Support: how to order; where we ship (UK, AU, NZ; was "most countries");
  why T-shirts may not show.
