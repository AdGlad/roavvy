# M343: Journey experiments

Part of [M325–M344](m325-m344-plan.md). ADR-197. Phase 3. Area: `apps/mobile_flutter` unless noted.

## Scope
- **User states that follow the trip cycle:** new, current (opened within
  30 days), reactivated after a trip (a new scan with new finds after more
  than 30 days), and dormant between trips.
  - These are computed in analytics (BigQuery export, if enabled) or as
    custom user properties.
- **A/B tests through Remote Config:**
  1. celebration tiers: milestone-only vs beats + moments;
  2. next-goal ranking: reachable-first vs closest-first;
  3. Quokka on vs off.
- **Primary metric:** 7-day return after a scan. Secondary: share rate and
  re-scan rate. Guard rails: skip rate and notification opt-out.
- A short results page per experiment goes in `docs/research/`.

## Acceptance
- Experiments run on dev with fake traffic, and the readout is
  reproducible.
- No test changes anything the user has already earned.
