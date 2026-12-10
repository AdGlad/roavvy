# M263: Passport stamps always use the country's real artwork

Owner report (2026-12-09): a South Africa, Mozambique, South Africa tank had
the right six stamps, but both South African arrivals looked "fake or
generated".

## Cause

- `south-africa-za-entry.png` holds a **US** stamp (Fort Bridge), so M251
  unlinked it. The file is wrong; unlinking was right.
- M255 then filled any missing side with the built-in "ZA ARRIVAL" block,
  which looks made up beside real stamps.
- 36 countries had artwork for one direction only, so all of them did this.
- M251 missed 15 more linked files that show another country or nonsense
  (listed in the test).
- The Design Lab picked stamps by file name, ignoring the manifest, so it
  still showed the US stamp for South Africa.

## Fix

- **Artwork:** `tool/derive_passport_stamps.py` builds a missing side from the
  country's own real stamp, by swapping the direction word or mirroring the
  arrow. It writes 25 new `*-derived` files and changes no original. South
  Africa's pair comes from `note-41-xx-entry.png`, which also fixes the
  "SOUTTH AFRICA" typo on the old exit.
- **Manifest:** every country listed has an entry and an exit. Where the stamp
  names no direction, or only says "admitted", both sides share it. The UK
  exit now uses its own DEPARTURE file. Wrong files are unlinked, not deleted.
- **Renderer:** a missing side uses the country's other real stamp. The
  built-in stamp is only for countries with no artwork, and now carries the
  country's name instead of its code.
- **Lab:** reads the app's manifest.

## Still open (needs new artwork)

- No real stamp at all, so both sides are built in: Cambodia, Hong Kong,
  Kiribati, Libya, Mauritania, Montserrat, Nauru, Nigeria, Romania, Saint Kitts
  and Nevis, Saint Vincent, Saudi Arabia, Senegal, Sierra Leone, Solomon
  Islands, Vatican City, and some territories.
- A date is part of the picture, under the trip date: Canada, Lesotho exit,
  Kuwait exit ("MAY"), and possibly Bangladesh exit, Ethiopia exit and Réunion
  entry.

## Tests

- `m263_real_passport_stamps_test.dart`: both sides for every country, files
  belong to the country, known-wrong files never linked, the six-stamp trip.
- `m261_passport_layout_test.dart` and the Lab's `silhouette_kinds_test.dart`.
