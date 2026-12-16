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
