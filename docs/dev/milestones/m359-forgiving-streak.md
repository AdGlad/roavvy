# M359: Forgiving Heritage streak

Part of [M355–M370](m355-m370-plan.md). ADR-199. Phase 2. Area: `apps/mobile_flutter`, `packages/shared_models`. Flag `ux_v3_habit`.

## Architecture
- `HabitStreak` (pure, shared_models): a day counts when played (any
  result); local calendar dates; 1 freeze earned per 7 played days (max 2),
  used automatically for one missed day; never sold; history recomputed
  under the new rule without ever lowering a current streak.
- XP: +10 per played day (`XpReason.sideQuest`, inside the 30/day cap).

## UX
- Streak flame counts days played; solved days show a gold dot in the
  7-day strip; freezes show as ice chips ("Your freeze kept your streak").
- Reminder (via M366 policy when available; else existing service): opt-in
  after the first play, only if today is unplayed, 19:00 local, copy
  "Today's site is waiting: 5 clues, 2 minutes". Never "keep it alive".

## Acceptance
- Unit tests: play-not-solve counts, freezes earned/used/capped, time
  zones, migration never lowers a streak.
- Reminder cancelled when played.
