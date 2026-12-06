# M251 — Passport Stamps for several countries

Owner goal (2026-12-06): add the passport stamp design to the multi-country
designs, e.g. a tee with stamps for South Africa, Mozambique and Eswatini.

## Changes

- `design_forge`: new list-pack token `{{passportTrips}}` (`cc|ENTRY|EXIT`
  per country, `;`-joined — the passport-page clip code). Built from the
  pack's sample `entry`/`exit` in the Lab; the app passes real dates.
  `SignatureRecipe.passportTrips(codes, dates)` builds it.
- New draft pack `passport_stamps` (2–8 countries), next to `passport_stamp`
  in the feed; locks regenerated with `tool/group_packs.dart` (other group
  packs byte-identical).
- App: group tees fill each country's stamps from its own latest trip
  (`groupPassportTrips`); a country without a trip gets empty date boxes,
  never sample dates. Trips are only watched when a group passport applies.
- Remote packs: `engineLevel` 4; the publish script marks packs using
  `{{passportTrips}}` as `needs: 4`, so older builds skip just that pack.
- Stamp manifest: unlinked 3 wrong-country artworks found by OCR — ZA entry
  (a US Customs stamp), KW entry (Egypt), MS entry (Brazil). Files kept; those
  countries show their exit stamp until real art is added.
- v1.1.0 build 18.

## Tests

`packages/design_forge/test/m251_group_passport_test.dart`,
`apps/mobile_flutter/test/features/studio_v2_commerce/m251_group_passport_tees_test.dart`
(real ZA/MZ/SZ render).

## Owner

Approve `passport_stamps` in the Lab (it is a draft: visible to allow-listed
accounts with `previewDrafts`). Replace the 3 wrong stamp artworks.
