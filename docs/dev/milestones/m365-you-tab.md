# M365: You tab

Part of [M355–M370](m355-m370-plan.md). ADR-199. Phase 4. Area: `apps/mobile_flutter`. Flag `ux_v3_structure`.

## UX
- Tabs: **Map · Journey · Play · You** (+ Tees when commerce is on).
- You = profile header (avatar initial, level chip, XP bar, badges count,
  records count; tap → Badges), Save your map (if anonymous), the Stats
  story (M364), then Settings: Celebrations, Notifications (M366), Privacy,
  Orders, Account, Legal, About, Dark mode, Sign out.
- The Map ⋯ menu keeps only map actions (rescan, replay, share map).

## Acceptance
- Every former menu item reachable from You; deep links updated; tab state
  restored.
