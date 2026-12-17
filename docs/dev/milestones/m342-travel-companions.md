# M342: Travel companions (opt-in)

Part of [M325–M344](m325-m344-plan.md). ADR-197. Phase 3. Area: `apps/mobile_flutter` unless noted.

## Scope
- Invite a companion by link. Once both accept, trips that overlap in date
  and country can be marked **"together"**. The node then shows both
  avatars and a shared "countries together" count.
- The design is cooperative only: no leaderboards, no leagues, and nothing
  either person can lose.
- Privacy: nothing is shared until both accept; either can unlink at any
  time, and the shared data is then removed.

## Architecture
- A Firestore `companions/{pairId}` document with both uids and the shared
  trip ids only (no photos, no locations), plus security rules and a
  Cloud Function to match overlaps.
- Dev first; prod deploy only with the owner's approval.

## Acceptance
- Rules tests: a stranger can't read; unlinking removes the data.
- An end-to-end test with two dev accounts.
