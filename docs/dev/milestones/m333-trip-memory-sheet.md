# M333: Trip memory sheet

Part of [M325–M344](m325-m344-plan.md). ADR-197. Phase 2. Area: `apps/mobile_flutter` unless noted.

## UX (replaces the `TripDetailSheet` layout)
1. **Photo strip:** swipeable full-width thumbnails from that trip (from
   the PhotoKit asset ids already stored by the scan). Tapping one opens
   it full screen.
2. **Trip stats row:**
   - nights;
   - photos (`photoCount`);
   - places (distinct cities, if available);
   - UNESCO sites in that country that you've visited;
   - a first-visit badge.
3. **Actions:** Share trip card, View on Map, Edit dates.
4. **Tees:** one compact row at the bottom (ADR-180).

## Architecture
- **Trip photos:** a Swift-bridge method `photosForTrip(start, end, bbox,
  limit: 30)` that reuses the scan's photo index. Thumbnails are
  downscaled, cached and never uploaded.
- **Trip share card:** a new `ShareCardStyle` "Trip" in the share-card
  engine (M303).
  - A photo picker that starts empty: the user chooses 1–4 photos.
  - Location metadata is stripped from the exported image.

## Acceptance
- A trip with no photos still looks complete (flag hero fallback).
- Sharing a trip awards XP once (M330).
- No photo leaves the device unless the user shares it.
