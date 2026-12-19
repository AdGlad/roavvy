# M329: New finds, motion on change, haptics and sound

Part of [M325–M344](m325-m344-plan.md). ADR-197. Phase 1. Area: `apps/mobile_flutter` unless noted.

## UX
- **New finds.** Trips and achievements in `JourneySeenStore.newSinceLastView`
  get:
  - a 3 px gold rim;
  - a "NEW" chip;
  - a one-time 600 ms sparkle;
  - a light-impact haptic as they come into view.

  They stay marked until the user leaves the tab after seeing them
  (`markViewed` on tab exit).
- **Draw-in only on change.** The path draw-in (900 ms) and node drop-ins
  (350 ms spring, 60 ms stagger) play only when the model changed since the
  last view. They no longer play once per app session.
- **Haptics and sound map:**
  - Node tap: selection click.
  - Achievement tap: medium impact.
  - New-find beat: light impact plus a soft "stamp" sound. This is a new
    asset under 0.3 s, licensed or made from existing app sounds; never
    generated.
- **Settings** gets Celebrations: Full / Calm (haptics, no sound) / Off.
  It respects the silent switch (ambient audio session) and Reduce Motion.

## Acceptance
- Tests: the seen store marks and clears; no animation when nothing
  changed.
- On a device: a new scan → open Journey → the new nodes glow and are
  felt; reopening the tab shows no glow.
- Calm and Off are honoured everywhere on Journey.
