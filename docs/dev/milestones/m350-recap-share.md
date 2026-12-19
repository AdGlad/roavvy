# M350: Share v2

Part of [M345–M354](m345-m354-plan.md). ADR-198. Phase C. Area: `apps/mobile_flutter`, `packages/shared_models`.

## UX
- **The slide is the card**: Share on any slide exports that slide at
  1080×1920 with "made with Roavvy" in the action band.
- A final **Share** slide offers, in order: the persona card (default), the
  trip-of-the-year card, the numbers card, and Share all.
- **Share to unlock**: the first share of a year unlocks a hidden
  "{year} in Travel" surprise badge and +30 XP, shown as a beat.
- A tee offer may follow the share slide only, behind ADR-180 gates.

## Architecture
- Badge is a surprise-badge rule (M335 engine) keyed by year; XP via a new
  capped `XpEvent.recapShared` (once per year).
- Reuse the M303 share pipeline (PNG, IG Stories).

## Acceptance
- Sharing twice awards once; offline share awards on next sync without
  duplication.
- Cards match their on-screen slides (golden tests).
