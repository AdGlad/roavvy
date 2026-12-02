# M242 — New country: a celebration, then a tee (no travel card)

**Owner goal:** when a new country is discovered, replace the "Create a travel card" option with a celebration followed by an offer to buy a T-shirt.

## Before
The scan summary showed a "Create a travel card →" link (M40), and the milestone and level-up sheets each had a "Create a travel card" button. These sheets came before the country celebration and its "Wear it" tee offer (M222).

## Now
- **Scan summary (new countries):** the travel-card link is gone. The primary button is **Celebrate** (`scan-celebrate`). It runs the milestone/level-up celebrations, then the country celebration (DiscoveryOverlay, or the carousel for several countries), then the **Wear it** tee offer (one shirt for 2+ countries when a design takes them all, M241), then the map.
- **Milestone sheet:** celebration and Share only. The scan flow no longer passes `onCreateCard`.
- **Level-up sheet:** a celebration only. "Create a travel card" and "Later" became one **Continue** button.
- The tee offer keeps its M222 guard rails: commerce on, tee suggestions on, not the first import, not muted by "Not now" (7 days), and a design that fits. With commerce off (the current prod build), the flow is the celebration, then the map.
- Travel cards themselves are untouched: still reachable from the map and the cards screens.

## Tests
- `test/features/scan/celebrate_then_tee_test.dart`: Celebrate leads to the celebration, then the tee offer; with commerce off, the celebration and then the map.
- The scan summary and level-up sheet tests are updated.
