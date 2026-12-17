# M339: Year in Travel recap

Part of [M325–M344](m325-m344-plan.md). ADR-197. Phase 3. Area: `apps/mobile_flutter` unless noted.

Builds on M310 (Travel Wrapped carousel). Where they overlap, M310's
engine is reused.

## UX
- From 1 December, a special node appears at the top of Journey: "Your
  2026 in travel". It opens a 5–6 slide story:
  - countries and trips;
  - first visits;
  - the biggest trip unit;
  - records;
  - the map lit up;
  - your **traveller persona**.
- **Personas** flatter every pattern, so people with modest stats share
  too. Examples: The Collector (many countries), The Deep Diver (one long
  trip), The Weekender (short trips), The Returner (favourite places), The
  Trailblazer (a new continent).
- Each slide can be shared (1080×1920); there is also a Share all option.

## Acceptance
- Persona rules are unit-tested; every account gets exactly one persona.
- A year with zero travel gets a kind "home year" version, not an empty
  state.
