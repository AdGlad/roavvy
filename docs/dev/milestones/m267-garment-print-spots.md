# M267: Each garment prints at its own standard spots

Owner goal (2026-12-11): "Design positioning on the shirt always matches the
type of garment. Check that chest, collar or upper back are always the
correct location for Printful and are the standard agreed locations for the
type of garment. The micro-rib tank top might be a little off."

## How a spot reaches Printful

The app bakes each design into a print file the size of the garment's whole
print area, and the order and mockup lay that file over Printful's print area
exactly (`buildMockupPlacements`, `fullArea` / `backArea`). So where a design
lands on the garment depends on:

1. where Printful's print area sits on the garment (Printful's, fixed), and
2. where the app puts the zone inside the file (ours).

Until now (2) was the tee's zone in inches, scaled by the garment's factor
and centred (`GarmentKind.fileRect`): ×1 for the racerback front, ×0.75 for
its back, ×0.5 for both micro-rib faces.

## The check

Printful's mockup templates (`GET /mockup-generator/templates/{id}`, products
71, 857 and 780, fetched 2026-12-11) give each garment photo and where the
print area sits on it. The zones drawn on them:

![before](m267-spots-before.png)

Grey: Printful's print area. Blue Main, red left chest, orange right chest,
green upper back, magenta collar, gold the Roavvy mark.

| Garment | Finding |
|---|---|
| Tee (71) | Correct. Crest 3.5", ~4" either side of centre, ~4" below the collar; collar and upper back at the top of the back. |
| Racerback front (857) | **Wrong.** The 12" area spans nearly the whole narrow body, so the tee's 4" offset puts the crests in the armholes. |
| Racerback back (857) | **Collar impossible.** The 10"x12" area starts ~9" below the collar, under the racerback. "Collar" and the mark land mid-back. |
| Micro-rib front (780) | **A little off** (the owner's report): 1.75" crests at 2" out, 1.5" down, so low and small; Main only 6" of the 7" area. |
| Micro-rib back (780) | Collar and upper back at the top of the area (~2" below the neckline): as high as Printful prints. Main 6" of 7". |

The app's preview photos are calibrated from the same templates, and agree.

## Fix

`GarmentKind.zoneInches(zone)`: each garment's own spot per zone, in its own
print-file inches (table `_zoneTable` in `garment_kind.dart`); the tee keeps
`PrintZone.inches`. A null entry means the garment doesn't offer the zone.

| Garment | Zone | Spot (in, on the garment's file) |
|---|---|---|
| Racerback | Main front | 0, 0, 12 x 16 |
| | Left / right chest | 3" crest at x 7.6 / 1.4, 2.75" down (3.1" either side of centre) |
| | Main back | 0, 0, 10 x 12 |
| | Upper back | 0.75, 0.4, 8.5 x 4.25 |
| | Collar | not offered |
| Micro-rib | Main front / back | 0, 0, 7 x 8 |
| | Left / right chest | 2.25" crest at x 4.475 / 0.275, 1" down (2.1" out, ~2" below the neckline) |
| | Upper back | 0.5, 0.35, 6 x 3 |
| | Collar | 2" centred, 0.35" down (~2" below the neckline) |

After (the back zones are shown pushed below the mark, as printed):

![after](m267-spots-after.png)

Used everywhere a spot is placed:
- `PrintLayout.fileInches(side, kind)`: the spot at the chosen print size,
  shrunk about its top centre, kept below the Roavvy mark on the back.
- `PrintLayout.mockupRectFor`: the app preview (`fileInchesToMockup`).
- `tshirtPrintSpec`: the print file sent to Printful.
- `PrintLayout.sizeLabelFor`: the size shown under the slider (the rib's
  crest now reads 2.5″ × 2.5″, not the tee's 3.5″).
- `GarmentPlacements.allowsZone`: the racerback no longer offers Collar
  (nor the Lab's Front + neck preset).

Server: no change. The files are full-area files, laid over Printful's area
as before.

## Open

- On the racerback the Roavvy mark, drawn into the back file, sits at the
  top of the back area, mid-back, not under the collar. Moving it to the
  inside label whenever the back prints would need Printful to accept
  `label_inside` beside `back` on product 857. Not changed.

## Tests

- `packages/design_studio/test/m267_garment_spots_test.dart`: the tee keeps
  its zones; crests mirrored and inside the area (racerback 3" at 3.1",
  rib 2.25" at 2.1" and 1" down); Main fills each area; no racerback
  collar; layout, preview and size label use the spot; a smaller print
  hangs from the same line; the back stays below the mark on every garment.
- Updated: `m259_garment_placements_test.dart` (the racerback has no
  collar), `m252_tank_test.dart` and `m253_rib_tank_test.dart` (the new
  spots in the print files).
