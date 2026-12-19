# M360: Play hub and daily quests

Part of [M355–M370](m355-m370-plan.md). ADR-199. Phase 2. Area: `apps/mobile_flutter`, `packages/shared_models`. Flag `ux_v3_habit`.

## UX
- Play opens a **hub**: header (streak, freezes), **Today's Heritage site**
  card, **World Leap** card (best score), **Daily quests** (3), **Monthly
  badge** progress ("Quest days: 6 of 10 in December").
- Quest catalogue (examples): play today's challenge; open a memory; add
  dates to a trip; share any card; replay a World Leap run; visit a country
  page. At least 2 of 3 point into the travel features.
- Quest done = light beat; all 3 = small moment and +XP (inside cap).
- Monthly badge for 10 quest days (surprise-badge engine, M335).
- Heritage chips on Map and Journey side quests stay as shortcuts.

## Architecture
- `QuestEngine` (pure): deterministic daily selection by date + user
  state (never offers impossible quests, e.g. memories without photos);
  completion from app events (`IAnalyticsLogger`-style event bus, local).
- Quest state stored locally per day; synced counts for the monthly badge.

## Acceptance
- Selection tests (deterministic, eligibility), completion from events,
  monthly badge award once, XP within cap.
