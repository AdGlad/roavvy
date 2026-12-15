# M302 (phase 2): The one-side mark on the inside label, through Printful v2

Part of [M295–M302](m295-m301-plan.md). ADR-192. Area: `apps/functions/src/`
(the order pipeline and mockups), `packages/design_studio` (label geometry),
app preview copy.

## Why
A one-side tee pays A$5.00 for the outside back-neck label that carries the
Roavvy mark. On the inside label it costs A$2.99, which lifts the one-side
tee's margin from A$13.39 to A$15.61 at A$39.99. A printed inside label also
replaces the maker's tear-away tag with Roavvy's brand.

## Finding (2026-12-15)
- Printful **v1** `/orders` rejects `label_inside` on Gildan 64000
  ("Unsupported file type").
- **v2** `/v2/orders` and `order-estimation-tasks` accept it: front +
  inside label A$20.84, front + back + inside label A$29.69.
- The tee's inside-label print area is 3"×3" at 150 dpi, the same file as
  today's outside label.

## Depends on M215 and M219 (ADR-186 decision 4)
ADR-186 already decided "Printful v2 everywhere, if proven". M215 (#162,
the v2 probe) and M219 (#166, v2 orders behind `PRINTFUL_ORDERS_V2`, v1
fallback) were never built. They're built first, as designed. M302 then
only switches the one-side mark to `label_inside` once the v2 path is
live. The v2 cost estimates of 2026-12-15 already show the tee accepts
`front`, `back` and `label_inside` on v2.

## Scope
- **Tee (and rib) orders through Printful v2** (delivered by M219).
  - `placements[]` per item: `front`, `back`, `label_inside`, technique
    `dtg`.
  - Same `external_id` and packing slip. Draft/confirm behaviour as today.
  - The webhook already handles v2 order ids. Check `findPrintfulOrderId`
    and the duplicate-cancel code against v2.
- **Mark placement:**
  - `garment_placements.json` tee and rib `markLabel: label_inside`.
  - The label file is reused **unchanged** (same 450×450 PNG, same mark
    box), so there is no artwork change.
  - Whether to also print the size on the label is an owner choice (Printful
    allows it).
- **Mockups:** the label placement in the mockup request follows
  `markLabel`. Compare dev mockups against the phase-1 baseline.
- **App copy:** the preview says "Roavvy mark printed inside the neck" for
  one-side designs.
- **Pricing:** `check-margins` uses the inside-label cost. The schedule
  stays the same; the margin rises.

## Artwork safeguards
- The print-file parity baseline from the plan must pass: the front and back
  files are identical, and the label file is identical.
- Order **one physical sample** (a front-only tee) and have the owner
  approve the label's position and legibility before turning it on for all
  orders.
- Behind a server flag `markLabelInside` (Firestore `feature_flags`), so it
  can be turned off without a release.

## Acceptance
- A dev order for a front-only tee goes to Printful v2 with `front` +
  `label_inside`.
- The cost estimate is A$20.84.
- Mockups look right.
- Parity tests pass.
- The sample is approved.
