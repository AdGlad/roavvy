# M367: Merch after memories

Part of [M355–M370](m355-m370-plan.md). ADR-199. Phase 4. Area: `apps/mobile_flutter`. Flag `ux_v3_structure`. ADR-180 gates unchanged.

## UX
- Remove "Make my travel shirt" from the scan result panel.
- "Wear it" appears on the **next app open** after a scan with new
  countries (or from the trip/memory sheet tee rows), never right after a
  celebration; 7-day mute and Settings switch kept.
- **After purchase:** a share moment ("My Roavvy tee is on its way") with
  the mockup, then Back to Roavvy.

## Acceptance
- No commerce UI during scan or celebration (test); conversion tracked
  (guard rail: must not fall).
