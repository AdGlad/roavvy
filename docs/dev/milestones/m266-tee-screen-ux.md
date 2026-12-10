# M266: A simpler tee design screen, with nothing lost

Owner goals (2026-12-11):
- "Improve the UX for the t-shirt design screen. There are lots of buttons
  for front, back etc."
- "Ensure we do not lose any functionality with the new design UX ...
  choosing a different image for front and back etc. Do a like-for-like
  feature check and redesign."

## Final design (2026-12-11, owner's direction)

- **Both sides always on show.** No Front / Back / Both switch. The side
  being designed is the larger shirt (60/40, about the old single-side
  size); tap a shirt to design that side. Pinch to zoom on the page; the
  zoom button opens the shirt full screen (pinch or double-tap).
- **Front design / Back design** picker under the shirt, each naming that
  side's design, or "Not printed".
- **Design row** picks for the chosen side. A design for a side that prints
  nothing turns that side on at its main spot.
- **Where it prints is per side**, no combinations: Front = Main, Left
  chest, Right chest, None; Back = Main, Upper back, Collar (back neck),
  None. A side can't be set to None while the other is blank.
- **Print size slider** for the chosen side's spot, right under the spots,
  with the inches and "Largest size for ..." note.
- Mark row, shirt type, colour, shirt size, pinned price and Add to cart as
  below.
- **Opens on** Service Ribbons on the left chest and the passport stamps
  (Passport Stamps for a group, Passport Stamp for one country) on the main
  back print (owner, 2026-12-11). A design asked for (`packId`) goes on the
  back instead; Buy again still opens exactly as ordered. This replaces the
  pack's Lab-approved layout as the page's opening layout. The stamps need
  a trip, so until the trips load the page keeps looking for them.

The combined presets (Chest + back, etc.) are gone from the app; every
combination is still reachable by setting each side. The Design Lab keeps its
preset chips.

## Like-for-like feature check (second version)

Every control on the old page (main before M266) and where it is now.

| Old page | New page | Status |
|---|---|---|
| Cart button with count (`tee-cart`) | Same | Kept |
| Pair / group header with swap (`tee-pair-swap`) | Same | Kept |
| Front / Back / Both view, dot on each side that prints (`tee-view`) | Front / Back / Both pill on the shirt, same dots and keys | Kept |
| Both view with captions ("Back · Full back") | Same | Kept |
| Swipe to turn the shirt (`tee-swipe`) | Same | Kept |
| Size-limit outline while editing (`tee-guide-*`) | Same | Kept |
| Front design / Back design switch (`tee-design-side`) | Same keys, now names each side's design ("Front design · Service Ribbons") | Kept, clearer |
| Design row under the shirt (`tee-designs`) | Same place, with each design's name under it | Kept, clearer |
| Title "Back + Front · Country" | Same | Kept |
| Buy-again note (`tee-reorder-note`) | Same | Kept |
| Price (`tee-price`) | In the bottom bar, always visible | Moved |
| Stamp years note and All years (`tee-years-note`) | Same | Kept |
| Six preset chips (`layout-preset-*`) | Six picture tiles, same keys; "Crest" renamed "Chest" | Kept, clearer |
| Zone chips per side, None (`layout-zone-*`) | Under "Adjust position and size" (`tee-adjust`), in place so the shirt stays in view | Kept, one tap away |
| Print size slider and inches (`layout-size-*`) | Same, labelled "Print size", under Adjust | Kept, one tap away |
| "Largest size for ..." note | Same, under Adjust | Kept |
| Remove Roavvy mark switch, on = removed (`layout-remove-mark`) | "Roavvy mark under the collar", on = prints (`tee-mark`); price and reasons in the line below | Kept, reads naturally |
| Garment type (`tee-garment`) and fallback note | Same, labelled with the names sold | Kept |
| Colour swatches (`tee-colour-*`) | Same, 44 pt, colour named in the heading | Kept, bigger |
| Size chips (`tee-size-*`) | Same, headed "Shirt size" | Kept |
| Add to cart, disabled until a size (`tee-add-to-cart`) | Bottom bar; with no size it opens a size picker; shows "Adding…" | Kept, never disabled |
| "Added to your cart" panel (M265) | Same | Kept |
| Unavailable message (`tee-unavailable`) | Same | Kept |

New on top:
- The page says so, with Undo, when a layout change also changes a design
  (the chest default swap, or a second design dropped when one side stops
  printing).
- The design row picks for the side on show: turning the shirt to Front
  also selects "Front design", and the other way round.

## First attempt and what it lost

The first version (5e8acf2c) dropped the Front / Back design switch (you had
to flip the shirt, with nothing saying so), moved the design row into the
scrolling list, removed the Both view, and hid the zones and print size
behind a Custom sheet that covered the shirt. All four are back (see the
table). The owner's M236 and M246 front/back tests run unchanged.

## Tests (final)

- `m236` and `m246` front/back tests run unchanged apart from setting a
  layout through each side (`tee_layout_helpers.dart`, `setTeeLayout`)
  instead of preset chips, and "Not printed" where there used to be no
  side switch.
- New "M266" group in `m236`: both faces always shown and zoom opens;
  tapping a shirt designs that side and it grows; spots follow the chosen
  side (collar on the back; None blocked when the other side is blank); a
  design for a blank side turns it on; each side's spot and the print-size
  slider reach the cart.

## Tests (second version)

- `m236_front_back_designs_test.dart` and `m246_chest_ribbons_test.dart`:
  unchanged from main, pass.
- New group "M266: nothing lost in the simpler page" in
  `m236_front_back_designs_test.dart`: each side names its design; turning
  the shirt picks that side's design; Front, Back and Both; Adjust offers
  each side's zone, None and print size, and the choice reaches the cart.
- `signature_tees_test.dart`, `m235`, `m252`: updated for the moved price,
  the size picker, the mark switch and Adjust.

## Not done

- Remembering the shirt size from the last order.
