# M314: Flag Emblem and Flag Map designs in the Lab

Part of [M311–M316](m311-m316-plan.md). ADR-194. Area:
`packages/design_studio/assets/signature/`, `apps/design_lab`.

## Scope
- `flag_emblem.pack.json` (single country, draft): flag clipped to the
  country's line-art symbol, `clip.detail` black lines. Heroes for the pilot
  countries (GB: Buckingham Palace; alternative: telephone box).
- `flag_map.pack.json` (single country, draft): flag clipped to the country
  outline, state/province + river detail lines.
- Both in `index.json`; Lab Signatures shows them with ink / weight controls
  and a symbol picker for Flag Emblem.

## Acceptance
- Both designs render in the Lab for every pilot country; owner can approve
  them there.
