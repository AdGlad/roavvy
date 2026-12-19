# M354: Community comparisons and a public travel report (later)

Part of [M345–M354](m345-m354-plan.md). ADR-198. Area: `apps/functions`, app, `apps/web_marketing`. **Owner decision
needed before any work.**

## Idea
- Flattering, privacy-safe comparisons ("You visited more new countries
  than 80% of Roavvy travellers this year"), shown only when the user is in
  the top half.
- A public "Roavvy travel report" each December (top destinations, most
  popular new countries), doubling as PR (Duolingo publishes one yearly).

## Open questions
- Aggregates need a Cloud Function over per-user yearly summaries: what is
  uploaded, k-anonymity threshold, opt-out, and App Store privacy label.
- Minimum user base for meaningful percentiles.

## Acceptance (if approved)
- A privacy review and an ADR before code.
