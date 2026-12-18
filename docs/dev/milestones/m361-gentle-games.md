# M361: Gentle feedback and game share cards

Part of [M355–M370](m355-m370-plan.md). ADR-199. Phase 2. Area: `apps/mobile_flutter`. Flag `ux_v3_habit`.

## UX
- Heritage wrong guess: soft tone + light haptic + helpful line ("So close:
  240 km north") instead of a buzz and shake. Fail: "Today's site was
  Petra. It still counts for your streak." with Learn more and Share.
- World Leap: fire the haptics already defined in `world_leap_config.dart`;
  kinder end copy ("Splash! 7 hops, your best this week").
- **Image share cards** (1080×1920 and 1080×1080) for both games: grid,
  site or route, streak; text share kept for messages.
- After finishing either game: one next step back into the app (the quest
  list or "See {site country} on your map").

## Acceptance
- Celebrations mode and Reduce Motion respected; share images tested.
