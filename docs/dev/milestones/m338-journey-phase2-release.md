# M338: Phase 2 release

Part of [M325–M344](m325-m344-plan.md). ADR-197. Phase 2. Area: `apps/mobile_flutter` unless noted.

## Steps
1. Test on the dev build: a reveal after a real scan, the trip sheet with
   photos, units and titles, records, side quests, and the Quokka.
2. The owner reviews the moment visuals and the sample titles.
3. Version 1.4.0 to TestFlight, then the Remote Config flag
   `journey_v2_phase2`, staged.
4. App Store review only on the owner's instruction.

## Acceptance
- "Celebration skipped" rate under 60% in TestFlight; no crash
  regressions.
