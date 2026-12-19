# M353: Release

Part of [M345–M354](m345-m354-plan.md). ADR-198. Area: all. **Owner approval required.**

## Steps
1. Dev build on the owner's iPhone with `year_recap_v2` on; walk through a
   travel year, a home year and the archive.
2. TestFlight (internal groups).
3. App Store release with the flag off; turn `year_recap_v2` on in prod
   only with the owner's approval (ideally before 1 December).
4. One release later: delete `features/year_in_review/`, the M310 recap
   entry and `YearInReviewService`.

## Acceptance
- Owner sign-off on the device walkthrough.
- Crash-free sessions unchanged; skip-rate guard rail checked after a week.
