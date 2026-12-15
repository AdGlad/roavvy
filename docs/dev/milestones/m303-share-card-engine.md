# M303: Share-card engine

Part of [M303–M310](m303-m310-plan.md). ADR-193. Area: `apps/mobile_flutter`.

## Scope
- **`ShareCardData`** (new, `lib/features/share_card/`), built from the
  providers in one place:
  - countries, continents (of 7), trips, % of world (count ÷ 195, one
    decimal under 10%, whole number above)
  - first and latest year, most-visited country and its trip count
  - new-this-scan codes (optional), level and level label
  - optional display name
- **`ShareCardStyle`** interface: `paint(Canvas, Size, ShareCardData,
  ShareCardFormat, double t)`. `t` is animation time 0…1; still images
  use `t = 1`. The same code draws the image and every video frame (M307).
- **`ShareCardFormat`**: `story` 1080×1920 and `post` 1080×1350, each with
  the platform safe areas as insets.
- **Renderer:** draws with `PictureRecorder` straight to a
  `ui.Image` at full size; no off-screen widget, no `RepaintBoundary`.
  SVG flags are pre-loaded to `ui.Image`s before painting.
- **Font:** bundle one display face (open licence, e.g. Archivo Black) and
  register it in `pubspec.yaml`. Body text keeps the system font.
- Encode PNG on a background isolate. Output to the temp folder as
  `roavvy-<style>-<format>.png`.

## Acceptance
- Unit tests for `ShareCardData` (empty, 1 country, 195+ codes, new codes
  not in the visited set, no trips).
- Golden tests for a test style at both formats.
- Rendering a 1080×1920 card takes under 500 ms on an iPhone 12.
