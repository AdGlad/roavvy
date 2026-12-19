# M347: Recap player

Part of [M345–M354](m345-m354-plan.md). ADR-198. Phase B. Area: `apps/mobile_flutter`.

## Architecture
- `RecapScript` (pure): `YearInTravelData` + `RecapChoices` → ordered
  `List<RecapSlide>` with a kind, a duration and whether it waits for
  input. Home years get their own script.
- `RecapPlayer` (widget) replaces the Year in Travel page view:
  - auto-advance with `recap_slide_ms` (Remote Config, default 5000; map
    7000); progress segments fill in real time;
  - hold anywhere to pause; tap right third = next, left third = back;
    swipe down = close;
  - interactive slides wait (segment pulses) until answered or skipped;
  - pauses when the app goes to the background.
- Beats use one helper, `RecapBeat` (count-up, stamp, draw, reveal), that
  reads the celebration mode (Full / Calm / Off) and Reduce Motion and
  fires the haptic and sound from the plan's table.

## UX
- Motion and haptics exactly as the plan's tables.
- VoiceOver: auto-advance stops; each slide reads its fact as one sentence;
  Next and Back are buttons.

## Acceptance
- Unit tests for `RecapScript` (orders, home year, skipped slides).
- Widget tests: auto-advance, hold, tap zones, background pause, Reduce
  Motion shows final values, Off mode fires no haptics.
