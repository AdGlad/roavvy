# M357: Onboarding v3

Part of [M355–M370](m355-m370-plan.md). ADR-199. Phase 1. Area: `apps/mobile_flutter`. Flag `ux_v3_first_run`.

## UX
1. **Where's home?** country picker (search + suggestions from locale);
   skippable. Used for distance, records and recap copy.
2. **How many countries do you think you've been to?** slider 0–60, playful;
   skippable. The first scan result shows "You guessed 8. You've been to 13!"
3. **Photo explainer:** one screen ("We read where your photos were taken, on
   your phone; photos never leave it") → iOS prompt. Limited access explained
   on the result with "Allow all photos".
4. **Notification ask** moves to the first scan result with a value line
   ("We'll tell you when a memory turns one"), once; not on Welcome.
- Replace random stock onboarding images with existing app art (map,
  flags); no generated images.

## Architecture
- `OnboardingProfile` (local + synced): homeCountry, firstGuess.
- Reuse the unreachable permission panels from `scan_screen.dart:2217` for the
  explainer where possible.

## Acceptance
- 3 taps from Welcome to the iOS photo prompt.
- Guess shown on the first result; skip paths work; VoiceOver labels.
