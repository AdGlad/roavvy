# M288: Countries table and Trips & years dashboards

Part of [M283–M292](m283-m292-plan.md). ADR-191. Area:
`apps/web_marketing/src/me/pages/{Countries,Trips}.tsx`.

## Countries
- A sortable, filterable table with these columns:
  - flag emoji (text, not an image) and name;
  - continent;
  - first visited;
  - last visited;
  - trips;
  - days;
  - rarity;
  - source ("From photos", "Added by you").
- **Filters:** continent and rarity; search by name.
- **Summary row:** totals.
- **Export:** "Download CSV" (client-side, the user's own data).
- **Phones:** rows collapse to cards.

## Trips & years
- **Countries per year:** a stacked bar of new versus revisited countries.
- **Trips per year,** and **days abroad per year**.
- **Records:**
  - longest trip;
  - most-visited country;
  - busiest year;
  - most countries in one year;
  - longest gap without travel;
  - first-ever trip.
- **Trip list:** grouped by year, newest first. Each trip shows the country,
  dates and days, and is marked when added by hand.
- **Year filter:** All years or one year. It drives every chart and the list.
- **Charts:** hand-rolled SVG, or one small library (`visx` or `recharts`)
  shared with M289. Choose one, and keep it under 60 KB gzipped. Each chart
  has an aria-label summary and a table toggle.

## Acceptance
- Totals match the Overview, and the owner's year counts match the app's
  timeline.
- The CSV opens in Numbers or Excel with correct dates.
