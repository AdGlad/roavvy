# M358: Scan you can leave, one-button result

Part of [M355–M370](m355-m370-plan.md). ADR-199. Phase 1. Area: `apps/mobile_flutter`. Flag `ux_v3_first_run`.

## UX
- **First reveal** stays full screen (globe, countries appear) for the first
  3 countries or 10 s, then collapses to a **scan pill** above the tab bar:
  "Scanning · 42% · about 2 min · 9 countries". Tap the pill to reopen.
- Light haptic per new country (throttled), respecting Celebrations mode.
- **Result panel**: headline ("13 countries in your camera roll"), the M357
  guess line, XP earned, ONE primary button **See it on your Journey**
  (plays the M332 reveal and celebrations), secondary **Share**, and the
  Save your map card (M356). No tee button (M367).
- A scan that finds nothing new shows "Nothing new this time" with Journey
  as the only button, instead of closing after 4 s.

## Architecture
- Scan runs in a service owned by the shell, not the overlay; lifecycle-safe
  pause/resume when backgrounded; progress stream feeds the pill.
- Percentage and time estimate from assets processed / total.

## Acceptance
- User can switch tabs during a scan and the scan completes.
- Result has one primary button; celebrations play without "See highlights".
- Interrupted scans resume without re-awarding XP.
