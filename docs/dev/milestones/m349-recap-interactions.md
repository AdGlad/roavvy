# M349: Interactions

Part of [M345–M354](m345-m354-plan.md). ADR-198. Phase C. Area: `apps/mobile_flutter`, iOS bridge.

## UX
- **Guess the number** (slide 2): "How many countries do you think you
  visited this year?" Slider 0 to max(20, 2×actual). Submit → the real
  number counts up; copy reacts kindly: "Spot on!", "More than you
  thought!", "Close!". Skip is always offered. Behind `exp_recap_guess`.
- **Trip of the year**: after the biggest-trip slide, pick a favourite from
  up to 6 trip cards (photo, title, dates). It becomes the share cover.
  Skippable; defaults to the biggest trip.
- **Flip a flag**: on "Where you went", tapping a flag flips it to that
  country's trip dates and first photo; auto-advance pauses while open.
- **Photo picker**: before sharing, choose up to 4 photos (the trip memory
  sheet picker from M333). Only picked photos are drawn on cards.

## Architecture
- `RecapChoicesStore` (local key-value, per year): guess, trip of the year,
  picked photo ids, shared flag. Never synced.
- Photos load through the existing PhotoKit bridge thumbnails (M333).

## Acceptance
- Choices persist across launches and change the share cover.
- Unpicked photos never appear on any card (test).
- Every interactive slide can be skipped in one tap.
