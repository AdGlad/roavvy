# M313: Country outline detail lines

Part of [M311–M316](m311-m316-plan.md). ADR-194. Area: `scripts/`,
`apps/mobile_flutter/assets/country_detail/`, resolvers.

## Scope
- `scripts/build_country_detail.py`: for every country in `country_paths`,
  the state/province border lines (`ne_10m_admin_1_states_provinces_lines`)
  and the major rivers (`ne_10m_rivers_lake_centerlines`, scalerank ≤ 6),
  clipped to the country, projected with **the same bounds and scale** as
  `build_country_paths.py`, simplified; writes `country_detail/<cc>.json`
  `{w, h, borders: [[x,y]…], rivers: [[x,y]…]}`.
- Resolvers draw them as strokes (borders solid, rivers thinner) for
  `ClipShape.countryOutline` detail.
- Countries with no admin-1 lines (small states) get rivers only, or no
  detail (plain outline).

## Acceptance
- US shows its state lines, AU its states, FR its regions; lines stay
  inside the outline in a render test.

## Outline rebuild (owner, 2026-12-16)
The Philippines Flag Map showed black wedges through the Visayas: the
M171 outline (`country_paths/ph.json`) kept 13 of 96 islands as 4–6-point
shards (a hand-set 0.35° simplification), and the accurate region lines
crossed the gaps. Italy had no Sicily or Sardinia (the "80% mainland" rule).

`scripts/build_country_shapes.py` now rebuilds **both** the outlines and the
detail lines in one pass:
- keeps the old rules about *which* parts show (US without Alaska/Hawaii,
  Russia mainland, far overseas territories dropped), but no 80% rule and
  no 0.35° overrides;
- simplifies once, on the projected shape (1.5 of 1000 units), keeping every
  island of at least ~1 mm on a 25 cm print;
- frames the drawing to everything kept, so no island or exclave runs off
  the print;
- writes `design_studio/qa/country_shapes/report.json` (islands, points,
  drawn vs real area, sliver islands) and flags anything off by >10%.

Results: 237 countries rebuilt (Taiwan's `cn-tw` variant unchanged);
Philippines 13 → 85 islands, Indonesia 15 → 72, Italy 1 → 13, Greece 5 → 61;
drawn area within 2% of the real shape everywhere. Lab QA (Flag Map): 0
failures over 237 countries (was 43); the only warnings are the black lines
disappearing on Black/Navy shirts. Four countries keep one genuinely thin
island (Canada, Chile, Greenland, Norway).

The Lab and its review CLI only offer Flag Map where a country has an
outline, and Flag Emblem where it has a symbol (`SignatureSweep.singleCodes`).

## No interior lines (owner, 2026-12-16)
The owner asked to lose the state / province lines: Flag Map now draws only
the bold outer contour over the flag (`SvgFlagResolver._countryInteriorLines`
= false). Borders and rivers stay in `country_detail/` for a later option.
