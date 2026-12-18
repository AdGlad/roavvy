# M368: UX v3 release

Part of [M355–M370](m355-m370-plan.md). ADR-199. Area: all. **Owner approval required.**

## Steps (per phase)
1. Phase 0 (M355) can ship in the next app release without a flag.
2. For each phase: dev build on the owner's iPhone, TestFlight, App Store
   release with the phase flag off, then turn `ux_v3_*` on in prod with the
   owner's approval.
3. Watch guard rails for a week (notification opt-outs, tee conversion,
   crash-free sessions).

## Acceptance
- Owner sign-off per phase.
