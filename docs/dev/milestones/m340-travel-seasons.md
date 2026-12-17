# M340: Travel seasons

Part of [M325–M344](m325-m344-plan.md). ADR-197. Phase 3. Area: `apps/mobile_flutter` unless noted.

## Scope
- **"N years in a row with a new place"** (a new country or a first-time
  region).
  - Shown in the year section header and the profile.
  - A missed year is quietly marked with a ○ and **never "lost"**: the run
    continues the next time the user travels ("4 of the last 5 years").
- **Optional seasonal goal:** the user sets "3 new countries in 2027". The
  progress arc appears on the next node. There is no penalty if they miss
  it; at the end of the year it says "You reached 2 of 3. Set a new goal?"
- No loss notifications, no paid freezes, and it can be hidden.

## Acceptance
- Rule tests for runs with gaps.
- A copy review: no loss framing anywhere.
