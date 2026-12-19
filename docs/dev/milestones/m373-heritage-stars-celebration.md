# M373: Stars, tiered celebration and countdown

Part of [M371–M378](m371-m378-plan.md). ADR-200. Area: `apps/mobile_flutter`, `packages/shared_models`. Flag `heritage_v2`.

## Architecture
- `HeritageScore` (pure, shared_models): stars from clues seen and solved
  (table in the plan). History converted (solved rows → stars by clues used).
- Celebration via the CelebrationQueue (ADR-197): 3★ = moment, 1–2★ = beat,
  miss = calm reveal; Celebrations mode and Reduce Motion respected.

## UX
- Result sheet: stars (animated fill), copy per tier, then **+XP** and
  **streak +1** as the closing beat, then one next step.
- **"Next site in 9h 12m"** countdown (local midnight) and a teaser line
  ("Tomorrow: somewhere in Africa") from the server's next day region.
- Share grid uses stars (shapes, not colour only).

## Acceptance
- Score table tests; one celebration per result; countdown correct across
  time zones; share text/image spoiler-free.
