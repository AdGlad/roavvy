# M286: Overview dashboard

Part of [M283–M292](m283-m292-plan.md). ADR-191. Area: `apps/web_marketing/src/me/pages/Overview.tsx`.

## Goal
The first screen after sign-in answers "how much of the world have I seen?"
at a glance.

## Content (see the wireframe in the plan)
- **Greeting** (first name from `displayName`, else none) and
  "Last synced …", with **Refresh**.
- **Stat tiles** (2×4 on desktop, 2-column on phones). Each tile has a big
  number and a one-line label:
  - countries;
  - % of world;
  - continents x/6;
  - trips;
  - achievements x/54;
  - first trip year;
  - latest trip;
  - level (M290; otherwise "Update the app to see your level").
- **Continent progress:** six horizontal bars (visited / total), ordered by
  coverage, linking to Global.
- **This year versus last year:** countries, trips and days abroad, with ▲/▼.
- **Latest travel:** the last 3 trips (country, dates, days). "See all trips"
  links to Trips.
- **Next achievements:** the 3 closest locked achievements, with progress.

## Design system
- Tailwind with the site's existing tokens. Add stat-tile and progress-bar
  components to `src/me/components/`.
- Tabular figures for numbers. Charts are plain SVG or CSS, with no chart
  library for this page.
- Dark mode follows the site, and it must have WCAG AA contrast.

## States
- **Loading:** skeleton tiles.
- **No data:** an empty-state card with steps for the app.
- **Error:** a retry message.
- **Partial** (no trips): the tiles that need trips show "—" with a hint.

## Acceptance
- Matches the plan's wireframe on a 375 px phone and a 1280 px desktop.
- The owner's numbers match the app.
- Lighthouse accessibility ≥ 95 on `/me`.
