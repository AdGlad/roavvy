# M304: The Lit Globe card

Part of [M303–M310](m303-m310-plan.md). ADR-193. Area: `apps/mobile_flutter`.

## Scope
- A `ShareCardStyle` that draws:
  - a night-blue globe (reuse `globe_painter.dart` projection and
    `polygonsProvider`), rotated so the most countries face the camera
  - visited countries filled gold with a soft glow; new-this-scan countries
    green; unvisited countries faint
  - the hero number (countries) in the display font, with "countries · N%
    of the world"
  - up to three chips: continents, "+N this scan", level label
  - a top line "My world · 2014–2026" and the footer "roavvy.com · ROAVVY"
- Story layout puts the globe in the upper half and stats below; Post
  layout puts them side by side if it reads better (decide in golden review).
- `t` drives the animation for M307: the globe turns a little, countries
  light up in the order of first visit, then the number counts up.
- Small-country handling: countries under a minimum on-screen size get a
  gold dot so islands still show.

## Acceptance
- Goldens: 1, 12, 34 and 120 countries; with and without new codes; both
  formats.
- Owner reviews the goldens on device (dev build) before M305 starts.
