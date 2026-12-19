# M327: Every achievement on the path

Part of [M325–M344](m325-m344-plan.md). ADR-197. Phase 1. Area: `apps/mobile_flutter` unless noted.

## Scope
- Show all unlocked achievements on the path at the date they were
  unlocked. That covers countries, continents, trips, regions, passport,
  UNESCO and year_countries; today only country counts appear (about 15 of
  54).
- **Node shapes:**
  - Milestone: an r30 diamond in the tier colour with a soft glow and a
    category glyph (globe, plane, passport, columns for UNESCO, calendar).
  - Cluster: two or more achievements on the same day or the same trip.
    It shows a "+N" badge, and tapping it opens a list sheet. There is at
    most one cluster per year section, so trips stay the main line.
- **Placement:**
  - Use `unlockedAt`.
  - Where the unlock time is the scan time (a back-filled history), place
    the node at the trip that crossed the target instead, using the
    existing crossing logic, generalised.
- The achievement sheet reuses `AchievementDetailSheet`. Its shirt button
  stays behind the ADR-180 gates.

## Acceptance
- Model tests: each category is placed; a cluster forms; a back-filled
  unlock goes to the crossing trip.
- A visual check on a test account with more than 30 achievements: no
  overlaps, and the path stays readable.
