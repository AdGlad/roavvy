# M264: Every passport stamp cleaned to one standard

Owner goal (2026-12-10): review all the stamps without downloading images, and
clean them up to match the 43 new ones from M263. The owner accepted the
changes.

## What changed

- **386 stamps cleaned** (the other 43 were already at the standard): sharper,
  levelled, centred, 820-900 px wide (most were 250-400), original ink colour
  kept. 88 of them have redrawn parts.
- **Dates:** the trip date ran into the artwork on 83 stamps, now none. Old
  dates or lettering printed under it were removed from 19.
- **Spelling:** fixed on 151 stamps where the intended word was clear.
- **Tunisia:** both stamps read as other countries in Arabic. Redrawn from a
  real Tunis-Carthage stamp.
- **Officials' names** removed from the Guatemala, Gabon and Honduras stamps.
- The stamp pictures take 22 MB instead of 72 MB.

File names and the manifest are unchanged. The previous pictures are in git
(commit 6250f83b). Every change is in
`apps/mobile_flutter/tool/stamp_cleanup/report.csv`.

## Open questions

87 stamps have a question in `report.csv`. Most only confirm a small removal.
The ones that still need a real reference photo include Afghanistan, Algeria,
Egypt entry, Gabon exit, Iraq entry, Mexico exit, North Korea entry, Saint
Barthélemy and Sudan.

## Test

`m264_stamp_quality_test.dart`: every linked stamp is large enough, matches its
metadata and has clear space for the date.
