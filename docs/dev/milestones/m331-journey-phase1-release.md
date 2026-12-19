# M331: Phase 1 release

Part of [M325–M344](m325-m344-plan.md). ADR-197. Phase 1. Area: `apps/mobile_flutter` unless noted.

## Steps
1. Test on the dev build on iPhone: empty account, a 30-country account, a
   new scan with new finds, Calm and Off modes, VoiceOver labels on nodes.
2. Update the App Store privacy label for Firebase Analytics (owner action
   in App Store Connect).
3. Bump the version to 1.3.0, build and upload to TestFlight.
4. Turn on Remote Config `journey_v2_phase1` for allow-listed testers, then
   for everyone. The owner approves each step.
5. Submit for App Store review, only on the owner's instruction.

## Acceptance
- No crash-free regression in TestFlight; the analytics events arrive; the
  owner signs off on the visuals.
