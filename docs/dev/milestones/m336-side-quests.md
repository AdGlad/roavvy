# M336: Side quests beside the path

Part of [M325–M344](m325-m344-plan.md). ADR-197. Phase 2. Area: `apps/mobile_flutter` unless noted.

## UX
- Two small round bubbles sit beside the next node:
  - **Heritage Challenge:** shows today's state and the existing 🔥 streak;
    tapping it opens the challenge.
  - **World Leap:** shows the best score; tapping it opens the game.
- They are a soft secondary colour and must not compete with the next
  node.

## Scope
- World Leap awards XP: +10 per completed run, capped at +30 a day.
- The Heritage Challenge keeps its own streak. The path never shows a
  "travel streak".
- Notifications: none new. The existing streak reminder stays within a
  budget of one a day at most, with no loss-threat wording.

## Acceptance
- The daily XP cap is enforced, and the bubbles update after play.
- Analytics logs `journey_sidequest_tap`.
