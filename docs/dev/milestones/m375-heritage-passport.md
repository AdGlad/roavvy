# M375: Heritage Passport

Part of [M371–M378](m371-m378-plan.md). ADR-200. Area: `apps/mobile_flutter`, `packages/shared_models`. Flag `heritage_v2`.

## UX
- Every site met (solved or revealed) becomes a **stamp**: photo in a drawn
  stamp frame, stars, date. Passport screen from the result sheet, the Play
  hub and Badges: grid by region, "52 sites discovered", filter solved/met.
- **"You've been here!"** when the site's country is in the user's visits or
  a trip's GPS point is within 50 km: special stamp edge, bigger moment, link
  to that trip/country.
- **"Add to wishlist"** otherwise; wishlist sites appear in the next-goal
  engine as an option ("Visit a site from your wishlist").
- Region badges (10 sites in a region) via the surprise-badge engine.

## Architecture
- `PassportStamp` model (shared_models) from challenge rows; local + synced
  with existing challenge data; matching against trips uses existing trip GPS.

## Acceptance
- Stamp per played day (incl. history); "been here" rules tested; wishlist
  persists and feeds next goal; region badge once.
