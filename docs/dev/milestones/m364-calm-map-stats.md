# M364: Calm Map and Stats as a story

Part of [M355–M370](m355-m370-plan.md). ADR-199. Phase 3. Area: `apps/mobile_flutter`. Flag `ux_v3_progress`.

## UX
- **Map:** one banner slot (priority: scan nudge > memory > challenge >
  recap); level chip + "17% of the world" chip at the top; action bar and
  year scrubber unchanged.
- **Stats (later You):** header (level + next goal) → records → badges
  preview → this year (season goal, not the hard-coded 5) → details
  (heatmap, regions, rarest, deepest). Remove duplicates (country count,
  Daily Challenge, next goal).
- **Manually adding a country** plays a beat and awards new-country XP
  once per country.

## Architecture
- `BannerSlot` service per screen with priority and cooldowns.

## Acceptance
- Never more than one banner on Map (test all combinations).
- No duplicated metric on Stats; season goal shown.
