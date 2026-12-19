# M328: Back-to-now and collapsing header

Part of [M325–M344](m325-m344-plan.md). ADR-197. Phase 1. Area: `apps/mobile_flutter` unless noted.

## UX
- **Collapsing header.**
  - Fully expanded it shows the three stat chips, the continent dots and
    the share button.
  - When the user scrolls it collapses to a 56 pt bar: "Journey", the
    level badge, a slim XP bar ("120 XP to Pathfinder") and a share icon.
  - Tapping the XP bar opens the existing levels sheet.
- **Back-to-now pill.** After the user scrolls past the first year section,
  a floating "↑ Now" pill fades in at the bottom right. Tapping it animates
  to the top (400 ms) with a selection haptic.
- **Legibility.** The minimum label size is 12 pt, and the year index is
  replaced by the year section headers (M334). Until then the index stays,
  at 11 pt.
- Landscape keeps one-row stats.

## Acceptance
- Widget tests cover the collapse thresholds and the pill appearing and
  disappearing.
- Works with Dynamic Type up to XL without clipping.
