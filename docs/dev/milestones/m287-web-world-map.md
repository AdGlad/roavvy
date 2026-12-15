# M287: Global view (world map and continents)

Part of [M283–M292](m283-m292-plan.md). ADR-191. Area: `apps/web_marketing/src/me/pages/Global.tsx`.

## Goal
See your footprint on the world: which countries, which continents, how rare.

## Design
- **Map.**
  - An SVG choropleth from Natural Earth 1:110m country shapes (public
    domain). Use TopoJSON, about 100 KB gzipped, loaded only on this page.
  - Render it with `d3-geo` (Equal Earth projection). No map tiles, no
    images and no third-party map service.
- **Shading.**
  - Visited countries get the accent colour, and the rest are neutral
    outlines.
  - Optionally shade by number of trips (1, 2–3, 4+), with a legend.
- **Country hover or tap.** A tooltip or sheet shows the name, first visit,
  trips, days and rarity tier.
  - Keyboard-focusable countries.
  - Small territories the map can't show are listed under the map.
- **Continent selector:** World · Africa · Asia · Europe · N. America ·
  Oceania · S. America. It zooms the map and shows that continent's
  visited / total, its sub-regions (from `continent_subregion_map`) and its
  country list.
- **Rarest places you've been:** the top 5 by rarity tier.
- **Accessibility:** a "View as table" toggle (country, continent, visited)
  replaces the map for screen readers.
- **Code mapping:** Natural Earth uses ISO-3166 alpha-2, with odd cases
  (XK, -99 codes for N. Cyprus and Somaliland). Add a tested mapping to the
  app's codes. Anything unmatched is listed, not dropped.

## Acceptance
- Every effective country of the owner's is shaded, or listed if it's too
  small.
- The map works with touch, mouse and keyboard.
- The page weight added is ≤ 200 KB gzipped.
- If the owner rejects decision 2 (no map), ship only the continent and table
  views.
