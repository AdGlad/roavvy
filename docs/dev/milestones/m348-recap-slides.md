# M348: New slide set and graphic system

Part of [M345–M354](m345-m354-plan.md). ADR-198. Phase B. Area: `apps/mobile_flutter`.

## Slides (travel year)
1. **Intro**: "Your 2026 in Travel" (or "…so far" in December), year in
   Archivo Black, night-navy ground.
2. **Guess** (M349; placeholder until then).
3. **Where you went**: "11 countries · 4 for the first time". Flags stamp
   in; first visits wear a gold rim. New continent gets its own beat.
4. **Route map**: the year's stops on the world map in date order, the
   route drawing in; "at least 20,000 km" when available. Reuses the globe
   replay painter where possible.
5. **Your biggest trip**: full-bleed hero photo (user's own; flag colour
   field if none), title from the trip-unit titler, nights and photos.
6. **Your numbers**: 12-month strip (nights per month, busiest month
   highlighted), nights away, photos, vs last year chips ("+3 countries",
   "first time in Africa").
7. **Progress**: world share ring and per-continent bars for continents
   visited this year.
8. **Records**: up to three hexagons set this year.
9. **You travel like…**: persona emblem, name, reason (M346).
10. **Next** (M351) and **Share** (M350).

Home year: intro, "Places you've been" map, persona (The Dreamer),
next-year goal.

## Graphic design
- Chapter grounds, type scale, shapes and motion as in the plan.
- One composable per slide, drawn at device size and at 1080×1920 for the
  share card (M350). The action band is cropped from shares.
- No generated images: user photos, flags, the bundled map and vector
  shapes only.

## Acceptance
- Golden tests for every slide at 390×844 and 1080×1920, with long country
  names, 1 country, 40 countries, and no photos.
- Contrast check: all text at least 4.5:1 on its ground or photo scrim.
