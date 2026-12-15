# M306: Flag Number and Passport Page cards

Part of [M303–M310](m303-m310-plan.md). ADR-193. Area: `apps/mobile_flutter`.

## Scope
- **Flag Number:** the country count drawn huge in the display font,
  filled with the person's flags (a flag mosaic clipped to the digits).
  Under it, four stat tiles: % of world with a bar, continents N/7 with a
  bar, trips, most visited (flag × trips).
- **Passport Page:** a cream passport page with ink stamps for the
  achievements: first trip (country, year), most visited, newest country
  ("NEW" if from this scan), continents N/7, % of world. Reuse the passport
  stamp painters, with small random rotation seeded by the data so the
  same data always draws the same page.
- Both added to the sheet's swipe order: Lit Globe, Flag Number,
  Passport Page.

## Acceptance
- Goldens for each style at both formats, with 1, 12 and 120 countries.
- Long country names fit their stamp (shrink, then abbreviate to the ISO
  code).
