# M335: Personal records and surprise badges

Part of [M325–M344](m325-m344-plan.md). ADR-197. Phase 2. Area: `apps/mobile_flutter` unless noted.

## Scope
- **Records** (new rule type in the shared_models achievement engine,
  ADR-034):
  - longest trip;
  - most countries in a year;
  - most photos on one trip;
  - furthest north, furthest south, east and west;
  - most continents in a year.

  A record updates when it is beaten, and the path shows the current
  holder.
- **Surprise badges** (hidden until earned), easy for anyone to get, for
  example:
  - New Year abroad;
  - birthday trip (only if the birthday is known);
  - three countries in a day;
  - island hopper;
  - same place, 10 years apart.
- Path nodes are r30 teal hexagons with a trophy glyph. Setting a record
  is a celebration moment (M332).
- XP: a record gives +40 and a surprise badge +60 (values reserved in M330).

## Acceptance
- Rule tests for each record and badge, including ties and back-filled
  history (a record is set once, not repeatedly).
- At least half the surprise badges can be earned with one trip.
