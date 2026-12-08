# M255 — Group passport: entry and exit stamps, and a choice of years

Owner report (2026-12-08): "My trip to South Africa and Mozambique — I only
see 3 stamps." The multi-country stamp design should show entry and exit
stamps and let you choose a year range.

## Cause

`SvgFlagResolver.resolvePassportCollage` silently dropped any stamp without
artwork. South Africa's entry artwork was unlinked in M251 (it was a US
Customs stamp), so ZA + MZ lost an entry: 3 stamps, not 4.

## Changes

- `design_forge_render`: a stamp with no artwork, in a collage that has real
  ones, gets the built-in stamp (`PassportStampFallback.single`): a serrated
  ARRIVAL or round DEPARTURE with the country code and date, inked like the
  rest. Every trip keeps its entry and its exit.
- Collage layout: rows are sized to the stamps actually placed, so a short
  collage fills the page instead of leaving the bottom empty.
- App (group passport tee page): **Stamps — Latest trip / Choose years**.
  - "Choose years" shows a range slider over the years of the group's trips.
    Every trip that started in the range gets its own dated entry and exit
    stamps, oldest first, at most 12 trips (the latest).
  - A chosen country with no trip in the range keeps undated stamps, so it is
    never left off the shirt.
  - The choice is per group (`passportYearsProvider`), and it changes the tee
    recipe itself, so the cart prints what the preview shows.

## Tests

`apps/mobile_flutter/test/features/studio_v2_commerce/m255_passport_range_test.dart`
(7, including a real ZA + MZ render with 4 stamps, and 8 for 2019–2023).
`design_forge_render` suite: 139 passed.

## Known limits

- "Buy again" reopens a group passport on its latest trips, not the chosen
  range (the range isn't saved with the order).
- The real ZA entry artwork still needs replacing (see M251).
