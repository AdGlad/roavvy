# M305: Share preview sheet and honest empty states

Part of [M303–M310](m303-m310-plan.md). ADR-193. Area: `apps/mobile_flutter`.

## Scope
- **New sheet** (`showShareCardSheet`) as drawn in the plan's UX section:
  - live preview of the card, swipe between styles (only the Lit Globe
    until M306), Story / Post toggle
  - "Show my level" (on) and "Show my name" (off) switches
  - **Share image** (primary) through `Share.shareXFiles`, with the share
    text "My travels so far, mapped by Roavvy · roavvy.com"
  - remembers the last style, format and switches (shared preferences)
- **Replaces** `showTravelCardPreview` in `journey_result.dart` and the
  Map ⋮ "Share travel card" (`travel_card_share.dart`). Keeps the +30 XP
  award on share.
- **Empty states** (found 2026-12-16):
  - `CommerceEntry.previewWearIt`: when there is no design offer, show a
    snackbar "Tees for your countries are coming soon" instead of returning
    silently.
  - `MyTeesScreen`: if the catalog has no designs, say "New tee designs
    are on the way" instead of "Scan your photos to find yours".

## Acceptance
- Widget tests: sheet opens with defaults; toggles change the preview;
  Share calls the share service with a 1080-wide PNG.
- Widget tests for both empty states.
- On device: share to Messages, WhatsApp and Instagram (post and Story).
