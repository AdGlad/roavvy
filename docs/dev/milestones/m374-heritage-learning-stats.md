# M374: Learning card, stats v2, one name, accessibility

Part of [M371–M378](m371-m378-plan.md). ADR-200. Area: `apps/mobile_flutter`. Flag `heritage_v2`.

## UX
- **Learning card** at the top of the result: photo (credited), one memorable
  line (server field `hook` from M376, fallback = first sentence of the
  description), "Why it's World Heritage" in plain words (map UNESCO criteria
  i–x to short sentences), then facts and Learn more.
- **Stats v2:** star distribution chart, passport count (after M375), best
  region, average clue solved; "Days played" label with the habit flag; 30-day
  grid shows stars with shapes.
- **Naming:** "Heritage Daily" everywhere (Play hub, Map chip, share,
  notifications, stats).
- **Accessibility:** full Semantics, Dynamic Type for clues and guess row,
  Reduce Motion for all motion.

## Acceptance
- Criteria sentences for i–x; stats tests; VoiceOver labels on every control;
  layout holds at the largest text size.
