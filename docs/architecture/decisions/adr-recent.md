<!-- Recent ADRs (ADR-100 to ADR-149). Load when introducing new patterns. -->

## ADR-149 — M98 Achievement-Driven Merch: Shared Rendering Layer + AchievementMerchOptionScreen

**Status:** Accepted

**Context:**
M97 wired "Make a Tee" / "Create" buttons in `AchievementGallery` and `MerchMomentsSection`
to `MerchCountrySelectionScreen` (the legacy blank-slate flow). The correct modern flow —
preset-driven option selection → `LocalMockupPreviewScreen` → `MerchOrderConfirmationScreen`
→ Shopify — is already used by Memory Pulse via `PulseMerchOptionScreen`. The rendering
widgets in that screen (`_OptionCard`, `_CustomOptionCard`, `_SectionHeader`) are private,
preventing reuse by an achievement-based sibling screen.

**Decisions:**

1. **Extract shared rendering widgets**: The private sealed list-item types (`_ListItem`,
   `_HeaderItem`, `_OptionItem`, `_CustomiseItem`), auto-tune helpers (`_autoTuneStamps`,
   `_autoTuneCodes`), `_backCardAspectRatio`, `_templateLabel`, `_SectionHeader`,
   `_OptionCard`, and `_CustomOptionCard` are extracted from `pulse_merch_option_screen.dart`
   into a new file `lib/features/merch/merch_option_list_widgets.dart` with public visibility.
   `MerchOptionCustomCard` simplifies the original by removing the three unused parameters
   (`hero`, `allTrips`, `allCodes`) that were never accessed in the `onTap` body.

2. **`pulse_merch_option_screen.dart` is a mechanical refactor only**: All private types are
   replaced with the imported shared equivalents. The public constructor, parameters, and
   behaviour of `PulseMerchOptionScreen` are unchanged. Memory Pulse regression risk is zero.

3. **`AchievementMerchOptionScreen`**: A `ConsumerWidget` taking only `Achievement achievement`.
   It reads `effectiveVisitsProvider` + `tripListProvider` itself. Option scope is resolved
   from the achievement's `category` and `progressTarget` (see resolution table). Options are
   generated as `PulseMerchOption` instances and rendered using the shared widgets. It navigates
   to `LocalMockupPreviewScreen` on tap — exactly the same convergence point as `PulseMerchOptionScreen`.

4. **Achievement scope resolution**:
   - `countries`, target=1 → first visited country only
   - `countries`, target ≤ 25 → first `progressTarget` countries by `firstSeen`
   - `countries`, target > 25 → all visited countries
   - `continents` → all visited countries
   - `trips` → first `progressTarget` trips by `startedOn`; codes = unique codes from those trips
   - `thisYear` → countries with `firstSeen.year == currentYear`; trips from that year

5. **Call-site simplicity**: `_MerchChip` (achievement_gallery.dart) and `_MerchMomentTile`
   (merch_moments_section.dart) each pass only their existing `achievement` field to
   `AchievementMerchOptionScreen`. No additional data threading required at call sites.

**Consequences:**
- `pulse_merch_option_screen.dart` is refactored but externally identical.
- `merch_option_list_widgets.dart` is a new pure UI file; no new providers, services, or DB changes.
- `achievement_merch_option_screen.dart` is a new screen that reads existing providers.
- `MerchCountrySelectionScreen` is no longer imported by stats widgets.
- Downstream pipeline (`LocalMockupPreviewScreen` → `MerchOrderConfirmationScreen`) is unchanged.

---

## ADR-140 — M87 Passport PDF: Raster-Embed Strategy, Page Model, and Preview Architecture

**Status:** Accepted

**Context:**
M87 generates a multi-page "Passport Book" PDF from the user's stamp collection. The existing rendering pipeline (`StampPainter` + `PassportLayoutEngine`) produces stamps via Flutter `Canvas` / `ui.PictureRecorder`. A PDF generation approach must reuse this pipeline without duplicating drawing logic, fit entirely on-device, and produce a file shareable via iOS share sheet.

**Decisions:**

1. **Raster-embed strategy**: Each PDF page is rendered to a PNG `Uint8List` using `ui.PictureRecorder` + `StampPainter`, then embedded as a full-bleed raster image in the PDF via the `pdf` package (`pw.MemoryImage`). This reuses all existing stamp drawing logic unchanged and avoids reimplementing it in the `pdf` package's coordinate system.

2. **`pdf` package (pure Dart)**: Added as a direct dependency of `mobile_flutter` only. No native code. No Firestore writes. Package boundary is `apps/mobile_flutter/pubspec.yaml` — no changes to `packages/`.

3. **Page coordinate conversion**: PDF uses points (1/72 inch). A6 at 300 DPI = 1240 × 1748 px. Conversion: `pt = px * 72 / 300`. Cover and stamp pages are rendered at pixel dimensions; the PDF page format uses point equivalents.

4. **`PassportPdfResult`**: `generate()` returns a single result object containing both `pdfBytes: Uint8List` and `pages: List<Uint8List>` (per-page PNGs). This avoids double-rendering — the same PNG images are used for both PDF assembly and the in-app `PageView` preview.

5. **Serial page rendering**: Pages are rendered one at a time (`await renderPage()` in a loop) rather than in parallel with `Future.wait`. This bounds peak memory — a 10-page passport at 1240×1748 would consume ~210 MB of image buffers if all were decoded simultaneously. Serial rendering keeps memory closer to ~25 MB per page.

6. **`PassportBookScreen` receives data directly**: Data is passed as constructor parameters (`List<TripRecord> trips, List<String> countryCodes`) — no Riverpod watch inside the screen. The provider read happens in `card_editor_screen.dart` before navigation, consistent with how `CardImageRenderer` and `LocalMockupPreviewScreen` receive their data.

7. **No PDF viewer library**: The in-app preview shows the pre-rendered PNG page images in a `PageView`. No additional PDF viewer dependency needed. The raw PDF file is only accessed at share time.

8. **No caching**: PDFs are generated fresh on each `PassportBookScreen` open and written to `getTemporaryDirectory()`. Caching (keyed by stamp hash) is deferred.

**Consequences:**
- `pdf: ^3.10.8` added to `apps/mobile_flutter/pubspec.yaml`.
- No changes to `packages/`, `shared_models`, or any existing repository or service.
- No Drift schema change.
- `PassportLayoutEngine.layout(forPrint: true)` is reused per-page with A6 pixel dimensions.
- `card_editor_screen.dart` gains a "Book" action button (passport template only).

## ADR-134 — M89 On-Device Hero Image Detection Pipeline

**Status:** Accepted

**Context:**
M89 introduces a hero image system that selects the single best representative photo per trip, labels it using on-device ML (iOS Vision framework), and persists structured label records in SQLite. Key constraints: photos must never leave the device; scan performance must be unaffected; labels must use a controlled Roavvy vocabulary rather than raw ML output.

**Decisions:**

1. **Two-phase pipeline**: Candidate selection (metadata-only, during scan) is separated from Vision labelling (post-scan, background). Scan result screen appears before labelling starts.
2. **Vision `VNClassifyImageRequest`**: On-device Core ML classification. `isNetworkAccessAllowed = false` on all `PHImageManager` requests. 200×200 px thumbnails only — no original fetch.
3. **Label normalisation**: Raw Vision `identifier` strings are mapped to a fixed Roavvy vocabulary (`LabelNormalizer.swift`) before crossing the MethodChannel. Unknown identifiers are discarded. Only labels with confidence >= 0.35 are used.
4. **`assetId` scope**: PHAsset local identifiers are stored in Drift only. They extend the ADR-002 local-only constraint to the `hero_images` table. `assetId` and `thumbnailLocalPath` are explicitly excluded from all Firestore writes.
5. **`isUserSelected` guard**: If a hero image row has `isUserSelected = true`, neither a re-scan nor background analysis may modify it. User overrides are permanent until the user explicitly resets.
6. **Drift schema v11**: New `hero_images` table. Upsert on re-scan. Migration v10 → v11 is additive (new table only).
7. **Firestore sync deferred**: Hero metadata sync to Firestore is out of scope for M89. Local SQLite only. Sync added in a later milestone when hero images surface in UI.
8. **MethodChannel**: New `roavvy/hero_analysis` channel (separate from `roavvy/photo_scan`). Single method `analyseHeroCandidates({tripId, assetIds})`. Registered in `AppDelegate.swift`.

**Consequences:**
- Drift schema increments to v11; migration is additive (no data loss).
- New `HeroImages` table in `RoavvyDatabase`; code-gen must be re-run after T2.
- `HeroImage` and `HeroLabels` models added to `shared_models`; zero new dependencies.
- iOS target minimum iOS 13 sufficient for `VNClassifyImageRequest`; `VNDetectImageApertureScoreRequest` (quality score) gated behind `#available(iOS 16, *)`.
- `HeroAnalysisService` uses `compute()` to avoid blocking the main isolate.

## ADR-133 — M88 Passport WYSIWYG: Full-Screen Preview, RepaintBoundary Capture, and Layout Lock

**Status:** Accepted

**Context:**
Three linked problems in the passport card editor:
1. Control widgets (title, shuffle, size, scatter, year slider, country chips) occupy significant vertical space above the card, leaving the card preview undersized.
2. Tapping "Print" calls `CardImageRenderer.render()` with `forPrint: true`, which uses different margins (3% vs 8%) and ignores `sizeMultiplier` in the print path, producing a layout that does not match what the user designed on screen.
3. `LocalMockupPreviewScreen` does not receive `stampSizeMultiplier`, `stampJitterFactor`, or `stampLayoutSeed`, so stamp-colour re-renders use default layout values (sizeMultiplier=1.0, jitterFactor=0.4, seed=null), diverging further from the user's design.

**Decisions:**

**1. Full-screen card with floating controls (passport only)**
The passport editor body becomes a `Stack`. The card widget (wrapped in its existing `RepaintBoundary`) fills 100% of the body via `Positioned.fill`. All controls float over the card in frosted-glass overlay strips:
- Top strip: title field + Shuffle button (amber outlined).
- Second strip: Size slider | Scatter slider (compact, side-by-side).
- Third strip (conditional): year range slider, then country chips — each only rendered if applicable.
- Bottom bar: Share + Print buttons with a translucent background anchored to the bottom safe area.

The `InteractiveViewer` wrapping the card sits beneath all overlay widgets; `AbsorbPointer` is NOT used on the card since the overlay widgets naturally receive their own gestures only. Non-passport templates retain the existing Column layout unchanged.

**2. WYSIWYG capture for Print**
For the passport template, `_navigateToPrint` captures artwork by calling `boundary.toImage(pixelRatio: 3.5)` on the `_previewKey` `RenderRepaintBoundary` — the same path as the Share flow — instead of calling `CardImageRenderer.render()`. `CardImageRenderer` is still used for non-passport templates where `forPrint: true` layout differences are intentional. This ensures the print artwork is exactly the card the user sees.

**3. Layout params threaded to LocalMockupPreviewScreen**
`LocalMockupPreviewScreen` receives three new optional params: `stampSizeMultiplier` (default 1.0), `stampJitterFactor` (default 0.4), `stampLayoutSeed` (default null). `_renderVariant` forwards them to `CardImageRenderer.render()`. These are only meaningful for the passport template; other templates ignore them (their defaults are correct).

**4. Passport config lock on merch screen**
When `_template == CardTemplateType.passport`, the inline config panel renders only the stamp colour picker. All other sections (transparency, date colour, timeline colour, front ribbon mode) are hidden. This is a conditional `if` guard around each section, not a structural change.

**Consequences:**
- Passport card preview is ~40% taller (fills full body height).
- Print artwork is always pixel-for-pixel identical to the on-screen preview.
- Stamp-colour changes on the merch screen preserve the user's size/scatter/seed layout.
- `LocalMockupPreviewScreen` constructor gains three optional params (backwards compatible; all existing callers pass nothing, receiving defaults).
- `CardImageRenderer.render()` is still called for non-passport print paths; no change there.



## ADR-132 — M86 Globe Auto-Rotation and External Navigation via globeTargetProvider

**Status:** Accepted

**Context:**
M86 adds two dynamic behaviours to `GlobeMapWidget`: (1) a slow continuous east→west auto-rotation
to make the map feel alive, and (2) snap-to-country animation driven by external widgets (the
country flag strip). Both require the globe to accept commands from outside its own gesture
handling, and both must co-exist without interfering with each other or with user drags.

**Decision:**
- **Auto-rotation**: Use a `Ticker` (via `TickerProviderStateMixin`) that increments `_projection.rotLng`
  by −0.0015 rad/frame (~5°/sec). The ticker pauses when `_isInteracting` is true (set in
  `onScaleStart`) and resumes 2 s after `onScaleEnd` via a `Timer`. If a snap animation is
  running, the ticker also pauses. Large gaps between ticks (>120 ms) are discarded to prevent
  jump-frames on resume.
- **Snap animation**: An `AnimationController` (`_snapController`, 900 ms, `easeInOut`) linearly
  interpolates `rotLng` and `rotLat` from current to target. Target is set by external code via
  `globeTargetProvider` (a `StateProvider<(double lat, double lng)?>` in `providers.dart`).
  `GlobeMapWidget.build` uses `ref.listen(globeTargetProvider, ...)` to detect changes and call
  `_animateTo`, then resets the provider to null via `addPostFrameCallback`.
- **Shortest-path longitude**: `_animateTo` normalises the `rotLng` difference to [−π, π] to
  always spin the globe the short way around.

**Consequences:**
- `GlobeMapWidget` is now a `TickerProviderStateMixin` widget (was plain `ConsumerStatefulWidget`).
- `onScaleEnd` is newly handled (previously absent) to gate the interaction-pause timer.
- `globeTargetProvider` lives in `core/providers.dart`; any widget with a `WidgetRef` can
  command the globe without holding a reference to the widget itself.

---

## ADR-130 — M77 Scan Screen Pre-load: Globe and Country List Show Existing Visits

**Status:** Accepted

**Context:**
When a user opens the scan screen and a scan starts (including the automatic incremental scan on
app open), the globe widget (`_ScanGlobeWidget`) and the country list (`_LiveCountryList`) both
start empty — they only receive `_liveNewCodes` (countries found for the first time during the
current scan). For a user who already has 30+ countries, the globe is dark and the country list
shows "Countries will appear here…" for 2–5 seconds until the first batch arrives. This is
confusing: it looks like history has been lost.

The existing `_effectiveVisits` list is already loaded before scanning starts (in `_loadPersisted`)
so the data is available at zero extra cost.

**Decision:**
1. **Pass `existingCodes` to `_ScanningView`** — a `List<String>` derived from `_effectiveVisits`
   before the scan starts. It is snapshot once (unmodifiable) so mid-scan edits don't affect it.
2. **Globe pre-population:** `_ScanGlobeWidget` receives `existingCodes`. Before any `_liveNewCodes`
   arrive, it renders existing countries as `CountryVisualState.visited` (muted gold). When a new
   code arrives in `_liveNewCodes`, it is rendered as `CountryVisualState.newlyDiscovered` (bright)
   and the globe animates to it. `existingCodes` countries do NOT trigger travel animation.
3. **Country list pre-population:** `_LiveCountryList` receives `existingCodes`. It renders them
   as a muted "already visited" group at the top of the list, with no slide-in animation (they are
   not new). The `_liveNewCodes` section shows below, animated as before.
4. **No new data loading** — `existingCodes` is derived from `_effectiveVisits` which is already
   in memory. This adds zero latency.
5. **Full-scan behaviour:** Same logic applies. The pre-populated list shows historical countries;
   the globe only animates to genuinely new discoveries (`_liveNewCodes`).

**Consequences:**
- Globe is never empty when the user has prior visits.
- Country list shows context immediately; no "Countries will appear here…" flash.
- `_ScanGlobeWidget` and `_LiveCountryList` each gain one extra positional parameter.
- Visual distinction required: existing countries use a muted text style / opacity in the list.

---

## ADR-129 — M77 AssetId-Based Incremental Scan Deduplication

**Status:** Accepted

**Context:**
The incremental scan filters photos by `creationDate > sinceDate` (the timestamp filter, ADR-022).
This correctly handles the common case (new photos added since last scan). However:
- Restored iPhone backups may deliver photos with old creation dates that post-date `sinceDate` but
  whose GPS data has already been processed (they will be double-counted as new).
- iCloud Photos imports or "Add to Library" from other devices can surface already-processed photos.
- The timestamp filter is the primary guard; this ADR adds a secondary guard using the `assetId`
  (PHAsset.localIdentifier) that is already stored in `photo_date_records.asset_id` (schema v9).

**Decision:**
1. **`VisitRepository.loadAllKnownAssetIds()`** — new method that SELECTs all non-null `asset_id`
   values from `photo_date_records` into a `Set<String>`. Called once at the start of `_scan()`.
2. **Filter in `_scan()` before `_resolveBatch`:** For each `ScanBatchEvent`, filter the
   `event.photos` list:
   - If `photo.assetId != null && knownAssetIds.contains(photo.assetId)` → skip (already processed).
   - If `photo.assetId == null` OR `!knownAssetIds.contains(photo.assetId)` → include.
3. **One load, not per-batch:** `knownAssetIds` is loaded once before the stream loop. It is
   intentionally a snapshot — photos processed in later batches of the same scan do not need
   to be added to it (the timestamp filter already covers same-scan duplicates).
4. **No Firestore involvement** — `asset_id` is a local-only field (ADR-060). This filter is
   entirely on-device using only Drift SQLite.
5. **No change to the Swift bridge** — it continues to send `assetId` as it does today.

**Consequences:**
- Incremental scans are robust to restored backups and iCloud imports.
- `VisitRepository` gains one new read method; no schema change needed (field already exists).
- Small memory overhead: `Set<String>` of PHAsset UUIDs (~36 bytes each × photo count).
- For a user with 10,000 geotagged photos the Set is ~360 KB — acceptable.
- Null-assetId photos (older SQLite rows or devices that don't send assetId) are never filtered.

---

## ADR-131 — M85 Pre-Checkout Order Confirmation: Immutable Snapshot Screen

**Status:** Accepted

**Context:**
In the `ready` state of `LocalMockupPreviewScreen`, a single "Complete order →" button directly
launches the Shopify checkout URL. A user who selected the wrong size, colour, or print position
has no opportunity to review before payment. This causes refunds, poor UX, and financial loss.
The confirmation must be mandatory — users must not be able to skip it.

**Decision:**
1. **New screen `MerchOrderConfirmationScreen`** — a separate `StatefulWidget` pushed via
   `Navigator.push` from the ready-state button. All order data is passed as immutable constructor
   parameters at push time: `frontMockupUrl`, `backMockupUrl`, `frontArtworkBytes`, `artworkBytes`,
   `size`, `colour`, `frontPosition`, `backPosition`, `templateType`, `checkoutUrl`, `isTshirt`.
2. **Frozen snapshot** — the confirmation screen holds no references to the parent's mutable state.
   Once pushed, the displayed data cannot drift even if the user somehow navigates back and changes
   a value (they would need to re-approve, regenerating the mockup, to reach ready state again).
3. **Checkbox gate** — a single `_confirmed` bool (local state) drives both the checkbox widget
   and the `FilledButton.onPressed` (`null` when false, `_launchCheckout` when true).
4. **No Firestore / API calls in the confirmation screen** — it is purely a review and gate step.
   `_launchCheckout` calls `url_launcher` only.
5. **Go Back** — `Navigator.pop()` returns to the `ready` state. The Printful mockup is preserved;
   the user can change config only by resetting to `configuring` from there.
6. **`_checkoutLaunched` flag** — moved from `LocalMockupPreviewScreen` into the confirmation
   screen. The flag is local to the confirmation screen and is set in `_launchCheckout`.
7. **Mockup fallback** — if `frontMockupUrl` is null (still generating when the user tapped),
   the confirmation screen renders `Image.memory(frontArtworkBytes ?? artworkBytes)`. This ensures
   the confirmation is never blocked by an in-flight Printful response.

**Consequences:**
- No purchase can proceed without the user ticking the confirmation checkbox.
- `LocalMockupPreviewScreen._buildBottomBar()` changes by one push instead of one call.
- `_completeCheckout()` method in `LocalMockupPreviewScreen` is removed.
- Poster flow: `MerchOrderConfirmationScreen` receives `isTshirt: false`; size/colour section
  is omitted from the summary card.

---

## ADR-128 — M76 Named Printful Placement for Left Chest Designs

**Status:** Accepted

**Context:**
Left-chest and right-chest front designs were implemented by pre-compositing the artwork onto a
full 4500×5400 print canvas at the correct chest coordinates, then sending that canvas to Printful
as a plain `front` placement. This means:
1. Printful's mockup API receives a full-front canvas with content in a small corner — the generated
   collage mockup shows the design incorrectly as a full-front print, not a chest badge.
2. Printful's Orders API receives the same composited canvas via `type: 'default'`, which does
   produce a correctly-positioned print (the design IS at the chest position within the front area).
3. Mockup ≠ printed shirt for left-chest orders.

Printful v2 supports a named `left_chest` placement for DTG products (verified: product 12
Gildan 64000 supports `left_chest` DTG placement). Using it lets Printful render both the mockup
and the production print with the correct chest positioning.

**Decision:**
1. **`left_chest` print file:** Generate a small chest-area PNG (resized to fit within 29%×30% of
   the print canvas dimensions) instead of compositing onto the full 4500×5400 canvas. Printful
   handles placement automatically when given the named placement.
2. **Mockup API:** Use `placement: 'left_chest'` in the `POST /v2/mockup-tasks` placements array
   when `frontPosition === 'left_chest'`.
3. **Orders API:** Use `{ placement: 'left_chest', url: ... }` in the files array for Printful
   orders when `MerchConfig.frontPosition === 'left_chest'`.
4. **`right_chest`:** Keep the pre-composite approach. Right chest is not a standard DTG named
   placement for product 12 and has no confirmed API support.
5. **`MerchConfig`:** Add `frontPosition: string | null` so `shopifyOrderCreated` can read the
   original placement without re-parsing the `placementType` string.

**Consequences:**
- Printful mockup accurately shows a chest badge for left-chest orders.
- Left-chest print files are smaller (~hundreds of KB vs ~1 MB), reducing Storage usage.
- `shopifyOrderCreated` must read the new `frontPosition` field — old MerchConfig documents
  (pre-M76) will have `frontPosition: null`, treated as `center` (safe fallback).
- **Production prerequisite:** Confirm `left_chest` DTG availability for product 12 via
  `GET /v2/catalog/products/12/placements` before deploying.

---

## ADR-127 — M75 Inline T-Shirt Config Panel: Remove "More" Modal

**Status:** Accepted

**Context:**
`LocalMockupPreviewScreen` split product configuration across two surfaces:
1. `_buildCompactStrip` — compact strip below the mockup showing colour swatches + Flip + "More" button.
2. `_showOptionsSheet` — a `DraggableScrollableSheet` modal opened by "More", containing: Product,
   Card design, Colour (duplicate of strip), Size, Front design, Back design, Ribbon mode.

This caused three UX problems: (a) users must navigate away to configure core options; (b) Colour
appears twice (strip and modal), creating confusion; (c) the experience feels fragmented and
non-premium compared to an Apple Store-quality product page.

**Decision:**
1. **Delete `_buildCompactStrip` and `_showOptionsSheet`** entirely. No references remain.
2. **Add `_buildInlineConfigPanel`** — a `ConstrainedBox(maxHeight: 280)` + `SingleChildScrollView`
   containing a `Column` of labelled sections. Always visible below the mockup. Never hidden.
3. **Section order (t-shirt only):** Colour row (with Flip button in header) → Size →
   Front design → Back design → Ribbon mode (conditional) → Stamp colour (conditional,
   passport template only).
4. **No Product type section. No Card design section. No poster path changes.** The panel is
   t-shirt configuration only; poster and card design remain outside scope of this milestone.
5. **Flip button** moves from `_buildCompactStrip` into the Colour section header row (right-aligned).
   Colour is the most-changed option so grouping Flip there is natural.
6. **Passport stamp colour picker** (`_buildStampColorPicker`) moves from `_buildCompactStrip`
   into the inline panel, shown conditionally when `_template == CardTemplateType.passport && _isTshirt`.
7. **Existing components reused unchanged:** `_ColourSwatchRow`, `_SegmentedPicker`, `_SectionLabel`,
   `_buildStampColorPicker`. Only layout/wiring changes.
8. **Body layout** becomes:
   ```dart
   Column(children: [
     Expanded(child: _buildMockupArea(theme)),          // mockup fills available space
     if (_templateChanged && ...) _InlineReconfirmationBanner(),
     if (_state != _MockupState.ready) _buildInlineConfigPanel(theme),
   ])
   ```
9. **`_hiddenPanel` pattern not used** — a `DraggableScrollableSheet` with a minimum snap would
   recreate the same "hidden navigation" problem. The panel is always fully visible.

**Consequences:**
- Single source of truth for every config option — no duplication possible.
- Panel height is capped at 280 logical pixels; on small devices sections below the fold are
  reachable by scrolling the panel (not navigating away).
- `_buildCompactStrip` callers in tests must be updated to assert the new panel structure.
- Poster path is unchanged — poster users still use whatever options remain after the strip
  removal. Poster-specific config is out of scope for this milestone.
- The `_showOptionsSheet` → `Navigator.of(ctx).pop()` calls that dismissed the sheet before
  applying option changes are removed; options apply immediately via `setState` (live preview).

---

## ADR-126 — M72 Country Celebration Carousel: Single-Route Multi-Country Flow

**Status:** Accepted

**Context:**
`ScanSummaryScreen._pushDiscoveryOverlays()` (ADR-084, ADR-108) pushed one `DiscoveryOverlay` route per new country using a `for` loop with `await Navigator.push(...)`. This produced three bugs:
1. **Double-pop blank screen** — `DiscoveryOverlay._handleSkipAll()` called both `widget.onSkipAll()` (which called `Navigator.pop()`) and then `Navigator.pop()` again, removing `ScanSummaryScreen` from the stack.
2. **Scan-summary flicker** — The 300ms `kCelebrationGapMs` delay between pushes left `ScanSummaryScreen` visible momentarily between each country, causing visible flicker.
3. **N-deep navigation stack** — 13 countries = 13 `MaterialPageRoute`s; back gesture would unwind through all of them.

**Decision:**
1. **`CountryCelebrationCarousel`** — a new single-route widget that hosts all country celebrations inside a `PageView.builder`. One push, one pop, no intermediate Navigator involvement per country.
2. **Single-country path unchanged** — `DiscoveryOverlay` is retained for single-discovery scans.
3. **Skip All fixed** — In `CountryCelebrationCarousel`, "Skip all" calls `widget.onDone()` directly (which pops the carousel route). In the retained `DiscoveryOverlay`, `_handleSkipAll` no longer calls `Navigator.pop()` — that responsibility belongs solely to the `onSkipAll` callback supplied by the caller.
4. **Globe animation simplified** — Phase 1 reduced from 1.5 rotations (540°) to 1/3 rotation (120°) eastward using `easeOut`. Phase 2 uses `Curves.easeInOutCubic` for premium deceleration. Total duration 2800ms (was 3000ms). Target longitude always normalised to travel eastward from the spin-end.
5. **Dot progress indicator** — For ≤10 countries: animated pill dots with the active dot stretching to 16px. For >10: "N of M" text.

**Consequences:**
- The `kCelebrationGapMs` constant in `discovery_overlay.dart` is no longer used in the multi-country path but is retained for documentation.
- Navigation history for multi-country celebrations is now flat: only the carousel route is in the stack.
- Per-page globe animation restarts when the user swipes back to a previous page (globe settles immediately; no re-trigger). Acceptable for the use case.
- `ScanSummaryScreen` no longer needs `firstVisited` values to be non-null — `firstVisitedByCode` is `Map<String, DateTime?>`.

---

## ADR-123 — M69 Celebration Globe: Animated Globe Inside DiscoveryOverlay

**Status:** Accepted

**Context:**
`DiscoveryOverlay` (ADR-084, ADR-108) was a static amber-gradient screen with a flag emoji, country name, XP, first-visited date, and CTA buttons. The M69 milestone spec requires a premium 5-second celebration that includes a 3D globe animating toward the discovered country and national-colour confetti.

**Decision:**
1. **Reuse `GlobeProjection` + `GlobePainter`** (ADR-116) inside a new `CelebrationGlobeWidget` rather than introducing a third-party 3D library. The existing projection math is fully capable of the required animation.
2. **`CelebrationGlobeWidget`** is a `ConsumerStatefulWidget` with two `AnimationController`s: a 3-second main controller split into three phases (fast spin → travel to centroid → hold), and an 800ms repeating pulse controller. Works inside `MaterialPageRoute` because `ProviderScope` is at the app root.
3. **`GlobePainter`** gains two optional params (`highlightedCode`, `pulseValue`) that draw a white halo on the highlighted country's centroid. Backwards compatible — existing callsites pass neither param.
4. **`DiscoveryOverlay`** becomes a `ConsumerStatefulWidget`. Layout: globe (260px) → flag emoji + country name + XP → first-visited → CTA. Confetti fires 2.2s after mount (after globe settles) using flag colours from `lib/core/flag_colours.dart`.
5. **`lib/core/flag_colours.dart`** — the private `_flagColours()` function is extracted from `scan_summary_screen.dart` into a shared public utility so both the summary screen and `DiscoveryOverlay` can load SVG flag colours.
6. **`lib/features/map/country_centroids.dart`** — `const Map<String, (double, double)>` of ISO code → approximate centroid (lat, lng). No network calls.

**Consequences:**
- No new third-party packages required.
- `DiscoveryOverlay` is now a `ConsumerWidget`; it reads `polygonsProvider`, `countryVisualStatesProvider`, `countryTripCountsProvider`.
- Reduce-motion: `CelebrationGlobeWidget` jumps to final state; confetti still fires.
- Countries with no centroid entry show pulse at the default globe orientation.
- `GlobePainter` `shouldRepaint` is slightly more expensive (two extra comparisons).

---

## ADR-122 — M65 Printful Dual-Mockup Client: Store and Display Both Placement URLs

**Status:** Accepted

**Context:**
The Cloud Function `generateDualPlacementMockups()` already requests both `front` and `back` Printful placements, polls until both are ready, and returns `{ frontMockupUrl, backMockupUrl }` in the callable response. `LocalMockupPreviewScreen` discards `backMockupUrl` — it only stores `_frontMockupUrl`. When the user toggles to Back, the code unconditionally falls through to the local mockup painter, silently mixing a Printful-rendered front with a local back even after generation completes.

**Decision:**
1. `LocalMockupPreviewScreen` stores both `String? _frontMockupUrl` and `String? _backMockupUrl` as screen state.
2. After `createMerchCart` resolves, both fields are populated from the callable response.
3. `_buildMockupArea()` selects the Printful URL for whichever face is active (`_showingFront` → `_frontMockupUrl`; back → `_backMockupUrl`) and shows it when non-null.
4. A new `_PrintfulMockupFace` enum (`frontReady`, `backReady`, `bothReady`, `frontOnly`, `backOnly`, `neither`) drives explicit status display — no silent mixing.
5. If one URL is null after generation, a visible inline banner ("Front mockup unavailable" / "Back mockup unavailable") replaces the local fallback for that face. The local mockup is only shown pre-generation.
6. Pre-generation local mockups remain unchanged — they are acceptable previews before Printful results arrive.

**Consequences:**
- User sees both Printful-rendered mockups before purchase — matching the actual print result.
- Failure on one side is surfaced explicitly, not hidden behind a local image.
- No Cloud Function changes required — all changes are in `local_mockup_preview_screen.dart`.
- The deprecated `mockupUrl` field from the Cloud Function response can continue to be ignored.

---


## ADR-100 — ArtworkConfirmation: user-scoped Firestore subcollection, SHA-256 image hash, optional cart linkage (M48)

**Status:** Accepted

**Context:** M48 establishes the data foundation for the Print Confidence series (M48–M54). The feature requires:
1. An `ArtworkConfirmation` record that proves the user explicitly approved a specific rendered image before purchase.
2. A deterministic image hash so the approval is tied to the exact pixels, not just the parameters.
3. A linkage from `MerchConfig` → `ArtworkConfirmation` so after purchase the `ArtworkConfirmation` status updates to `purchase_linked`.

Three structural decisions are needed: where to store the record, how to compute the hash, and how to add the linkage non-breakingly.

**Decision:**

**1. Storage: `users/{uid}/artwork_confirmations/{confirmationId}` subcollection**
Confirmed and pre-existing Firestore rule `match /users/{userId}/{document=**}` already covers all subcollections at any depth — no new rules are needed for `artwork_confirmations` or `mockup_approvals`. The `{document=**}` wildcard covers `users/{uid}/artwork_confirmations/{id}/mockup_approvals/{id}`.

**2. Hash: SHA-256 hex of the PNG bytes from `CardImageRenderer.render()`**
`CardImageRenderer.render()` is changed to return `CardRenderResult({Uint8List bytes, String imageHash})` instead of `Uint8List`. The hash is computed in Dart using `package:crypto` (already in pubspec) so it is deterministic for identical inputs within the same render session. The `renderSchemaVersion` field (`"v1"`) documents the rendering parameters so future re-renders can be verified.

**3. `artworkConfirmationId` on `MerchConfig`: optional, null for legacy orders**
`CreateMerchCartRequest` gains `artworkConfirmationId?: string`. `MerchConfig` gains `artworkConfirmationId: string | null`. The `shopifyOrderCreated` webhook: when `artworkConfirmationId` is non-null, updates the `ArtworkConfirmation` document status to `purchase_linked` + stores `orderId`. Legacy orders (null `artworkConfirmationId`) are unaffected.

**Consequences:**
- `CardImageRenderer.render()` return type changes — only one call site (`merch_variant_screen.dart`) must be updated to `.bytes`.
- `CardRenderResult` is a plain value type in `card_image_renderer.dart` — not in `shared_models` (no network/persistence boundary; Flutter-only type).
- `MerchConfig` schema gains `artworkConfirmationId: string | null` — backward-compatible (old docs missing the field read as null).
- The `shopifyOrderCreated` webhook gains a Firestore write to the confirmation doc — non-breaking side-effect; fails gracefully if doc not found.
- No new Firestore security rules needed — existing wildcard covers the new subcollections.

---

## ADR-101 — Branding Layer: `CardBrandingFooter` Widget, dateLabel pass-through, Heart canvas-to-Widget migration (M49)

**Status:** Accepted

**Context:** M49 requires all three card templates (Grid, Heart, Passport) to show a consistent branding footer — Roavvy wordmark + country count + date range label — as part of the captured PNG artwork.

Three structural decisions:

1. **Widget vs. canvas for branding**: The Grid and Passport templates are `StatelessWidget`/`Stack` layouts; adding a footer widget is straightforward. The Heart template currently draws the ROAVVY label directly in `_HeartPainter.paint()` as a `TextPainter` canvas call.

2. **Where to compute the date label**: Date range depends on which trips are in scope, not on the card template. Templates should receive a pre-computed string, not trip records they must re-process.

3. **`CardImageRenderer` parameter surface**: Adding `dateLabel` to `render()` now is premature — M51 (Artwork Confirmation Screen) is the first caller that will have a meaningful date range from the UI. Changing the signature now would require updating M48-era tests with no actual benefit.

**Decision:**

**1. `CardBrandingFooter` is a `StatelessWidget`** in `lib/features/cards/card_branding_footer.dart`. All three card templates use it as a Widget positioned at the bottom of their layout — consistent approach, no canvas drawing for branding text.

**2. Heart template: replace canvas brand label with `Positioned` Widget overlay**. `_HeartPainter._drawBrandLabel()` is removed. The Heart card's `LayoutBuilder` → `CustomPaint` is wrapped in a `Stack`; `CardBrandingFooter` is `Positioned(bottom: 0)`. Dark navy background beneath the branding strip is inherent to the canvas; `CardBrandingFooter` uses a semi-transparent `Color(0xFF0D2137)` background to stay readable regardless of what heart tiles are drawn below.

**3. `dateLabel: String = ''` added to all three card templates**. Empty string = date label omitted from footer (only ROAVVY + count shown). This is backward-compatible: all existing call sites compile without changes. `CardGeneratorScreen._buildTemplate()` computes the label from `filteredTrips` and passes it. `CardImageRenderer.render()` is NOT changed — its rendered output will show ROAVVY + count (satisfying M49 acceptance criteria) with an empty date label, which is correct behaviour for a programmatic render without UI date selection context.

**4. Date label format**: single-year → `"2024"`, multi-year → `"2018\u20132024"` (en-dash, not hyphen). Empty string when no trip data. Computed by a pure helper `_computeDateLabel(List<TripRecord>)` local to `card_generator_screen.dart`.

**Consequences:**
- `GridFlagsCard`: top-level ROAVVY text header removed; bottom Row (count + "countries visited") replaced by `CardBrandingFooter`. Visual change: ROAVVY moves from top to footer.
- `HeartFlagsCard`: `_drawBrandLabel` removed from `_HeartPainter`. Branding now Widget-level; `shouldRepaint` gains `dateLabel` comparison.
- `PassportStampsCard`: `Positioned` ROAVVY watermark replaced by `Positioned` `CardBrandingFooter`. Passport-specific amber text colour (`Color(0xFF8B6914)`) preserved via `textColor` parameter.
- Existing template tests that checked for `find.text('countries visited')` must be updated (text changes to `'{N} countries'`).
- All card templates remain backward-compatible: `dateLabel` defaults to `''`.

---

## ADR-102 — M50 Layout Quality: Grid Adaptive Tile Size and Passport Print-Safe Mode

**Status:** Accepted

**Context:** M50 corrects two layout deficiencies before M51 (Artwork Confirmation) asks users to confirm print-ready artwork:

1. **Grid adaptive fill**: `GridFlagsCard` uses a fixed `fontSize: 18` regardless of country count. For N=1 this wastes most card area; for N=50+ the tiles become small and uniform.
2. **Passport print-safe mode**: `PassportLayoutEngine` uses 8% margins and randomly edge-clips ~8% of stamps. For print output, clipped stamps are unacceptable and all stamp centres must remain within a 3% safe zone.

**Decision:**

**M50-C1 — Grid adaptive fill**: A `gridTileSize(double canvasArea, int n)` pure function implements `clamp(floor(sqrt(canvasArea / n) * 0.85), 28, 90)`. `GridFlagsCard` wraps its tile area in a `LayoutBuilder`; the result drives the emoji `fontSize`. Minimum tile: 28 logical pixels; maximum: 90. The function is exposed with `@visibleForTesting` for unit testing without widget infrastructure.

**M50-C2 — Passport print-safe mode**: `PassportLayoutEngine.layout()` gains `forPrint: bool = false` and now returns `PassportLayoutResult({stamps: List<StampData>, wasForced: bool})` instead of bare `List<StampData>`.

When `forPrint = true`:
- Safe-zone margin: 3% each edge (was 8%).
- No edge clipping: `edgeClip` is always `null`.
- Uniform adaptive base radius: `unclamped = safeArea.shortSide / (2.5 × ceil(sqrt(N)))`, clamped to [20, 38]. Stamp scale is derived: `scale = clampedRadius / 38.0`.
- If `unclamped < 20` and caller did not already set `entryOnly`: force `entryOnly = true`, set `wasForced = true` on the result.

`PassportStampsCard` gains `forPrint: bool = false`, which it passes to `_PassportPagePainter`. `_PassportPagePainterState` stores `_wasForced: bool` for future surfacing by M51.

**Consequences:**
- Existing `PassportLayoutEngine.layout()` callers must access `.stamps` on the returned `PassportLayoutResult`; all existing tests updated accordingly.
- `gridTileSize()` is a top-level `@visibleForTesting` function in `card_templates.dart`.
- N=1 on a square canvas: tile fills ~85% of canvas width.
- N≥100 on typical card canvas: tile clamped to 28 px minimum.
- `wasForced` stored in `_PassportPagePainterState`; M51 will surface it to callers.

---

## ADR-103 — M51 Artwork Confirmation Flow: Screen, Navigation, and Re-Confirmation

**Status:** Accepted

**Context:** M51 requires users to explicitly confirm the exact rendered artwork before entering the product selection / purchase flow (M51-E1), with correct forward/back navigation (M51-E2) and re-confirmation when artwork parameters change (M51-E3).

Three structural decisions:

1. **How to surface `wasForced` from `_PassportPagePainterState` to `CardImageRenderer.render()`**: The renderer creates a widget, inserts it into an `OverlayEntry`, and captures it after one frame. The layout engine's `wasForced` result is set during `_PassportPagePainterState.initState()`, which runs synchronously during the first frame build — before `addPostFrameCallback` fires. An `onWasForced: ValueChanged<bool>?` callback on `PassportStampsCard` (called in `_applyLayoutResult()`) is therefore sufficient to capture the value before image capture.

2. **Navigation stack for the confirmation flow**: The M51-E2 requirement "Back from Product Browser returns to Card Generator (not Artwork Confirmation)" requires the Artwork Confirmation screen to be absent from the route stack when Product Browser is live. The cleanest approach: `ArtworkConfirmationScreen` pops with an `ArtworkConfirmResult({confirmationId, bytes})` return value; `CardGeneratorScreen` awaits the push, then (on non-null result) stores `_lastConfirmedParams` + `_artworkConfirmationId` + `_artworkImageBytes`, and pushes `MerchProductBrowserScreen`. Stack: Card Generator → Product Browser. ✓

3. **Re-confirmation comparison**: `CardGeneratorScreen` stores a `_CardParams` snapshot (templateType, countryCodes, aspectRatio, entryOnly, yearStart?, yearEnd?). On each "Print your card" press: if `currentParams == _lastConfirmedParams && _artworkConfirmationId != null`, navigate directly to Product Browser (skip confirmation). Otherwise, navigate through `ArtworkConfirmationScreen` (with `showUpdatedBanner: true` when a prior confirmation exists).

**Decision:**

- `PassportStampsCard` gains `onWasForced: ValueChanged<bool>?`; `_PassportPagePainterState._applyLayoutResult()` calls it after applying the layout result.
- `CardRenderResult` gains `wasForced: bool = false`.
- `CardImageRenderer.render()` gains `forPrint: bool = false`; when rendering passport with `forPrint=true`, wires up `onWasForced` to capture the flag.
- `ArtworkConfirmationScreen` (`lib/features/cards/artwork_confirmation_screen.dart`) is a `ConsumerStatefulWidget` receiving `(templateType, countryCodes, filteredTrips, dateRangeStart?, dateRangeEnd?, aspectRatio, entryOnly, showUpdatedBanner)`. On init it renders the card; on confirm it creates an `ArtworkConfirmation` and pops with `ArtworkConfirmResult`.
- `CardGeneratorScreen` stores `_lastConfirmedParams: _CardParams?`, `_artworkConfirmationId: String?`, `_artworkImageBytes: Uint8List?`. `_onPrint()` checks for same-params shortcut or routes through confirmation.
- `MerchProductBrowserScreen` gains `artworkConfirmationId: String?` and `artworkImageBytes: Uint8List?`; shows a rendered preview thumbnail at the top of the screen when bytes are present; threads `artworkConfirmationId` to `MerchVariantScreen`.
- `MerchVariantScreen` gains `artworkConfirmationId: String?`; passes it in the `createMerchCart` callable payload.

**Consequences:**
- `CardImageRenderer.render()` callers that already check `.bytes` and `.imageHash` are unaffected by the new `wasForced` field (default `false`).
- The `onWasForced` callback is only set for passport + `forPrint=true`; all other templates/modes are unaffected.
- `ArtworkConfirmationScreen` handles Firestore write internally via `ArtworkConfirmationService(FirebaseFirestore.instance)` — no new Riverpod provider needed.
- Re-confirmation banner copy: "Your artwork has been updated — please confirm the new version." (positive/factual, not legalistic).

---

## ADR-104 — M52 Timeline Card Template: Layout Engine, Widget, and Enum Extension

**Status:** Accepted

**Context:** M52 adds a fourth card template — "Timeline" — which renders a user's trips as a dated travel log. Three decisions need to be locked before building:

1. **Where `TimelineLayoutEngine` lives**: It uses `TripRecord` (from `shared_models`) and `Size` (from `dart:ui`). `dart:ui` is a Flutter/Dart runtime import, not a platform API, so it is available in pure Dart unit tests. However, the package boundary rule is that `shared_models` contains no business logic. The layout engine IS business logic. Therefore `TimelineLayoutEngine` lives in `lib/features/cards/timeline_layout_engine.dart` inside the mobile app, not in `shared_models`.

2. **`CardTemplateType.timeline` enum extension**: Adding `timeline` to the Dart enum in `shared_models` is a backwards-compatible change (new enum variant). All Dart exhaustive switch statements over `CardTemplateType` will fail to compile if they omit the new case — the compiler enforces completeness. The TypeScript type in `ts/` is not updated in this milestone (TypeScript-side update is deferred; `artworkConfirmationId` flow in Functions does not switch over template type).

3. **Font strategy for monospaced dates**: iOS provides `Courier` (serif monospaced) and `Courier New` natively. Rather than bundling a font, use `fontFamily: 'CourierNew'` with `fontFamilyFallback: ['Courier', 'monospace']`. For the rendered PNG (via `CardImageRenderer`) this is acceptable — the font will resolve correctly on the test/rendering device. Date columns use a fixed `TextStyle` width via `SizedBox` wrappers to prevent layout shifts regardless of font metrics.

**Decision:**

- `CardTemplateType.timeline` added to the Dart enum in `packages/shared_models/lib/src/travel_card.dart`. TypeScript `ts/` not updated this milestone.
- `TimelineLayoutEngine` and `TimelineEntry` / `TimelineLayoutResult` in `lib/features/cards/timeline_layout_engine.dart` (mobile app, features layer). Pure static methods; `Size` from `dart:ui` is the only non-domain import.
- `TimelineCard` is a `StatelessWidget` in `lib/features/cards/timeline_card.dart`. Parchment background `Color(0xFFF5F0E8)`, dark ink `Color(0xFF2C1810)`, amber year dividers `Color(0xFFD4A017)`. Monospaced date column uses `fontFamily: 'CourierNew'` with Courier fallback.
- `TimelineCard` calls `TimelineLayoutEngine.layout()` inside `build()` via `LayoutBuilder` to obtain the canvas size. This keeps the widget stateless and avoids a `CustomPainter` for text-heavy content.
- `CardImageRenderer._cardWidget()` gains a `timeline` case. No `forPrint` special mode needed — no stamps, no edge clipping.
- `ArtworkConfirmationScreen` needs no change: it renders via `CardImageRenderer.render()` which already dispatches to `_cardWidget()`.
- `MerchVariantScreen` template picker gains a "Timeline" segment.

**Consequences:**
- All `switch (templateType)` statements in `card_generator_screen.dart`, `card_image_renderer.dart`, `merch_variant_screen.dart` must add a `timeline` case — Dart compiler enforces this exhaustively.
- `TimelineLayoutEngine.layout()` takes `Size` as a parameter; tests can pass a literal `Size(600, 400)` without needing widget infrastructure.
- `PassportStampsCard`'s `forPrint` complexity does not apply to Timeline — the layout engine is simpler.
- TypeScript Functions code is unaffected: `createMerchCart` accepts `templateType` as an opaque string stored on `MerchConfig`; no server-side switch over template type exists.

---

## ADR-105 — M53 Mockup Approval: Screen Placement, `artworkImageBytes` Threading, and Approval-Before-Cart Ordering

**Status:** Accepted

**Context:** M53 inserts an explicit user-approval step into the commerce flow before checkout is initiated. Three structural decisions must be made before building begins:

1. **When in the flow to request approval** — the approval screen can be shown either (a) before `createMerchCart` is called, (b) after the cart is created but before the checkout URL is launched, or (c) as part of the Printful mockup review step. The product intent is to capture consent before any server-side cart is created, ensuring that `mockupApprovalId` can be included in the `createMerchCart` payload as evidence of explicit user approval at order time.

2. **Where `artworkImageBytes` is available in the commerce stack** — `artworkImageBytes: Uint8List?` is currently a constructor parameter on `MerchProductBrowserScreen` (threaded from `CardGeneratorScreen` via `ArtworkConfirmResult`) but is NOT passed to `MerchVariantScreen`. The approval screen needs to show the card artwork for the user to confirm it is correct.

3. **What the `variantId` type is at the call site** — `_resolvedVariantGid` in `MerchVariantScreen` is already a `String`. The `MockupApproval` model stores it as `String`. No type conversion is needed.

**Decision:**

1. **Approval before cart creation.** `MockupApprovalScreen` is shown when the user taps the "Approve & buy" button (replacing the current "Preview my design" label on the `initial` state button). After approval, `_generatePreview(mockupApprovalId: result.mockupApprovalId)` is called, which includes `mockupApprovalId` in the `createMerchCart` payload. The Printful product mockup is then shown in the existing `ready` state. The existing two-stage flow (`initial → loading → ready → "Complete checkout →"`) is preserved; the approval screen is inserted before the `initial → loading` transition.

2. **Thread `artworkImageBytes` into `MerchVariantScreen`.** `MerchVariantScreen` gains `artworkImageBytes: Uint8List?` as an optional constructor parameter. `MerchProductBrowserScreen` passes it when navigating to `MerchVariantScreen` (it already holds the bytes). `MerchVariantScreen` passes `artworkImageBytes` to `MockupApprovalScreen`. The screen gracefully handles null bytes with a "Preview unavailable" placeholder.

3. **`MockupApproval` model in `shared_models`; `MockupApprovalService` in mobile features layer.** Consistent with `ArtworkConfirmation` / `ArtworkConfirmationService` pattern (ADR-100 / ADR-103). The model is a pure data class exported from the shared barrel; the service contains Firestore write logic and lives in `lib/features/merch/`. The Functions side adds `mockupApprovalId?: string` to `CreateMerchCartRequest` and `MerchConfig`.

4. **`MockupApprovalScreen` is a push route, not a bottom sheet.** The screen performs an async Firestore write before popping — this warrants full-screen treatment to prevent accidental dismissal. It pops with `MockupApprovalResult(mockupApprovalId: String)` on approval; pops null on back navigation. Consistent with `ArtworkConfirmationScreen` (ADR-103).

5. **Placement checkbox is conditional.** The screen shows 3 checkboxes for t-shirts (design, colour, placement) and 2 for posters (design, colour — placement omitted when `placementType == null`). This is safe because `MerchVariantScreen` does not include `placement` in the `createMerchCart` payload for posters.

**Consequences:**
- `MerchVariantScreen` gains one new optional constructor parameter: `artworkImageBytes: Uint8List?`. `MerchProductBrowserScreen` must be updated to pass this when navigating.
- The "Preview my design" button label in `MerchVariantScreen` state `initial` changes to "Approve & buy". Any widget tests asserting on the old label text must be updated.
- `_generatePreview()` gains a `mockupApprovalId: String` required parameter (or is split into `_navigateToApproval()` + `_generatePreview(String mockupApprovalId)`); the `initial` state button no longer calls `_generatePreview()` directly.
- Firestore `mockup_approvals` subcollection is already covered by the wildcard security rule `match /users/{userId}/{document=**}` (confirmed ADR-100). No Firestore rules changes needed.
- `MockupApproval.variantId` is a `String` — no coercion from int. Consistent with BUG-001 resolution (ADR-099) where all variant IDs are treated as opaque strings.

---

## ADR-106 — M54 Gap Closure: Artwork Bytes Reuse, Confirmation Archival, and UID-Null UX

**Status:** Accepted

**Context:** Three concrete gaps identified after M53 completion:

1. **Timeline card renders empty in `MerchVariantScreen`**: `CardImageRenderer.render()` accepts `List<TripRecord> trips = const []` as a default. When `MerchVariantScreen._generatePreview()` calls it, no trips are threaded in, so the Timeline template renders an empty card. The confirmed artwork bytes (in `widget.artworkImageBytes`) already have trips baked in from the `ArtworkConfirmationScreen` render — reusing them is both correct and avoids a needless re-render.

2. **Orphaned `ArtworkConfirmation` documents**: `ArtworkConfirmationService.archive()` was implemented and tested in M48/M50 but is never called. Each time a user re-confirms with changed params in `CardGeneratorScreen`, the old `_artworkConfirmationId` is silently overwritten, leaving an unarchived document in Firestore.

3. **Silent UID-null failures**: Both `ArtworkConfirmationScreen._onConfirm()` and `MockupApprovalScreen._onApprove()` silently return when `currentUidProvider` is null. The loading spinner stays visible and no feedback is shown — the user has no way to know what happened.

**Decision:**

1. **Reuse `artworkImageBytes` as `clientCardBase64` when template unchanged.** In `MerchVariantScreen._generatePreview()`, if `widget.artworkImageBytes != null` AND `_selectedTemplate == widget.initialTemplate`, set `cardBase64 = base64Encode(widget.artworkImageBytes!)` and skip the `CardImageRenderer.render()` call. The confirmed artwork is the source of truth — it is pixel-identical to what the user approved. If the user changes template, the re-render path proceeds normally. This is a conditional bypass, not a removal of the renderer.

2. **Archive superseded confirmation fire-and-forget.** In `CardGeneratorScreen._goToProductBrowser()`, before overwriting `_artworkConfirmationId` with `result.confirmationId`, check if a prior ID exists and differs. If so, call `ArtworkConfirmationService(FirebaseFirestore.instance).archive(uid, _artworkConfirmationId!)` via `unawaited()` (fire-and-forget). Exceptions are swallowed. Archive failure must not block checkout navigation — it is a housekeeping concern, not a correctness concern.

3. **SnackBar + loading reset on UID null.** Both approval screens replace `if (uid == null || !mounted) return;` with an explicit branch: show `SnackBar('Please sign in to continue')`, reset the loading state flag, and return. This makes the failure visible without requiring a restart or nav action from the user.

**Consequences:**
- `MerchVariantScreen` must import `dart:convert` for `base64Encode`; it already has `widget.artworkImageBytes` and `widget.initialTemplate` in scope (M53).
- `CardGeneratorScreen` must have access to `currentUidProvider` (already used, M51) and `ArtworkConfirmationService` (already imported, M51). If `dart:async` is not already imported, `unawaited` requires it — alternatively `.ignore()` may be used.
- Both approval screens already import `ScaffoldMessenger` via their widget tree; no new dependencies needed.
- The `artworkImageBytes` reuse path produces identical bytes to what was shown in `ArtworkConfirmationScreen` — the confirmed artwork is the product print source of truth.

---

## ADR-107 — M55 Local Product Mockup: Screen Architecture, Inline Re-confirmation, Deferred Printful Mockup, and Poster Handling

**Status:** Accepted

**Context:** The existing commerce navigation sequence (`MerchProductBrowserScreen` → `MerchVariantScreen` → `MockupApprovalScreen`) has four structural problems:

1. **Product image is never shown before checkout.** `MockupApprovalScreen` shows the flat card art, not the card on the product. The user cannot see how their design looks on a t-shirt or poster until after they leave the app to Shopify.
2. **Printful mockup API called too early.** `MerchVariantScreen._generatePreview()` calls `createMerchCart` immediately when the screen loads, triggering a Printful API call before the user has made any product choices. This wastes credits and creates latency before confirmation.
3. **Colour/variant changes restart the full flow.** Any product option change requires popping back through multiple screens.
4. **`artworkImageBytes` threading gap.** `MerchVariantScreen` needed `artworkImageBytes` threaded through two screens (`MerchProductBrowserScreen` → `MerchVariantScreen`) to avoid Timeline re-render emptiness — a brittle prop-drilling pattern across unrelated screens.

**Decision:**

1. **Introduce `LocalMockupPreviewScreen` as a single unified screen** replacing `MerchProductBrowserScreen`, `MerchVariantScreen`, and `MockupApprovalScreen`. All product configuration, mockup preview, and approval happen on one screen. `CardGeneratorScreen._goToProductBrowser()` pushes `LocalMockupPreviewScreen` directly.

2. **On-device compositing with `LocalMockupPainter`.** Bundled product mockup images (PNG) are loaded from the asset bundle by `LocalMockupImageCache` (LRU, 6 entries). `LocalMockupPainter` (`CustomPainter`) composites `ui.Image` (product) + `ui.Image` (artwork bytes) using `spec.printAreaNorm: Rect` (normalised 0.0–1.0 coordinates). No network call is made during configuration. This is entirely local rendering.

3. **Inline re-confirmation when template changes.** When the user changes card template inside `LocalMockupPreviewScreen`, show an amber inline banner ("Design changed — please confirm again") and change the CTA to "Confirm updated design". Do not force navigation back to `ArtworkConfirmationScreen`. Instead, `_onApprove()` creates a new `ArtworkConfirmation` inline (with `archive()` fire-and-forget on the prior ID) before writing `MockupApproval`. Colour, size, and placement changes do NOT invalidate the artwork confirmation.

4. **Printful mockup deferred to `ready` state only.** `createMerchCart` (which triggers the Printful API call) is called exactly once: when the user explicitly taps "Approve this order". The `ready` state then shows `Image.network(mockupUrl)` as the photorealistic preview. The local `CustomPaint` is the `loadingBuilder` fallback — the user always sees something while the network image loads. The remote mockup is not optional; it is always shown in `ready` state before "Complete order →".

5. **Poster: `productImage = null` → edge-to-edge artwork.** For poster products, `LocalMockupPainter` is constructed with `productImage: null`. When `productImage` is null, the painter fills the canvas with a white background and draws the artwork at `spec.printAreaNorm = Rect.fromLTWH(0.0, 0.0, 1.0, 1.0)` (full canvas). No frame or room mockup is rendered for MVP.

6. **Variant GID lookup tables extracted to `lib/features/merch/merch_variant_lookup.dart`.** Both `MerchVariantScreen` and `LocalMockupPreviewScreen` require the same `(MerchProduct, colour, size, placement) → variantGid` mapping. Extract to a single shared file to avoid divergence. `MerchVariantScreen` (deprecated) may delegate to this file or keep its own copy until M56 deletion.

7. **`_lastConfirmedTrips` added to `_CardGeneratorScreenState`.** `filteredTrips` is computed inside `_navigateToPrint()` and currently not persisted to state. Add `List<TripRecord>? _lastConfirmedTrips` and capture the value alongside `_artworkImageBytes` when an `ArtworkConfirmResult` is received. Thread to `LocalMockupPreviewScreen` as `trips:` so template re-renders within the screen use the trip list that corresponds to the confirmed artwork.

**Consequences:**
- `MerchProductBrowserScreen`, `MerchVariantScreen`, and `MockupApprovalScreen` are deprecated (not deleted); deletion is scheduled for M56.
- `LocalMockupPreviewScreen` must implement `WidgetsBindingObserver` for the app-resume poll (same pattern as `MerchVariantScreen`).
- Bundled mockup PNG assets (~11 files, ≤200 KB each) must be registered in `pubspec.yaml`.
- `ProductMockupSpec.printAreaNorm` values must be calibrated against actual image dimensions at native size; a `kDebugMockup` flag should draw a visible debug border during development.
- `LocalMockupImageCache.dispose()` is called from `LocalMockupPreviewScreen.dispose()` to release `ui.Image` objects and avoid memory leaks.
- The `_MockupState` enum (`configuring | rerendering | approving | ready`) is internal to `LocalMockupPreviewScreen` and not persisted to Firestore.

---

## ADR-108 — M56 Celebration Queue: Sequential Navigation via Async Loop

**Status:** Proposed

**Context:** M56-03 requires that when multiple countries are discovered in a single scan, celebrations do not overlap. M56-06 reports that pressing Next can navigate prematurely to the main map before all countries in the queue are shown. M56-07 reports that Skip All does not reliably navigate to the correct destination.

Examining the existing implementation in `scan_summary_screen.dart`: `_pushDiscoveryOverlays()` already drives a sequential loop using `await Navigator.of(context).push(...)` inside a `for` loop, with a `skipped` boolean flag to break early on Skip All. However, three bugs exist:

1. **Early exit bug (M56-06)**: `_pushDiscoveryOverlays()` is capped at `_kMaxOverlays = 5`. The loop `codes = widget.newCodes.take(_kMaxOverlays).toList()` processes at most 5 overlays, but `widget.onDone()` is called after only those 5 complete — causing navigation to the map while remaining countries in the queue are unshown.

2. **Skip All navigation bug (M56-07)**: `onSkipAll` on the final overlay in the 5-cap batch is set to `null`, meaning the last visible overlay has no Skip All button. When Skip All is tapped on a non-final overlay, `skipped = true` breaks the loop and calls `widget.onDone()`, but the `Navigator.of(context).pop()` inside `_handleSkipAll()` pops the overlay before the loop's `await` resumes — this path works correctly. The actual navigation destination failure is a separate issue: `widget.onDone()` at the call site must navigate to the Main Map, not simply return.

3. **No inter-celebration gap**: There is no configurable pause between sequential overlays.

**Decision:**

The existing async `for`-loop + `await push` pattern is the correct structural approach and must not be replaced with a separate queue object or `StreamController`. The pattern is clean, respects `mounted` checks, and avoids shared mutable state across rebuilds.

The three bugs are fixed surgically:

1. **Remove the `_kMaxOverlays = 5` cap.** All countries in `widget.newCodes` are iterated. The `take(5)` guard was a conservative UI decision made in ADR-084 that is now overridden by M56 requirements.

2. **Skip All destination.** The `onSkipAll` callback on every overlay (except the last) clears the queue by setting `skipped = true` and popping. After the loop, `widget.onDone()` is called unconditionally. The caller (`ReviewScreen` / `ScanSummaryScreen`) is responsible for routing `onDone` to the Main Map — this is already the contract. No navigation change is needed inside `_pushDiscoveryOverlays()`.

3. **Inter-celebration gap.** A `Future.delayed(const Duration(milliseconds: 300))` is inserted after each `await push` call within the loop body (before the next iteration), gated by `if (!mounted || skipped) break`. The delay duration is extracted to a top-level constant `kCelebrationGapMs = 300` in `discovery_overlay.dart` so it can be overridden in tests.

No new class, provider, or state object is introduced. The fix is local to `_pushDiscoveryOverlays()` in `scan_summary_screen.dart` and the constant in `discovery_overlay.dart`.

**Consequences:**
- For a user with 15 newly discovered countries, all 15 overlays are shown sequentially; total wait time is approximately 15 × (overlay duration + 300 ms).
- Tests for `_pushDiscoveryOverlays()` must be updated to remove the 5-overlay cap expectation and to verify that all N overlays are shown.
- M56-04 (audio) attaches to `DiscoveryOverlay.initState()` — the sequential loop guarantees only one overlay is mounted at a time, so audio cannot overlap by construction.
- M56-05 (first-visited date) is additive to `DiscoveryOverlay` and does not affect the queue logic.

---

## ADR-109 — M56 Celebration Audio: `audioplayers` Package, App-Layer Only

**Status:** Proposed

**Context:** M56-04 requires a short audio effect to play when a country celebration (`DiscoveryOverlay`) is shown. No audio package currently exists in the project. The mute requirement states that audio must be silent when the device is muted (iOS silent switch / Android volume 0).

Three candidate packages exist for Flutter audio:

- `just_audio`: full-featured streaming player. Appropriate for music playback; has native background audio capabilities. Overkill for a single short SFX clip.
- `audioplayers`: lightweight single-clip playback. Suitable for SFX. Respects the iOS `AVAudioSession` ambient category by default (plays through the mute switch? — no: ambient mode is silenced by the silent switch on iOS). Actively maintained.
- `soundpool`: low-latency pool for short clips. Less widely adopted; API is less ergonomic for single-clip use.

The mute constraint is the deciding factor. On iOS, `AVAudioSession.Category.ambient` is silenced by the hardware mute/silent switch — the correct behaviour for an in-app celebration sound. `audioplayers` defaults to ambient mode on iOS, satisfying the requirement without additional configuration.

**Decision:**

Add `audioplayers: ^6.0.0` (or latest stable at build time) to `apps/mobile_flutter/pubspec.yaml` under `dependencies`. Do not add it to any package — audio is an app-layer concern.

A single bundled audio asset (`assets/audio/celebration.mp3`, ≤ 100 KB, duration < 2 s) is registered in `pubspec.yaml`. The file must be a short positive chime or pop; the specific clip is a Builder decision.

`DiscoveryOverlay._DiscoveryOverlayState.initState()` creates an `AudioPlayer`, calls `player.play(AssetSource('audio/celebration.mp3'))`, and disposes the player in `dispose()`. No provider, no singleton, no shared player state. Each overlay instance owns its own short-lived player. Because ADR-108 guarantees that only one `DiscoveryOverlay` is mounted at a time, concurrent audio playback cannot occur by construction.

No mute-detection code is written. `audioplayers` ambient mode on iOS and the system volume on Android provide the correct mute behaviour automatically.

**Consequences:**
- `audioplayers` adds a native dependency (iOS: AVFoundation; Android: MediaPlayer). The iOS `Podfile.lock` will update.
- `DiscoveryOverlay` gains an `AudioPlayer` field — it must remain `StatefulWidget` (already is).
- Widget tests for `DiscoveryOverlay` that run on the host (non-device) test environment must stub or ignore `AudioPlayer` initialisation. Tests should set `AudioPlayer.global.setLogLevel(LogLevel.none)` and wrap the play call in a try/catch to avoid `MissingPluginException` in host tests.
- The Builder must verify the asset path is consistent in both `pubspec.yaml` and the `AssetSource` call.

---

## ADR-110 — M56 Incremental Scan State: `lastScanAt` is the Boundary Marker

**Status:** Proposed

**Context:** M56-13 requires that after the first full scan, subsequent scans process only newly added images. M56-14 adds a UI control for incremental vs full scan. M56-15 auto-triggers an incremental scan on app open.

The scan pipeline already has partial infrastructure for this:

- `ScanMetadata.lastScanAt` (nullable TEXT, ISO 8601) is stored in the Drift `scan_metadata` table (schema v8). It is written by `scan_screen.dart` after a scan completes.
- `startPhotoScan({DateTime? sinceDate})` in `photo_scan_channel.dart` passes `sinceDate` to the Swift PhotoKit bridge, which filters `PHAsset.creationDate > sinceDate`. This is the incremental boundary (ADR-012).
- The `photo_date_records` Drift table stores `assetId` per scanned photo (added in a prior migration), providing an alternative deduplication mechanism.

**Decision:**

`lastScanAt` in `ScanMetadata` is the sole scan boundary marker for incremental scans. Its semantics are:

- `null` → no full scan has ever completed; incremental scan must not be offered or auto-triggered.
- Non-null ISO 8601 string → the UTC timestamp at which the most recent scan (full or incremental) completed. The next incremental scan passes this value as `sinceDate` to `startPhotoScan`.

**What constitutes "scanned"**: a photo is considered scanned if its `capturedAt` date is ≤ `lastScanAt` at the time the scan was initiated. Photos added to the library after `lastScanAt` are "new" and will be included in the next incremental scan. The PhotoKit `sinceDate` predicate uses asset `creationDate`; this matches `capturedAt` (which is derived from `PHAsset.creationDate`).

**Persistence**: `lastScanAt` is updated in `ScanMetadata` at the end of every successful scan (full or incremental), to the UTC `DateTime.now()` captured immediately before the scan starts (pre-scan timestamp, not post-scan, to avoid a race where photos taken during the scan are silently skipped on the next incremental pass).

**Full scan trigger**: when a full scan is requested (M56-14 or first-time scan), `sinceDate` is omitted from `startPhotoScan`. On completion, `lastScanAt` is written as normal. No additional state is needed to distinguish "full scan completed" from "incremental scan completed" — both update `lastScanAt`.

**Duplicate detection**: because `sinceDate` filters on `PHAsset.creationDate`, and `lastScanAt` is set to the pre-scan timestamp, any photo processed in the prior scan cannot appear in the next incremental scan. The `assetId` deduplication in `photo_date_records` remains as a defence-in-depth guard against clock skew or edge cases.

**Auto-trigger (M56-15)**: `AppLifecycleListener.onResume` (or `WidgetsBindingObserver.didChangeAppLifecycleState`) in `scan_screen.dart` checks `lastScanAt != null` and, if true, calls the incremental scan path. A boolean `_scanInProgress` guard prevents duplicate launches.

**Consequences:**
- No Drift schema migration is required — `lastScanAt` and `assetId` already exist.
- `ScanMetadata` must expose a `hasCompletedFirstScan` getter: `lastScanAt != null`. This is used by M56-15 auto-trigger and M56-14 UI.
- The Builder must verify that the pre-scan timestamp is captured before `startPhotoScan()` is awaited, not after.
- `sinceDate` already flows through the Swift bridge; no native code changes are needed for the incremental path.
- A full scan triggered from M56-14 clears no existing visit data — it re-processes all photos and merges results. Duplicate country detections are suppressed by the existing `upsert` semantics in `VisitRepository` and `TripRepository`.

---

## ADR-111 — M56 Pastel Region Colour Palette: Static Ordered List, Index-Mod Assignment

**Status:** Proposed

**Context:** M56-11 requires that regions in `CountryRegionMapScreen` are filled using a pastel colour palette with at least 12 distinct colours, cycling if a country has more than 12 regions, and with adjacent regions visually distinguishable where practical.

The current implementation uses two hardcoded colours: amber `_kVisitedFill` for visited regions and dark navy `_kUnvisitedFill` for unvisited regions. The task replaces the visited-region fill with a per-region pastel colour.

**Decision:**

A static constant list `kRegionPastelPalette` of exactly 12 `Color` values is defined in `lib/features/map/country_region_map_screen.dart`. The colours are desaturated mid-tones chosen to:

- Remain legible against the dark navy `_kOceanBackground`.
- Avoid conflict with the amber brand colour used for the app's "visited" highlight state.
- Be perceptually distinct from each other at typical map zoom levels.

The 12 colours are assigned to regions by index: `kRegionPastelPalette[regionIndex % 12]`. `regionIndex` is the 0-based position of the region in the sorted list returned by `RegionRepository.loadByCountry(countryCode)`. Sorting is alphabetical by `regionCode` (ISO 3166-2), which is deterministic and stable across rebuilds.

No graph-colouring algorithm is applied. Index-mod assignment does not guarantee that spatially adjacent regions receive different colours, but with 12 colours and typical region counts (≤ 30 for most countries), adjacent conflicts are rare and acceptable for an MVP pastel map.

The exact 12 colour values are a Builder decision. The constraint is: each colour must have HSL lightness ≥ 0.60 (pastel range) and saturation ≤ 0.55, and all 12 must be visually distinct when rendered at ≥ 30×30 px.

Unvisited regions retain the existing `_kUnvisitedFill` (dark navy). Only visited region fills change.

**Consequences:**
- `CountryRegionMapScreen` is the only file that changes for this task. No new file, no new provider.
- `kRegionPastelPalette` is a top-level constant, accessible with `@visibleForTesting` for the widget test that verifies 12+ region countries produce 12 distinct fill colours.
- If `RegionRepository.loadByCountry` returns regions in a non-deterministic order, the palette assignment will be unstable across rebuilds. The sort-by-`regionCode` step is therefore load-bearing and must be explicit in the implementation.
- Selection state (tapped region label) must remain visually distinct from the pastel fills — the existing amber `MarkerLayer` label is unaffected.
- The ADR does not define the 12 colour values — this is a Builder decision, constrained by the HSL bounds above.

---

## ADR-112 — M56 Card Design Image Consistency: Single Pre-Render and Deterministic Param Threading

**Status:** Accepted

**Context:** When a user selects and configures a card design in `CardGeneratorScreen` (template, orientation, year filter, entryOnly, heart order), tapping "Print your card" previously navigated to `ArtworkConfirmationScreen`, which triggered a fresh `CardImageRenderer.render()` call. For non-deterministic templates (Heart/randomized flag order, Passport with stamp scatter/rotation) and for templates with explicit user-controlled params (`entryOnly`, `aspectRatio`), this produced a different image than the one the user had been viewing and configuring. The user was confirming — and potentially purchasing — something different from what they selected.

Additionally, `CardImageRenderer._cardWidget()` ignored `entryOnly`, `aspectRatio`, `heartOrder`, and `dateLabel` entirely, so every call to the renderer used defaults regardless of what was configured.

**Decision:**

1. **Extend `CardImageRenderer.render()` and `_cardWidget()`** to accept and thread `entryOnly`, `cardAspectRatio`, `heartOrder`, and `dateLabel` to all template widgets. This makes every render call parametrically deterministic for a given set of inputs.

2. **Pre-render in `CardGeneratorScreen`**: when the user taps "Print your card", `_navigateToPrint()` calls `CardImageRenderer.render()` with the exact current state (`entryOnly`, `_aspectRatio`, `_heartOrder`, `dateLabel`) before pushing `ArtworkConfirmationScreen`. The `_printing` flag prevents double-taps and disables both action buttons during the render. On render failure, `preRender` is `null` and the flow falls back to in-screen rendering.

3. **`ArtworkConfirmationScreen` accepts `preRenderedResult: CardRenderResult?`**: if non-null, the screen sets `_result` and `_rendering = false` in `initState` without calling `_startRender()`. The user sees and confirms exactly the image that was pre-rendered. If null (fallback path), `_startRender()` is called as before, now passing `entryOnly` and `cardAspectRatio` for correctness.

4. **`LocalMockupPreviewScreen` receives `confirmedAspectRatio` and `confirmedEntryOnly`** from `CardGeneratorScreen`. When the user changes template inside the mockup screen, `_onTemplateChanged()` re-renders with `forPrint: true` for passport, `cardAspectRatio: widget.confirmedAspectRatio`, and `entryOnly: false` (template change resets to entry+exit).

5. **`_CardParams` includes `heartOrder`** so the same-params re-confirmation shortcut (ADR-103) correctly detects when the heart order has changed and requires re-confirmation.

**Consequences:**

- The pre-render adds a brief loading delay when "Print your card" is tapped (spinner shown inside the button). For typical stamp counts on target devices this is sub-second.
- Heart/randomized layouts are now deterministic within a single print flow: the pre-rendered layout is what gets confirmed. The user cannot see the "live" randomized layout and a "different" confirmation layout simultaneously.
- `CardImageRenderer` public API gains four optional named parameters with sensible defaults; all existing call sites without these params continue to compile and produce equivalent output (defaults match prior implicit behaviour for grid).
- Passport template re-renders inside `LocalMockupPreviewScreen` now correctly include print-safe margins.
- The fallback path (pre-render throws) preserves the prior behaviour for robustness; no user-visible failure mode is introduced.

---

## ADR-113 — M57 Passport Stamp Density and Preview Consistency

**Status:** Accepted

**Context:** `PassportLayoutEngine` capped stamp output at 20, producing one stamp per trip with alternating entry/exit labels. Users with 50+ trips expected a distinct entry stamp and exit stamp per trip. Additionally, the live card preview in `CardGeneratorScreen` used `forPrint=false` and was unconstrained in width, while `CardImageRenderer` renders at exactly 340 logical pixels with `forPrint=true` — producing visually different stamp sizes, margins, and positions in the preview and confirmation screens.

**Decision:**

1. **Two stamps per trip (entry + exit):** `PassportLayoutEngine._buildEntries()` now emits two `_StampEntry` records per `TripRecord` when `entryOnly=false`: entry (date = `startedOn`) then exit (date = `endedOn`). `StampData.fromTrip()` gains an optional `stampDate` parameter to support this. When `entryOnly=true`, only the entry stamp is emitted (unchanged).

2. **Cap raised to 200:** `_kMaxStamps` increased from 20 to 200. With 50 trips × 2, total stamps = 100 — well within the new cap.

3. **Dynamic stamp radius:** `baseRadius = 38 × √(min(1, 20/n))` clamped to `[6, 38]` px. For ≤ 20 stamps this equals 38 px (unchanged). Beyond 20 the radius scales down smoothly so stamps remain individually visible while fitting the canvas. Per-stamp ±10% size variety is preserved in non-print mode.

4. **Dynamic grid:** `gridCols` and `gridRows` scale with stamp count and canvas aspect ratio so cells distribute evenly across both landscape and portrait canvases.

5. **Relaxed collision threshold:** Minimum placement distance lowered from 80% to 50% of combined radii, allowing organic overlapping at high stamp counts. Best-effort fallback is unchanged.

6. **`wasForced` threshold lowered to 8 px** (consistent with the new 6 px minimum radius).

7. **Preview consistency:** `CardGeneratorScreen._buildTemplate()` passes `forPrint=true` to `PassportStampsCard` so margin and radius logic match the renderer. The preview `InteractiveViewer` is wrapped in `ConstrainedBox(maxWidth: 340)` so `PassportLayoutEngine` receives the same canvas width as `CardImageRenderer`.

**Consequences:**

- Users with many trips now see all stamps — at visually smaller but readable sizes — rather than a silent 20-stamp cap.
- Entry and exit stamps for the same trip show distinct dates (`startedOn` vs `endedOn`), making the passport metaphor more accurate.
- The live preview and the "Confirm your artwork" image are now pixel-consistent for passport cards.
- For cards with ≤ 20 trips, stamp size is unchanged (38 px); the visual difference is only apparent at higher trip counts.
- The `_buildEntries` extraction makes the layout loop cleaner and removes the interleaved `tripIdx`/`codeIdx` coupling.

---

## ADR-114 — M58 2.5D T-Shirt Mockup: Asset Format, Flip Animation, and Screen Layout

**Status:** Accepted

**Context:** `LocalMockupPreviewScreen` uses ten 600×800 RGB PNG placeholder images for all shirt mockups. The mockup area shares screen space equally with an options panel, leaving insufficient room for the user to appreciate the design. Switching front/back requires tapping a text chip; there is no swipe gesture or flip animation; there is no zoom.

**Decision:**

1. **Asset format — RGBA PNG at 1200×1600.** Replace all ten `assets/mockups/tshirt_*.png` files with 1200×1600 RGBA (transparent alpha channel) images with a proper shirt silhouette shape. Transparent background allows the canvas background colour to show through the shirt edges without a rectangular cut-off artefact. The same aspect ratio (3:4) is preserved so `LocalMockupPainter`'s existing `BoxFit.cover` logic continues to work. `printAreaNorm` coordinates are recalibrated to the new layout.

2. **Full-screen layout.** `LocalMockupPreviewScreen`'s body switches to a `Column` where the mockup `Expanded` widget takes all available space minus a fixed-height bottom bar (≈ 80 px) and the action button. Options are moved into a `DraggableScrollableSheet` anchored below the compact strip. The compact strip shows only the colour swatch row and a "More options" drag handle. This gives the mockup ~80% of the visible viewport. The `Approve / Complete` button remains outside the sheet so it is always reachable.

3. **`_ShirtFlipView` StatefulWidget.** Extracted to own the `AnimationController` (duration 350 ms, `Curves.easeInOut`), `GestureDetector` (horizontal drag), and `Transform` widget. It accepts `frontShirt`, `backShirt`, `frontSpec`, `backSpec`, `frontArtwork`, `backArtwork`, `showFront`, and `onFlipped`. The perspective transform uses `Matrix4.rotationY(angle)` with `matrix.setEntry(3, 2, 0.001)`. At the 90° midpoint (`controller.value >= 0.5`) the displayed face swaps, so the correct shirt image appears as the card "comes around." `LocalMockupPreviewScreen` listens to `onFlipped` and updates `_placement` to keep `_resolvedVariantGid` (checkout) in sync.

4. **Colour swatch picker.** The Colour `ChoiceChip` row is replaced with 32 px diameter filled `InkWell` circles. Selected swatch has a 2 px `colorScheme.primary` outline. The five hard-coded colour values (Black, White, Navy, Heather Grey, Red) are defined as constants in the screen file. Tapping a swatch calls the existing `_onVariantOptionChanged`.

5. **Zoom + pan.** The mockup canvas inside `_ShirtFlipView` is wrapped in `InteractiveViewer` (`minScale: 1.0, maxScale: 4.0`). A `TransformationController` is owned by `_ShirtFlipView`; double-tap resets it to identity. The controller is reset (`_transformationController.value = Matrix4.identity()`) whenever `onFlipped` fires or the parent notifies a colour change via a `key` change.

**Consequences:**

- `LocalMockupPainter` is unchanged; the compositing logic works the same at any asset size because it normalises coordinates via `printAreaNorm`.
- `ProductMockupSpecs.printAreaNorm` values must be re-calibrated for the new shirt layout; the debug overlay (`debugPrintArea: true`) can be used to verify calibration visually.
- The `_ShirtFlipView` widget is private to `local_mockup_preview_screen.dart`; no new public API.
- `MockupApprovalScreen` and `createMerchCart` are unchanged.
- The `InteractiveViewer` reset-on-flip ensures users cannot get lost at high zoom when switching sides.

---

## ADR-115 — M59 Photoreal Shirt Mockup: Split-Image Source Cropping and 3-Layer Fabric Compositing

**Status:** Accepted

**Context:**
M58 replaced 600×800 RGB placeholder images with programmatically generated 1200×1600 RGBA shirt silhouettes. While correctly shaped, these silhouettes lack photorealism — no fabric texture, no folds, no wrinkles. A single photoreal asset (`shirt-mockup-final.jpg`, 1600×1066) has been provided, with the front view on the left half and the back view on the right half.

Two decisions are needed: (1) how to address front/back from a single source image, and (2) how to composite artwork so it looks embedded rather than pasted on top.

**Decision 1 — Source cropping via `srcRectNorm` on `ProductMockupSpec`:**
Add an optional `Rect? srcRectNorm` field to `ProductMockupSpec`. When set, `LocalMockupPainter` uses only that normalised sub-rectangle of the source image when drawing the shirt background. Front specs use `Rect.fromLTWH(0.0, 0.0, 0.5, 1.0)` (left half); back specs use `Rect.fromLTWH(0.5, 0.0, 0.5, 1.0)` (right half). Null means use the full image (backward compatible with the poster spec).

This avoids splitting the image at load time (no extra `ui.Image` allocation) and keeps the entire cropping policy declarative in the spec.

**Decision 2 — 3-layer fabric-embedding compositing in `LocalMockupPainter`:**
Replace the single artwork layer + inner shadow with three layers:
1. Shirt background (cropped via `srcRectNorm`, BoxFit.cover).
2. Artwork at 0.92 opacity (BoxFit.contain inside print area), clipped to print area.
3. Shirt shading overlay: the same shirt image drawn again, cropped to print area, at 0.25 opacity with `BlendMode.multiply`. This reapplies the fabric folds and shadows over the artwork, creating the "embedded" effect.

The inner shadow from M58 is removed — the shading overlay subsumes it and looks more natural.

**Decision 3 — Single JPG shared for all colour variants:**
All five colour variants (Black, White, Navy, Heather Grey, Red) reference `shirt-mockup-final.jpg`. The colour swatch picker continues to function (it controls the Printful order colour), but the in-app preview shows the same photoreal shirt for all swatches. Per-colour photo assets are deferred to a future milestone.

**Consequences:**
- `ProductMockupSpec` gains one nullable field; all call sites are backward compatible.
- `LocalMockupPainter.paint()` gains one additional `drawImageRect` call (the shading overlay); performance impact is negligible for a single `CustomPaint`.
- The screen loads one image (the JPG) instead of two (front + back PNGs), halving asset load time.
- The preview colour will not match the swatch selection until per-colour photo assets are added. This is a known limitation accepted for M59.

---

## ADR-117 — M61 Passport Card Refinement: Safe Zones, Color Customization, and Rendering Consistency

**Status:** Accepted

**Context:**
Milestone 61 addresses design inconsistencies and layout issues in the Passport-style card. Key issues include:
1. Stamps overlapping text areas or leaving too much blank space on some screens.
2. Background appearing with a green tint instead of pure white/transparent.
3. Text rendering artifacts (underlines) and inconsistency between preview and confirmation screens.
4. Lack of user customization for stamp/date colors.
5. Inconsistent layout density between the generator screen and checkout flow.

**Decisions:**

**1. Explicit Safe Zones in `PassportLayoutEngine`:**
The layout engine will now enforce two safe zones where no stamps can be placed:
- **Title Safe Zone (Top):** The top 18% of the card height. This area is reserved for the centered title.
- **Branding Safe Zone (Bottom-Left):** A 110x40 logical pixel area (scaled by DPI) at the bottom-left corner. This area is reserved for the "Roavvy" wordmark and country count.
Stamps that intersect these zones will be rejected during the layout pass, ensuring zero overlap with text.

**2. Unified Layout Parameters & Scaling:**
To guarantee identical layout across all screens:
- All screens (Generator, Confirmation, Mockup) MUST use the exact same `Uint8List` bytes generated by the initial `CardImageRenderer.render()` call.
- The `CardGeneratorScreen` preview will be constrained to the same aspect ratio and logical width (340px) as the final print renderer to ensure the `PassportLayoutEngine` produces identical results.
- No re-rendering is allowed in `ArtworkConfirmationScreen` or `MerchVariantScreen` unless the user explicitly changes a design parameter (template, color, text).

**3. User-Configurable Stamp and Date Colors:**
`CardGeneratorScreen` will provide UI controls for:
- `stampColor`: A choice of 6 ink families or a "Multi-color" (randomized) mode.
- `dateColor`: Option to match the stamp color or use a fixed secondary ink.
These preferences are passed to `PassportStampsCard` and used by `StampPainter`.

**4. Pure White / Transparent Background:**
`PaperTexturePainter` is updated to remove the warm parchment tint (`0xFFF5ECD7`) when `transparentBackground` is true. For mobile display, the background will default to the app's surface color (pure white). The generated PNG for print will have a fully transparent alpha channel.

**5. Integrated Text Rendering (No Overlays):**
All text (Title and Branding) will be drawn directly onto the `Canvas` within the `PassportStampsCard`'s `CustomPainter` pass. This eliminates "underline" artifacts caused by Flutter's default `Text` widget inheritance in some `Material` contexts and ensures text is part of the flattened image.

**6. Editable Title Text:**
The auto-generated title (e.g., "12 Countries · 2024") can be overridden by the user in `CardGeneratorScreen`. The custom string is passed to the layout engine to calculate centered positioning within the top safe zone.

**Consequences:**
- `PassportLayoutEngine` signature changes to include safe zone definitions.
- `CardGeneratorScreen` state expanded to include `titleOverride`, `stampColor`, and `dateColor`.
- `PassportStampsCard` gains `CustomPainter` logic for Title and Branding.
- Visual density will be high and consistent because the same image is scaled rather than re-laid out.
- Underline artifacts will be eliminated as standard `Text` widgets are replaced by `TextPainter.paint()` calls.

---

## ADR-118 — M61 Grid Card Upgrade: Shared Title State and SVG Layout Engine

**Status:** Accepted

**Context:**
Milestone 61 replaces the emoji-based `GridFlagsCard` with a product-quality SVG flag layout. It must support landscape/portrait resizing, reactive updates when filters change, and allow the user to override the auto-generated title. The title override must apply to all card templates (Grid, Passport, Heart).

**Decisions:**

**1. Shared Title State in `TravelCard`:**
The `TravelCard` domain model will gain a `String? titleOverride` property. This allows `CardGeneratorScreen` to present a unified `TextField` that updates the state. All card templates (`GridFlagsCard`, `PassportStampsCard`, `HeartFlagsCard`) will consume this overridden title instead of their own generated text when it is present.

**2. Grid Math & Layout Engine:**
The grid will dynamically calculate rows and columns to perfectly pack `N` flag images of aspect ratio 4:3 into the given bounding box `(W, H)`. It will minimize wasted space and gracefully handle varying aspect ratios (e.g. portrait vs. landscape constraints). Emojis and `LayoutBuilder` text sizing will be fully removed in favor of this geometric solver.

**3. SVG Rendering via `FlagImageCache`:**
The new `GridFlagsCard` will use the `FlagTileRenderer` and `FlagImageCache` developed in M46 for the Heart Card. This ensures high-performance, pixel-perfect SVG rendering for export.

**Consequences:**
- The `TravelCard` model schema must be updated (backward compatible serialization).
- Existing `GridFlagsCard` tests will break as it moves from text rendering to custom image rendering.
- Re-layout happens instantly when the container bounds change or when the country list is altered via the timeline filter.

---

## ADR-119 — M62 Front Chest Ribbon Design: Dual-Sided Merch Architecture

**Status:** Accepted

**Context:**
Milestone 62 introduces a new standalone design specifically for the front chest of t-shirts: the "Front Chest Ribbon Design". It resembles a military medal ribbon, displaying Roavvy branding, exactly 8 flags per row, and the user's traveler status. Previously, the merch mockups showed the same card design (Grid, Heart, Passport, Timeline) on both sides or only supported one card layout.

**Decisions:**

**1. Dual-Image Mockup Architecture:**
The `LocalMockupPreviewScreen` will now distinguish between the front and back artwork. 
- The `backArtwork` will be the user's selected `TravelCard` (rendered as `_artworkImage`).
- The `frontArtwork` will be a dynamically generated image of `CardTemplateType.frontRibbon`.
- `CardImageRenderer` will be used to generate this front image asynchronously when the mockup screen initializes, applying the correct text color to contrast with the selected t-shirt color.

**2. `FrontRibbonCard` Component & Layout Math:**
A new `FrontRibbonCard` widget (and underlying `CustomPainter`) will be created. The layout engine for this design will strictly enforce exactly 8 flags per row, automatically scaling the flag tiles so the 8 tiles perfectly fill the 4-inch (conceptual) width. The background will be `Colors.transparent`.

**3. Dynamic Text Color via Parent State:**
The ribbon requires white text on dark shirts and black text on white shirts. The `LocalMockupPreviewScreen` will pass a `textColor` parameter (computed from the active `_colour` swatch) down to the `CardImageRenderer`, which passes it to the `FrontRibbonCard`.

**4. Data Model Augmentation:**
`CardTemplateType` gains `frontRibbon`. However, `frontRibbon` is not intended to be a standalone `TravelCard` saved to the database in the same way; rather, it is an automatic complement to t-shirt merch. The rendering parameters (e.g., `travelerLevel`) will be injected at render-time using the user's computed `XpState`.

**Consequences:**
- The print area for the front t-shirt mockup (`_kTshirtFrontPrintArea`) in `ProductMockupSpecs` must be recalibrated to reflect a small left-chest placement instead of a large center-chest placement.
- Changing the shirt color triggers a re-render of the front ribbon to recalculate text contrast, adding slight latency during color swaps.
- The `TravelCard` model does not need schema changes for this milestone beyond adding the enum value, as the ribbon configuration is derived at render-time.

---

## ADR-119 — M62 Create Card UX Redesign: Two-Stage Flow, Carousel Picker, and Standardised Editor

**Status:** Accepted

**Context:**
`CardGeneratorScreen` stacks template chips, multiple option-chip rows, a title editor, passport colour pickers, orientation chips, and a year slider above a small constrained card preview. The visual hierarchy is flat, controls have equal weight, and the live preview is too small. Amber/gold text and underline styles that are appropriate inside the rendered card bleed into the editor UI, creating an inconsistent aesthetic. There is no "choose a style first" mental model.

**Decision:**

Split `CardGeneratorScreen` into two focused screens:

**1. `CardTypePickerScreen`** — a full-screen horizontal carousel of card-type tiles. Each tile shows a live scaled-down preview of that card type using the user's actual data, plus the type name and a tagline. One tap navigates to `CardEditorScreen` with that type pre-selected. All existing entry points (`StatsScreen`, `LevelUpSheet`, `ScanSummaryScreen`, `MapScreen`, `MilestoneCardSheet`) push `CardTypePickerScreen` instead of `CardGeneratorScreen`.

**2. `CardEditorScreen`** — receives `CardTemplateType` as a constructor parameter and hosts:
- A compact control strip (inline title `TextField` + orientation `IconButton.outlined`).
- An Entry/Exit segmented toggle (Passport only, shown below the strip).
- A template-specific option row: Grid and Heart show a 4-option sort picker (Shuffle / By Date / A→Z / By Region); Passport shows a 3-option stamp-colour picker (Multicolor / Black / White).
- A conditional year range slider (when trips span multiple years).
- A maximally large live card preview in an `InteractiveViewer` (`Expanded`).
- Share and Print action buttons fixed at the bottom.

**Sort order for Grid:** `HeartLayoutEngine._sortCodes` is promoted to `HeartLayoutEngine.sortCodes` (public static). Grid applies this function to the displayed codes list before passing to `GridFlagsCard`, so the template widget remains stateless with respect to ordering.

**Passport stamp colour modes (`PassportColorMode` enum, 3 values):**
- `multicolor` → existing default (`stampColor = null`, parchment background).
- `black` → `stampColor = Color(0xFF1A1A1A)`, `dateColor = Color(0xFF1A1A1A)`, parchment background.
- `white` → `stampColor = Colors.white`, `dateColor = Colors.white`, `transparentBackground = true`; the editor wraps the preview in `ColoredBox(color: Colors.black)` so white stamps are visible. The print-time render also uses `transparentBackground = true` (white ink on transparent — reuses ADR-117 flag).

**Typography:** No `TextDecoration.underline` and no amber/gold text appear anywhere on either editor screen. The amber accent is used only for a subtle selected-state border/fill on the sort-order and colour-mode chips.

`CardGeneratorScreen` and its private widget classes remain in file but are no longer referenced from any navigation callsite. `ArtworkConfirmationScreen` and `LocalMockupPreviewScreen` are untouched; `CardEditorScreen` passes them the same pre-rendered bytes via the same `_CardParams` + `CardImageRenderer.render()` contract as `CardGeneratorScreen` did.

**Consequences:**
- Entry into the card flow is two taps minimum (picker → editor → action). This is intentional — the picker showcases templates and sets the "choose a style first" mental model.
- `HeartFlagOrder` is now shared between Heart and Grid ordering — no new enum required.
- `PassportColorMode` is a new enum scoped to `card_editor_screen.dart`; it is not added to `shared_models` because it is a pure UI concept.
- Existing widget tests for `CardGeneratorScreen` are migrated to test `CardEditorScreen` directly; the `card_generator_heart_order_test.dart` file is replaced by a `card_editor_screen_test.dart` file.

---

## ADR-120 — M63 Dual-Placement T-Shirt: Multi-File Print and Mockup Architecture

**Status:** Accepted

**Context:**
M62 built a dual-image local mockup preview — front chest ribbon + back travel card — but the backend pipeline (`createMerchCart`, `shopifyOrderCreated`) still handles a single print file and single mockup URL. Specifically:

1. `_onApprove()` sends only `clientCardBase64` (the back artwork); the front ribbon image is never uploaded.
2. `createMerchCart` generates one print file and calls `generatePrintfulMockup` for one placement.
3. `shopifyOrderCreated` submits one file with `type: 'default'` to Printful, discarding the back design.
4. The mobile ready-state shows a single `mockupUrl` regardless of which side is displayed.

This milestone extends the pipeline to handle both placements end-to-end.

**Decisions:**

**1. Dual print file storage: two files per order**

`MerchConfig` gains `frontPrintFileStoragePath`, `frontPrintFileSignedUrl`, `frontPrintFileExpiresAt`, `backPrintFileStoragePath`, `backPrintFileSignedUrl`, `backPrintFileExpiresAt`, `frontMockupUrl`, `backMockupUrl`. The deprecated single-file fields (`printFileStoragePath`, `printFileSignedUrl`, `printFileExpiresAt`, `mockupUrl`, `placement`) are kept as optional fields for backward compatibility with existing Firestore documents. New orders always use the dual-file fields.

**2. Request shape: `frontCardBase64` + `backCardBase64`**

`CreateMerchCartRequest` gains `frontCardBase64?: string` (front ribbon PNG, base64) and `backCardBase64?: string` (back card PNG, base64). The existing `clientCardBase64` field is accepted as an alias for `backCardBase64` to avoid breaking any callers not yet updated. Both are subject to the existing 5.5M character guard.

**3. Front ribbon canvas pre-composition (Option A)**

Printful's DTG front placement covers the full print area (nominally ~12×16 inches). There is no native "chest-left" placement type in the Gildan 64000 catalog. To produce a small left-chest print:

- The `createMerchCart` function receives the ribbon PNG (small, transparent background).
- Using `sharp`, the function composites the ribbon onto a transparent `4500×5400` canvas at a defined left-chest offset (`_kRibbonOffsetLeft = 750, _kRibbonOffsetTop = 900`, equivalent to ~5 in from left, ~6 in from top at 150 DPI).
- The ribbon is scaled to `_kRibbonWidthPx = 600` (4 in at 150 DPI) before compositing.
- The composite is uploaded as `print_files/{configId}_front.png`.
- These offset constants are exported as named values so they can be updated after test-order calibration without restructuring the code.

Option B (Printful positioning parameters in file submission) was considered and rejected: the v2 orders API does not expose arbitrary file placement coordinates for DTG orders; placement is controlled by print area, not per-file offsets.

**4. Single dual-placement Printful mockup task**

`generatePrintfulMockup` is replaced by `generateDualPlacementMockups(variantId, frontUrl, backUrl)`. A single `POST /v2/mockup-tasks` request specifies both placements:
```json
"placements": [
  { "placement": "front", "technique": "dtg", "layers": [{ "type": "file", "url": frontUrl }] },
  { "placement": "back",  "technique": "dtg", "layers": [{ "type": "file", "url": backUrl  }] }
]
```
The poll response includes mockups for both placements in `catalog_variant_mockups[].mockups`. Both are extracted and returned as `{ frontMockupUrl, backMockupUrl }`. This avoids two round-trip API calls and stays within the existing 20s polling window.

**5. Printful order: explicit placement file types**

`shopifyOrderCreated` submits:
```json
"files": [
  { "url": "...", "type": "front" },
  { "url": "...", "type": "back" }
]
```
`type: 'default'` is no longer used for new orders. For legacy `MerchConfig` documents where `frontPrintFileStoragePath` is null, the function falls back to the prior single-file behavior (`type: 'default'` with `config.printFileStoragePath`). This ensures historical orders are not broken.

**6. Mobile: `_frontRibbonBytes` stored alongside `_frontRibbonImage`**

`LocalMockupPreviewScreen` stores `Uint8List? _frontRibbonBytes` from `CardRenderResult.bytes` when `_loadFrontRibbonImage()` runs. This avoids a redundant PNG re-encode from the decoded `ui.Image`. `_onApprove()` sends both `frontCardBase64` (from `_frontRibbonBytes`) and `backCardBase64` (from `_artworkBytes`). The `placement` field is removed from the callable payload (placement is now always both).

**7. Ready-state flip-tracking**

`LocalMockupPreviewScreen` adds `_frontMockupUrl`, `_backMockupUrl`, and `_showingFront`. `_onFlipped(bool showFront)` (previously a no-op) now calls `setState(() => _showingFront = showFront)`. The ready-state mockup image renders `_showingFront ? _frontMockupUrl : _backMockupUrl`, falling back to the local mockup when the URL is null.

**Consequences:**
- Storage cost doubles for t-shirt orders (two print files vs one). At current scale this is negligible.
- `createMerchCart` Cloud Function timeout is unchanged (300s); dual print generation adds ~1s; dual mockup polling uses one task not two.
- Old Firestore documents remain valid; `shopifyOrderCreated` backward compat guard is required indefinitely (documents are never rewritten).
- `MockupApproval.placementType` is deprecated — new approvals omit it; existing records are unaffected.
- Test-order calibration of `_kRibbonOffsetLeft` / `_kRibbonOffsetTop` is required after deployment; initial values are an informed estimate.


---

## ADR-121 — M64 Stamp Color Selection Moved to T-Shirt Design Stage

**Status:** Accepted

**Context:**
`CardEditorScreen` showed a `_PassportColorPicker` (multicolor / black / white) before the user had chosen a shirt color. The user then confirmed artwork at `ArtworkConfirmationScreen` before entering the t-shirt designer. This sequence made bad combinations (white stamps on white shirt; parchment patch on black shirt) possible and meant the approval was given before the full design context was visible.

**Decisions:**

**1. Remove `_PassportColorPicker` from `CardEditorScreen`**
The stamp color picker is removed from the card creation stage entirely. `CardEditorScreen` renders passport cards with `stampColor: null` (multicolor default). The `passportColorMode` field is removed from `_CardParams`. Layout-affecting fields (entry/exit, title, year range) remain unchanged.

**2. Skip `ArtworkConfirmationScreen` in the passport→merch path**
`CardEditorScreen._onPrint()` navigates directly to `LocalMockupPreviewScreen` with `artworkConfirmationId: null`. The `ArtworkConfirmation` Firestore record is created inline inside `_onApprove()` — this path already exists and is already tested. The `ArtworkConfirmation` will now carry the correct final `stampColor`/`dateColor`/`transparentBackground` values rather than a premature upfront choice.

**3. `PassportColorMode` moves to `lib/features/merch/merch_stamp_color.dart`**
The enum and its extension (`stampColor`, `dateColor`, `transparentBackground`) are moved to a file shared between `card_editor_screen.dart` (if it still needs the type for any reason) and `local_mockup_preview_screen.dart`. This avoids a dependency from `merch` on `cards`.

**4. Stamp color selection added to `LocalMockupPreviewScreen` (passport + t-shirt only)**
A `PassportColorMode _passportColorMode` field is added to screen state. A `_PassportStampColorPicker` chip row appears below the shirt colour swatches when `_isTshirt && _template == CardTemplateType.passport`. The picker is hidden for all other templates and for poster products.

**5. Auto-suggest and hard-disable rules**

Suggest (applied whenever shirt color changes):
- Black → white stamps
- White → black stamps
- Navy → white stamps
- Heather Grey → black stamps
- Red → white stamps

Hard-disabled combos (chip greyed, non-tappable):
- Black shirt: black stamps, multicolor disabled
- White shirt: white stamps disabled
- Navy shirt: black stamps, multicolor disabled
- Red shirt: multicolor disabled
- Heather Grey: nothing disabled

Rationale: `multicolor` uses a parchment background — a rectangular patch that looks bad on dark shirts. `white` stamps on a white shirt are invisible. `black` stamps on black/navy are near-invisible.

**6. `_passportColorMode` wires to `_artworkVariantIndex`**
The existing `_artworkVariants[3]` mechanism is reused:
- `multicolor → index 0` (initial multicolor render from `widget.artworkImageBytes`)
- `black → index 1` (re-rendered with `stampColor: Color(0xFF1A1A1A), transparentBackground: true`)
- `white → index 2` (re-rendered with `stampColor: Colors.white, transparentBackground: true`)

Layout is deterministic (same seed = same stamp positions), so re-rendering with a different color produces identical stamp placement — only the ink color changes.

**7. Vertical swipe variant cycling removed**
The hidden vertical swipe gesture that previously cycled through stamp color variants is removed. The explicit picker UI replaces it.

**Consequences:**
- The passport card creation stage is simpler (no color decision required there).
- `ArtworkConfirmation` is always created with the correct final stamp color.
- White-on-white and other visually invalid combos are prevented at the UI level.
- Non-passport templates and poster products are unaffected.
- `_CardParams` loses `passportColorMode`; existing re-confirmation shortcut logic is unaffected (field simply not compared).
- `ArtworkConfirmationScreen` class is retained but no longer reachable via the passport→merch path. It may still be used by other potential entry points in future.

---

## ADR-116 — M60 Globe Map Orthographic Projection and Gesture Navigation

**Status:** Accepted

**Context:**
The app provides a flat 2D country/region map, but we introduced a 3D orthographic globe view (`GlobeMapWidget`) for M60 to enhance visual delight. The interaction mechanics of panning a 3D globe using a 2D screen coordinate system need to feel intuitive.

**Decisions:**

**1. Pure-Dart Orthographic Projection**
- We use a pure-Dart `GlobeProjection` class that mathematically transforms lat/lng pairs to screen `Offset`s based on a rotation matrix (`rotLat`, `rotLng`) and scale.
- We do not use WebGL or heavy 3D rendering engines; `CustomPainter` draws projected polygons natively.

**2. Gesture Mapping (Pan / Spin Direction)**
- A standard map pan feels like "dragging the paper under your finger." A 3D object spin feels like "pushing the surface."
- **Up / Down (Latitude):** Moving the finger *up* the screen pushes the globe *up* (tilting the north pole away), effectively scrolling the view South. This means `rotLat` subtracts the vertical delta (`- delta.dy`).
- **Left / Right (Longitude):** Moving the finger *left* on the screen drags the globe *left* (spinning it East-to-West), effectively moving the view East. To achieve this, `rotLng` adds the horizontal delta (`+ delta.dx`).
- This mixed polarity (`- delta.dy` for latitude, `+ delta.dx` for longitude) creates the most natural, expected physical interaction for the user when spinning the globe.
- **Do not reverse these directions.** They have been explicitly tuned and approved by the user.

**3. Antimeridian Handling**
- Rings that cross the antimeridian (±180° longitude) are detected and split mathematically by the projection layer to prevent polygon rendering anomalies (where a country stretching from 179° to -179° would draw across the entire globe face).

**Consequences:**
- Zero dependency on heavy mapping SDKs.
- Polygons and styling exactly match the 2D flat map because they consume the same Riverpod data models.
- Gestures feel like spinning a physical globe rather than dragging a 2D map.


## ADR-125 — M70 Passport Stamp UX: Portrait Lock, Shuffle Seed, Year-Free Titles

**Status:** Accepted

**Context:**
The passport stamp card editor had three UX problems:
1. The landscape/portrait orientation toggle applied to all card templates including passport, adding unnecessary complexity with little value — passport stamps read naturally in portrait only.
2. Users had no way to explore different stamp arrangements; the layout was always deterministic (hash of country codes), making it feel static.
3. Title generation — both AI and rule-based fallback — included year information in the output, duplicating the date label that already appears on the card.

**Decisions:**

**1. Passport card fixed to portrait**
The orientation `IconButton` in `_ControlStrip` is conditionally hidden when `templateType == CardTemplateType.passport`. `initState` forces `_portrait = true` when the template is passport, preventing landscape state being inherited from a previous session. The orientation toggle remains fully functional for Grid, Heart, Timeline, and FrontRibbon templates.

**2. Stamp shuffle via nullable seed**
`PassportStampsCard` gains a nullable `int? seed` parameter (constructor remains `const`). The seed threads through `_PassportPagePainter` → `PassportLayoutEngine.layout(seed:)`, which already supported this via `effectiveSeed = seed ?? countryCodes.join().hashCode`. `_CardEditorScreenState` holds `_stampLayoutSeed` (initially `null` = deterministic default). A `Icons.shuffle_rounded` `IconButton.outlined` in `_ControlStrip` — visible only for passport template — fires `setState(() => _stampLayoutSeed = Random().nextInt(0x7FFFFFFF))`. The seed is session-persistent: navigating away and back resets it only if `initState` is called again (i.e. the screen is fully removed from the tree).

**3. Year removed from title generation**
- `_generateTitle()` in `CardEditorScreen` no longer computes `startYear`/`endYear` or passes them to `TitleGenerationRequest`. The year computation block is deleted.
- `ios_title_channel.dart` no longer sends `startYear` / `endYear` in the method channel args map.
- `AiTitlePlugin.swift` no longer reads `startYear`/`endYear`. The prompt is rewritten to: request 2–4 words, explicitly forbid years and colons, and provide region context instead. System instructions reinforce playful/human tone. Post-processing strips `"`, `'`, `:` and collapses whitespace.
- `RuleBasedTitleGenerator` removes `_yearSuffix()` entirely. Sub-region clusters expanded from 4 to 16 (Nordic Wander, Baltic Loop, British Isles, Iberian Road, Alpine Escape, Benelux, Mediterranean Escape, Southern Europe, Balkan Trail, East Asia, Southeast Asia, Indian Subcontinent, Indian Ocean, Pacific Islands, Central America, Caribbean Hop). Continent labels updated to more evocative alternatives (Euro Wander, Asian Escape, etc.).

**Consequences:**
- Portrait-only passport reduces test surface and eliminates a class of layout bugs.
- Shuffle is fast (pure Dart, synchronous seed change → `setState`); layouts are visually distinct across the `0x7FFFFFFF` seed space.
- Titles never include years; the card's date label (e.g. "2018–2024") is the sole year reference.
- `TitleGenerationRequest.startYear` / `.endYear` fields are retained on the model for potential future use but are no longer populated at the call site.
- Post-processing in Swift is additive (strip-only); it cannot introduce regressions in the AI path.

---

## ADR-135 — M90 Hero Image Display: MethodChannel Thumbnail Fetch + Reactive HeroImageView

**Status:** Accepted

**Context:** M89 persists hero image `assetId` values in Drift. M90 needs to display those images in journal trip cards, the country detail sheet, and scan summary. Photo bytes cannot be bundled or cached to disk (ADR-002); they must be fetched on-demand from PHImageManager using the stored `assetId`.

**Decision:**
1. A dedicated `roavvy/thumbnail` MethodChannel (`ThumbnailPlugin.swift`) fetches JPEG bytes for a given `assetId` + `size` via `PHImageManager.requestImage`. `isNetworkAccessAllowed = false` on all requests. Results cached in `NSCache` (keyed `assetId+size`) for the session lifetime only.
2. `HeroImageView` is a `StatefulWidget` that calls the channel on first build, shows an animated shimmer pulse while loading, displays the decoded image when available, and falls back to a solid `fallbackColor` tile when `assetId` is null or the asset is unavailable.
3. The edit pencil (optional `onEditTap`) opens `HeroOverridePicker` — a bottom sheet showing rank-1/2/3 candidates. "Use this photo" calls `HeroImageRepository.setUserSelected`; "Reset to auto" calls `clearUserSelected`. This preserves the `isUserSelected` guard from ADR-134.
4. Three new Riverpod providers: `bestHeroForCountryProvider(countryCode)` streams highest-scoring rank-1 hero for a country; `bestHeroFromScanProvider(tripIds)` is a one-shot Future for the scan summary.
5. `ScanSummaryScreen` gains an optional `newTripIds` parameter (default `const []`). Best-shot section is hidden when `bestHeroFromScanProvider` returns null — no shimmer, no placeholder.

**Consequences:**
- Photo bytes are never written to Drift, Firestore, or any network path (extends ADR-002).
- NSCache is session-scoped — no on-disk thumbnail files to manage or delete.
- `HeroImageView` is safe to drop into any widget tree; it degrades gracefully to a colour tile.
- Override picker preserves the `isUserSelected` guard permanently (ADR-134).
- `ScanSummaryScreen` is backwards-compatible: existing callers omit `newTripIds` and the best-shot section is simply absent.

---

## ADR-136 — M91 Memory Pulse: Anniversary Detection, Label-Driven Copy, and In-App Card

**Status:** Accepted

**Context:**
M91 surfaces travel anniversaries as in-app memory cards and optional local push notifications. Key decisions concern: how to detect anniversaries from the existing `hero_images` Drift table (millisecond-epoch `capturedAt`), how to generate personalised copy without AI or network, how to store dismissal state, and how to surface the card on the map screen without restructuring the existing `ConsumerWidget`.

**Decision:**

1. **Anniversary detection via `customSelect`**: The Drift typed query API does not support arbitrary SQLite date functions. Anniversary detection uses `db.customSelect` with `strftime('%m-%d', capturedAt / 1000, 'unixepoch') = '?'` (dividing by 1000 because `capturedAt` is stored as Unix milliseconds). This is the only viable approach short of loading all rows into memory. Filtered to `rank = 1` and `capturedAt < (today - 1 year as ms)`.

2. **Copy generation from Roavvy labels**: Notification and card copy is built from the hero image's `primaryScene`, `mood`, `activity`, and `countryCode`. A local `kMoodEmoji` constant map converts labels to emoji. No AI call, no network. Falls back gracefully to "{N} years ago today in {country}" when labels are absent.

3. **Dismissal in SharedPreferences (not Drift)**: Dismissal is a transient UI preference, not travel data. Key format: `memoryPulse:dismissed:{tripId}:{yyyy-MM-dd}`. Additionally mirrored in a session-scoped `memoriesDismissedProvider` (`StateProvider<Set<String>>`) so dismissed cards vanish immediately without re-querying the DB.

4. **`MapScreen` stays `ConsumerWidget`**: Animated slide-in and cold-start ValueNotifier listener are isolated in a private `_MemoryPulseSection` child widget (`ConsumerStatefulWidget`). `MapScreen.build` only reads `todaysMemoriesProvider` and passes the filtered list down. This avoids converting `MapScreen` to a `StatefulWidget`.

5. **Single scheduled notification (ID 2)**: At most one memory pulse notification is outstanding at any time. `scheduleMemoryPulse` cancels the previous `_kMemoryPulseNotificationId = 2` before scheduling the new one. Re-scheduled on each app launch.

6. **Cold-start payload routing**: The `memoryPulse:{tripId}` payload extends the existing tab-routing system. `_onTap` already handles `tab:N`; M91 adds an `else if (payload.startsWith('memoryPulse:'))` branch that sets `pendingMemoryTripId.value`. `getLaunchMemoryTripId()` parallels the existing `getLaunchTab()` for cold-start detection.

**Consequences:**

- `customSelect` queries are not type-safe; must be tested with integration tests against a real Drift in-memory DB.
- `hero_images` Drift schema unchanged (v11 remains); no migration needed.
- No new package dependencies: SharedPreferences already present; `flutter_local_notifications` + `timezone` already present.
- Dismissal is not persisted across calendar days (same key includes the date); stale keys accumulate in SharedPreferences but are harmless and small (< 1 KB total).
- `MapScreen` stays a `ConsumerWidget`; existing tests are unaffected.

---

## ADR-137 — M92 Hero Label Injection into Title Generator

**Status:** Accepted

**Context:**
M92 enriches the existing rule-based title generator with hero image labels (scene, mood, activity) from the M89 pipeline. Labels are stored per-trip in the `hero_images` table and exposed via `heroForTripProvider`. The title generator must remain stable when no label data is available (first launch, un-analysed trips) and must not require network calls or AI changes.

**Decisions:**

1. **`heroLabels: List<HeroLabels>?` added to `TitleGenerationRequest`**: Optional field; `null` or empty list causes the generator to fall through to existing geography logic. No breaking change to existing callers or AI plugin.

2. **Priority chain in `RuleBasedTitleGenerator._compute()`**: Label lookup (scene+mood combo → scene+activity combo → scene solo → mood solo) runs before single-country name and sub-region cluster checks. When label lookup matches, the result is returned immediately. All label title tables (`_kSceneMoodTitles`, `_kSceneActivityTitles`, `_kSceneTitles`, `_kMoodTitles`) are hardcoded constants — no dynamic data or network.

3. **`HeroLabelAggregator.aggregate()`**: Multi-trip aggregation uses confidence-weighted frequency to select the dominant `primaryScene`, `mood`, and `activity`. Confidence weight = `confidence + 1.0` so even unconfident labels contribute. Returns `null` when all inputs are empty.

4. **Card editor reads from Riverpod cache only**: `_fetchHeroLabelsForTrips` calls `ref.read(heroForTripProvider(trip.id))` — a synchronous cache read, no new subscriptions. If the stream hasn't emitted yet, `valueOrNull` returns `null` and the generator falls back to geography titles. This keeps `_generateTitle` non-blocking and avoids redundant DB reads.

5. **AI title plugin unchanged**: `IosOnDeviceTitleGenerator` passes through to `RuleBasedTitleGenerator` on failure; label enrichment automatically applies on that fallback path without touching Swift code.

**Consequences:**

- Title quality improves for analysed trips immediately after the first hero scan completes.
- No new package dependencies.
- `TitleGenerationRequest` has one new optional field; all existing callers compile unchanged.
- Label title tables are O(1) lookup; no performance impact.

---

## ADR-138 — M93 Background Image Compositing for Share Cards

**Status:** Accepted

**Context:**
M93 adds an optional photo background layer to passport and grid share cards. A user's travel photo is composited behind stamps/flags at both preview and print resolution. The background image must not be persisted to Firestore (privacy constraint) and must not break existing render paths.

**Decisions:**

1. **`backgroundImageBytes: Uint8List?` flows through the render stack**: `card_editor_screen → card_templates → CustomPainter.paint()`. The bytes are decoded to `ui.Image` asynchronously in `StatefulWidget` state (`_GridFlagsCardState`, `_PassportPagePainterState`) via `ui.instantiateImageCodec` before being passed to the synchronous `CustomPainter`. This avoids async work inside `paint()`.

2. **`_drawBackgroundPhoto()` top-level helper**: Shared by `_GridPainter` and `_MultiStampPainter`. Computes a BoxFit.cover source rect crop and draws via `canvas.drawImageRect` at configurable opacity (default 0.70 for passport, 0.55 for grid).

3. **Layer stack — passport**: photo (70% opacity) → gradient overlay (bottom 30%, transparent→black) → parchment texture at 25% opacity (via `saveLayer`) → stamps (BlendMode.multiply unchanged) → title/branding.

4. **Layer stack — grid**: photo (55% opacity) → dark radial vignette → text zones → flag tiles.

5. **`CardBackgroundPicker` bottom sheet**: Shows "No background" tile (sentinel `'__none__'`), hero image candidates (from `HeroImage` list via `ThumbnailChannel`), and recent library photos (30, via `photo_manager`). Returns `String?` assetId via `Navigator.pop`. Sentinel distinguishes explicit "no background" from sheet dismissal (both would otherwise return `null`).

6. **Preview vs print resolution**: Preview bytes fetched at size 1024 via `ThumbnailChannel.getThumbnail`. Print bytes fetched at full resolution via `ThumbnailChannel.getFullResolutionImage` (calls `getThumbnail(size: 0)` → `PHImageManagerMaximumSize`) immediately before `CardImageRenderer.render()`.

7. **`backgroundAssetId` NOT persisted to Firestore in M93**: Background selection is transient per session. Only `{countryCode, firstSeen, lastSeen}` ever leaves the device.

8. **`ui.Image` disposal**: `_GridFlagsCardState` and `_PassportPagePainterState` each implement `dispose()` to call `_backgroundImage?.dispose()`, preventing GPU texture memory leaks.

**Consequences:**

- Background images render correctly in both WYSIWYG capture (passport share) and off-screen `CardImageRenderer` capture (grid print).
- No Firestore schema changes required.
- `card_templates.dart` `PassportStampsCard` and `GridFlagsCard` each gain one new optional param; all existing callers compile unchanged.
- `CardImageRenderer.render()` gains `backgroundImageBytes` param; existing callers are unaffected.

---

## ADR-139 -- M94 Year in Review: Data Aggregation, Card Rendering, and Notification Routing

**Status:** Accepted

**Context:**
M94 adds a full-screen annual travel summary shown in Dec/Jan. It aggregates trips,
hero images, and labels for a given year, renders a shareable 1080x1920 mosaic card,
and schedules a New Year push notification.

**Decisions:**

1. **`YearInReviewData` lives in `mobile_flutter` only**: It is a view-model aggregating
   TripRecord + HeroImage + computed stats. It is not a wire type and is never synced to
   Firestore, so it does not belong in `shared_models`. No schema migration required.

2. **Self-contained RepaintBoundary rendering (not CardImageRenderer)**: The YIR card
   has fundamentally different data (year, hero map, stats) vs. country-code-based cards.
   Extending CardImageRenderer's signature would require large API changes for a one-off
   format. Instead, YearInReviewScreen hosts an Offstage `_YearInReviewCardLoader` with a
   GlobalKey<RenderRepaintBoundary>; share captures it via `boundary.toImage(pixelRatio:3)`.
   This is the same mechanism that underlies CardImageRenderer, just applied inline.

3. **`yearInReviewDataProvider` as `FutureProvider.family<YearInReviewData?, int>`**:
   Year is the cache key. Placed in `lib/features/year_in_review/year_in_review_providers.dart`
   alongside the service (not in global `providers.dart`), following the pattern of
   `hero_providers.dart`. `YearInReviewService` is constructed inline in the provider.

4. **Thumbnail loading gate for share**: `_YearInReviewCardLoader` loads all up-to-9
   thumbnail bytes via `ThumbnailChannel` before setting `_thumbsReady = true`. Share
   button is disabled until `_thumbsReady`. This prevents blank tiles in the exported PNG.

5. **Notification routing follows M91 pattern**: `pendingYearInReviewYear` is a
   `ValueNotifier<int?>` on `NotificationService.instance`. `_YearInReviewBanner` adds a
   listener in `initState` and navigates to `YearInReviewScreen` on match, mirroring how
   `_MemoryPulseSectionState` handles `pendingMemoryTripId`. ID 3 is reserved; IDs 0-2
   remain unchanged (nudge, achievement, memory pulse).

6. **Review year calculation**: Dec => reviewYear = currentYear (preview current year's
   trips). Jan => reviewYear = currentYear - 1 (full prior year). Notification always
   delivers Jan 1st for the prior year review.

**Consequences:**

- No `shared_models` changes; no Firestore schema changes.
- `CardImageRenderer` signature unchanged.
- The YIR card cannot be used in the merch flow (by design — it is portrait-only 9:16,
  not compatible with t-shirt/poster templates).
- Notification ID 3 is now reserved; future notifications must use ID 4+.

---

## ADR-155: Social Merch & Travel Identity System (M105)

**Status:** Accepted

**Context:**

The merch gallery previously displayed a flat ranked list of options. The experience lacked
emotional resonance — nothing connected design options to the user's specific travel
identity or encouraged sharing. Three pillars are needed: Travel Identity (personalised
copy), Merch Reveal (cinematic entry + featured lead card), and Social Export.

**Decisions:**

1. **`TravelIdentity` + `TravelIdentityInfo` in `travel_identity.dart`**: 13 identity
   variants (passportCollector, europeExplorer, asiaExplorer, africaExplorer,
   americasExplorer, oceaniaExplorer, mediterraneanExplorer, islandExplorer,
   hemisphereHopper, worldTraveller, globalExplorer, frequentFlyer, adventurer).
   `TravelIdentityInfo.forContext()` resolves from achievement scope → code count → trip
   count → stamp count (first-match cascade). Kept in `mobile_flutter` (not
   `shared_models`) as it is a UI-layer concern.

2. **`MerchDrop` + `kCurrentMerchDrops` in `merch_drop.dart`**: Named curated drop concept
   with badge string, template list, and active flag. `MerchDrop.forTemplate()` looks up
   the first active drop for a given template. Drop badge is prepended to section header
   labels in `MerchContext._buildFromRankedTemplates`. New drops are added to
   `kCurrentMerchDrops` without changing pipeline logic.

3. **`MerchOptionFeaturedEntry` + `MerchOptionFeaturedCard`**: The top-ranked option per
   `_buildFromRankedTemplates` is emitted as `MerchOptionFeaturedEntry` (new sealed
   subtype of `MerchOptionListItem`). The featured card renders a larger back-shirt preview
   at 160 px height with a gold "✦ Best Match" badge and a prominent "Design This Shirt"
   CTA, differentiated from the standard `MerchOptionCard` thumbnail pair.

4. **Staggered reveal animations on `MerchOptionCard`**: `index` param + 60 ms per-card
   delay + `AnimationController` (350 ms) with `FadeTransition` + `SlideTransition`
   (Offset(0, 0.08) → zero, `Curves.easeOut`). `MerchOptionFeaturedCard` uses a 400 ms
   controller with no delay (it is always index 0).

5. **`_CelebrationHeader` in `AchievementMerchOptionScreen`**: When `MerchContext.identity`
   is non-null, the subtitle row is replaced by an animated header showing the identity
   emoji (scale animation via `TweenAnimationBuilder`, elastic curve), display name in
   gold (#FFD700), achievement subtitle, and identity tagline in italic white38. Falls back
   to the plain subtitle when identity is null.

6. **`MerchShareExporter` in `merch_share_exporter.dart`**: Static `share()` method writes
   artwork bytes to a temp file then calls `Share.shareXFiles()` from `share_plus ^10`.
   A share icon appears in the `LocalMockupPreviewScreen` AppBar actions whenever
   `_artworkBytes` is non-null. No custom share card widget — the existing artwork bytes
   are shared directly as `roavvy_design.png`.

**Consequences:**

- `MerchContext`, `MerchStory`, and `AchievementMerchOptionScreen` now depend on
  `travel_identity.dart`. The dependency is one-directional and pure.
- `pulse_merch_option_screen.dart` handles `MerchOptionFeaturedEntry` for consistency,
  even though that entry point does not currently resolve a `TravelIdentity`.
- `share_plus ^10.1.4` was already in pubspec; no new dependencies added.
- `path_provider` is used by `MerchShareExporter` (pre-existing dependency).

---

## ADR-156 — M106 Flag Grid Quality, Layout Engine, and Packed Row Default

**Status:** Accepted

**Context:**
The existing `GridFlagsCard` used `gridLayout()` (ADR-118) which divided the canvas into
equal-area rectangular cells. Cell width and cell height were computed independently
(`width/cols` and `gridH/rows`), so the aspect ratio of each cell rarely matched the natural
4:3 (or other) aspect ratio of a flag SVG. `FlagTileRenderer._drawImageInRect` used
`BoxFit.cover` to fill the cell, cropping the flag image on the sides or top/bottom.
The result was visually distorted or truncated flags on the back of t-shirts and card exports.
Source quality (flag-icons SVG library) was already high; the issue was purely algorithmic.

**Decisions:**

**1. `FlagGridLayoutMode` enum (3 variants):**
`packedRow` (default), `normalizedGrid`, `treemap`. Defined in `flag_grid_layout_engine.dart`.

**2. `FlagGridLayoutEngine` — pure static layout factory:**
`compute(codes, canvasSize, topOffset, bottomOffset, mode, gutter, padding)` returns
`List<FlagGridTile>`, each with a `code` and a `rect` whose aspect ratio matches the
flag's natural proportion. The computation is pure and synchronous — no canvas or
Flutter dependencies.

**3. Packed Row (default):**
Flags are distributed into `R ≈ sqrt(n × H/W)` sequential rows. For each row, the natural
height is `(W − internal gutters) / ΣAR`. All row heights are scaled by a common factor so
the total (plus inter-row gutters) fills the canvas height exactly. Each flag's width is
`AR × rowH`. Result: all rows fill canvas width; no cropping; no unused space.

**4. Normalized Grid:**
Reuses `gridLayout()` to compute col/row counts. Each flag gets an identical rectangular
cell. Rendered with `FlagTileRenderer.drawContained` (new static method, `BoxFit.contain`)
so the flag fits within its cell with letterbox space rather than being cropped.

**5. Treemap / Mosaic:**
Greedy row packing: flags are accumulated into a row until adding one more flag would
exceed 110% of canvas width (at a target row height `sqrt(W×H/ΣAR)`). Row heights then
scaled to fill canvas height. Produces rows with varying flag counts — editorial layout.

**6. Aspect ratio table:**
A `_arOverrides` const map handles notable non-4:3 flags (Switzerland 1:1, Nepal 0.64,
Qatar 2.55). All others default to 4:3. This avoids async loading at layout time.

**7. Representative tile width for SVG cache:**
`representativeTileWidth(gridSize, n) = sqrt(W×H/n)`. Used as the cache key for all
three modes, so pre-loading and rendering always agree on the key.

**8. `FilterQuality.high` everywhere:**
`FlagTileRenderer._drawImageInRect` and `drawContained` both use `FilterQuality.high`
(was `medium`).

**9. Layout selector UI:**
`_GridLayoutPicker` (new `SegmentedButton` row) added to `CardEditorScreen` for
`CardTemplateType.grid` only. Labels: Packed / Grid / Mosaic. Changing mode rebuilds
the card preview immediately; does not reset flags, orientation, or title.

**10. Default wiring:**
`GridFlagsCard.layoutMode` defaults to `FlagGridLayoutMode.packedRow`.
`CardImageRenderer.render(gridLayoutMode:)` optional param defaults to `packedRow`.
All merch rendering call sites (`MerchOptionCard`, `LocalMockupPreviewScreen`, etc.)
inherit `packedRow` automatically via the default.

**11. Quality report:**
SVG source assets (flag-icons 4×3 library) are vector and already high quality.
No new source assets are required. The visible quality improvement comes from:
(a) correct aspect ratios — no more cover-crop distortion;
(b) `FilterQuality.high` during rasterisation.

**Consequences:**
- `flag_grid_layout_engine.dart` is a new zero-dependency pure-function file.
- `flag_tile_renderer.dart` gains `drawContained()`.
- `card_templates.dart`, `card_image_renderer.dart`, `card_editor_screen.dart` extended.
- All existing call sites use Packed Row by default without any changes.
- Passport, Heart, Tour Dates, and other card types are not affected.

## ADR-157 — M107 Title & Subtitle Rules and Design Screen Editing

**Status:** Accepted

**Context:**
Generated merch shirts used robotic titles like "8 Countries · 2024" and a
legacy branding zone showing "ROAVVY  8 countries  2024". The branding zone
lacked the structured context needed for premium shirts (continent, region,
year range). Titles were not editable by users; the Design screen had no way
to change them.

**Decisions:**

**1. Non-negotiable title rules:**
- Title MUST NOT include a country count.
- Subtitle MUST begin with `Roavvy:`.
- Subtitle MUST include country count.
- Title/subtitle backgrounds remain transparent.
- Text colour adapts to shirt colour.

**2. `MerchTitleWordbank` (new file):**
Curated wordbanks of emotional travel-inspired phrases, segmented by context:
- `_solo`, `_small`, `_medium`, `_large`, `_massive` (generic by count density)
- `_continentPhrases` (keyed by continent name)
- `_regionPhrases` (keyed by sub-region key)
- `_yearPhrases`, `_tripPhrases`
Seed-based rotation: `seed % bank.length` cycles without consecutive repeats.

**3. `MerchStory.forOption()` rewrite:**
All sub-methods now use `MerchTitleWordbank` for titles (no count in title).
All subtitles use `MerchTitleWordbank.buildSubtitleLine(count, {...})` which
produces `"Roavvy: N Countries • [context]"` using `•` separator.
`seed: int = 0` added to `forOption()` for regeneration cycling.

**4. `CardTextRenderer.drawBranding()` — `subtitleLine: String?` param:**
When non-null, the structured subtitle line is rendered as a single centred text,
replacing the legacy `ROAVVY + count + date` split layout (ADR-120).
Legacy behaviour (countryCount + dateLabel + customLabel) unchanged when
`subtitleLine` is null, preserving backward compatibility.

**5. `subtitleOverride: String?` threading:**
Added to `GridFlagsCard`, `_GridPainter`, `TimelineCard`, `_TimelinePainter`,
`CardImageRenderer.render()`, and `CardImageRenderer._cardWidget()`.
Passed through from `PulseMerchOption.artworkSubtitle` via `MerchContext._addGroup()`.

**6. `PulseMerchOption.artworkSubtitle: String?` (new field):**
Stores the structured "Roavvy: N Countries • ..." line per option.
Set from `story.subtitle` in `MerchContext._buildFromRankedTemplates()`.
The `description` field reverts to the human-readable scope description
(e.g. "Your first 8 countries").

**7. `LocalMockupPreviewScreen` editable title + subtitle (ADR-157):**
- `subtitleOverride: String?` constructor param added.
- `_effectiveTitle` / `_effectiveSubtitle` state vars hold applied values.
- `TextEditingController`s for live editing.
- `_applyTextOverrides()` re-renders artwork with current title/subtitle.
- `_regenerateTitle()` cycles `MerchTitleWordbank.pickGeneric(n, ++seed)`.
- `_regenerateSubtitle()` rebuilds `buildSubtitleLine(n)`.
- `_buildTextEditRow()` helper renders labelled field + refresh icon button.
- Text editing section shown when `_effectiveTitle` or `_effectiveSubtitle` is non-null.
- Config panel height increased from 280 to 360 to accommodate fields.

**8. Colour auto-adaptation fix:**
`_loadFrontRibbonImage` isDark heuristic extended to include 'Blue'
(was missing from `tshirtColors = ['Black', 'White', 'Blue', 'Grey', 'Red']`).

**Consequences:**
- All shirts from the Achievement merch flow now show emotional, count-free titles.
- Branding zone reads "Roavvy: 8 Countries • Europe" instead of "ROAVVY  8 countries".
- Users can edit title and subtitle in the Design screen; each has a Regenerate button.
- Passport, Heart, Badge, Typography, FrontRibbon templates unaffected (no branding zone change).
- `flutter analyze` passes with zero errors.

---

## ADR-157 — M109 Trip GPS Endpoint Storage: Extending ADR-002

**Status:** Accepted

**Context:**
ADR-002 established that GPS coordinates are discarded after country/region resolution and never written to the local database. Only derived metadata (`countryCode`, `firstSeen`, `lastSeen`, and later `regionCode` via ADR-050) crosses any persistence boundary.

M109 introduces cinematic travel replay accuracy: travel arcs should originate at the real GPS location where the user's photos were taken (e.g. Sydney → Santorini) rather than at country centroids (Australia → Greece). This requires persisting the first and last GPS coordinate of each trip segment.

**Decision:**
Extend ADR-002 to permit storing exactly four nullable `REAL` columns on the `Trips` table:
- `firstLat`, `firstLng` — GPS of the chronologically first geotagged photo in the trip
- `lastLat`, `lastLng` — GPS of the chronologically last geotagged photo in the trip

These are **derived metadata**: geographic endpoints extracted from a trip segment during the scan pipeline, analogous to `regionCode` (ADR-050). They are:
- Never raw user photos or full coordinate tracks
- Not synced to Firestore (stay on-device only, like `assetId` per ADR-060)
- Nullable — missing for manual trips and for trips scanned before schema v12
- Populated once during scan; updated on re-scan (upsert semantics)

**Why this does not violate ADR-002:**
ADR-002's intent is to prevent raw GPS coordinates from being stored long-term or synced. Four endpoint coordinates per trip segment serve a single visualisation purpose (replay arc accuracy), are never exposed outside the replay feature, and never leave the device. This is the same justification used for `regionCode` — derived metadata is permitted; raw coordinate tracking is not.

**Schema:** `schemaVersion` → 12. Migration: `if (from < 12)` adds the four nullable `REAL` columns to `Trips`.

**Fallback:** When GPS endpoints are null (manual trips, pre-v12 trips, photos without GPS), the replay engine falls back to `kCountryCentroids[countryCode]`.

**Consequences:**
- `TripRecord` gains four nullable `double?` fields.
- `Trips` Drift table gains four nullable `RealColumn` columns.
- `TripRepository.upsertAll` and `_rowToRecord` updated to persist/load GPS fields.
- Scan pipeline: `resolveBatch` tracks a `List<PhotoGpsRecord>` alongside `photoDates`; a `_extractTripGps` helper maps GPS records to trips by time window after `inferTrips`.
- Existing users upgrading: GPS endpoints are null until the next full rescan. Centroid fallback ensures replay still works correctly.

## ADR-158 — AI Clue Generation: Vertex AI via @google/genai SDK (DO NOT REGRESS)

**Status:** Accepted

**Context:**
`buildCluesWithAI()` in `apps/functions/src/dailyChallenge.ts` calls Gemini to generate 5 progressive clues per UNESCO site for the daily challenge.

Two SDK options exist:

| SDK | Auth | Status |
|---|---|---|
| `@google-cloud/vertexai` | GCP service account | **Deprecated June 2025** — cannot resolve `gemini-2.0-flash` via Publisher Model endpoint on roavvy-prod; silently falls back to template clues |
| `@google/genai` + `{ apiKey }` | `GEMINI_API_KEY` secret | Works but requires a Firebase Secret Manager entry and a secret declaration on every Cloud Function |
| `@google/genai` + `{ vertexai: true, project, location }` | GCP service account | **Correct approach** — same SDK as option 2, no secret needed, uses runtime service account |

On 29 May 2026 (commit `04d42e5`) the code regressed from `@google-cloud/vertexai` to `@google/genai` + `GEMINI_API_KEY` because the old Vertex AI SDK was broken. That workaround was itself later reverted (commit `24862b6`) to use `@google/genai` with `vertexai: true`.

**Decision:**
Use `@google/genai` with `{ vertexai: true, project, location: 'us-central1' }`. The Cloud Function runtime already has the `AI Platform User` role — no additional secret is required.

```typescript
// CORRECT — do not change this
const projectId = process.env.GCLOUD_PROJECT ?? process.env.GCP_PROJECT ?? _projectId;
const ai = new GoogleGenAI({ vertexai: true, project: projectId, location: 'us-central1' });
```

```typescript
// WRONG — do not revert to this
const ai = new GoogleGenAI({ apiKey: process.env.GEMINI_API_KEY ?? '' });
```

`scheduleDailyChallenge` and `getDailyChallenge` must **not** declare `secrets: ['GEMINI_API_KEY']`.

**Why not GEMINI_API_KEY:**
- Requires manual secret creation in Firebase Secret Manager for every environment
- Secret must be declared on each Cloud Function signature — easy to miss
- API key is a credential that can leak; service account auth is scoped automatically
- Adds unnecessary operational overhead

**If Vertex AI silently fails:**
The function catches all errors and falls back to `buildClues()` (template clues). If template clues are appearing in production, check Cloud Function logs for the `buildCluesWithAI` error — fix the underlying auth/quota issue rather than switching to API key auth.

**Consequences:**
- No secrets to manage for AI clue generation
- Service account must retain the `AI Platform User` (or `Vertex AI User`) IAM role on roavvy-prod and roavvy-dev
- `@google-cloud/vertexai` must not be re-added as a dependency (deprecated)

## ADR-179 — `portrait_torn_flag`: a flag-aware recipe on the shared engine, approved in the standalone Design Lab

**Status:** Accepted

**Context:**
The distressed "torn flag" t-shirt design (portrait flag torn into ragged hanging strips) has to be developed and visually approved on macOS, without the phone, a simulator or Firebase, and then render identically in Roavvy. The first version cut every flag into 13 even strips — the anatomy of the US flag — so the Seychelles came out with stripes it does not have.

**Decision:**
1. **One engine.** The recipe is part of the shared engine: `DesignFamily.portraitTornFlag` + an optional, hashed `DesignRecipe.tornStrips` (`TornStrips`) in `packages/design_forge`, rendered by a dedicated composition stage (`TornFlagLayout`) in `packages/design_forge_render`. The macOS Design Lab and the mobile Studio both render it through `RenderService` (`packages/design_studio`); only the flag-asset resolver differs (repo disk vs app bundle, same files). No second renderer.
2. **CPU geometry.** Strips, tears, distress and ink colour are computed by `TornStripsRaster`, pure Dart on byte buffers, on a background isolate. Bit-identical on every device; the only platform-dependent input is the flag SVG raster.
3. **Cut lines come from the flag, never from the recipe.** `TornStripsRaster.lengthwiseBoundaries` finds colour boundaries running ≥ 40% of the flag's length; the flag is torn only there (US 12, Greece 8, Germany 2, Seychelles/France/Japan/Brazil 0). Bands much wider than a US stripe, and flags with no lengthwise stripes, stay whole and fray into tongues at the free end. Evenly spaced strips remain only as an explicit opt-in (`cutMode: even`).
4. **Tear lines wander, they don't erode.** Each tear line drifts to either side of its cut, so neighbouring stripes keep their true widths.
5. **Resolution-independent texture.** All lengths scale with the flag; noise adds octaves as resolution grows (finest ≈ 2 px) with contrast normalised, so a preview and the 3600×4500 print show the same design.
6. **Presets are the full recipe.** `TornFlagPreset` files (`design_studio/recipes/portrait_torn_flag/*.preset.json`) wrap the complete `DesignRecipe` and its stored `recipeId`; a mismatch on load flags an engine change that would alter an approved design. Exports carry a sidecar JSON that reproduces the PNG exactly.
7. **True-proportion artwork is a variant, not a replacement.** The bundled flags stay 4:3 (grids rely on uniform aspect). Official artwork lives in `assets/flags/svg/official/<code>.svg` (currently `us`, 1.9:1, generated to Executive Order 10834) and is selected by `TornStrips.flagVariant: 'official'`, falling back to the standard flag.
8. **Guarded by goldens.** Committed presets are golden-tested through the full pipeline (`design_forge_render/test/goldens/portrait_torn_flag/`), the pure rasteriser by an exact hash, and the mobile parity test requires Roavvy's print path to match the engine goldens pixel for pixel.

**Consequences:**
- A new flag needs no code: its stripes (or lack of them) decide how it tears.
- Changing the rasteriser on purpose means reviewing in the Lab, re-saving presets and updating goldens (`flutter test --update-goldens test/torn_flag_golden_test.dart` in `design_forge_render`).
- Shared flag fix: `us.svg` / `um.svg` drew their stars with an SVG `<marker>`, which `flutter_svg` ignores (blank canton app-wide); the stars are now explicit paths at the same positions.
- Mobile UI integration is deliberately deferred until the US design is approved.

Docs: `docs/design/portrait-torn-flag-studio.md`.

## ADR-180 — Commerce is a build capability; Remote Config can only switch it off

**Status:** Accepted (M184)

**Context:**
v1.0 ships to the App Store with no T-shirt generation or purchasing; the Studio is not good enough yet. Commerce was governed by four unrelated flags (`purchasing_enabled` + 9 per-template keys, all fail-OPEN; `studio_v2_fulfilment_enabled`; the dev-only `STUDIO_V2` define), none of which hid an entry point. App Review guideline 2.3.1 forbids features that are hidden at review and switched on afterwards.

**Decision:**
1. `commerceEnabled = kCommerceBuild && remote('commerce_enabled')`. `kCommerceBuild = bool.fromEnvironment('ROAVVY_COMMERCE')`, default **false**. The remote key defaults true and is a kill switch only.
2. Every existing commerce flag derives from it and is false when it is false.
3. Every commerce route goes through one seam, `features/commerce_entry/` (`CommerceEntry` openers + `CommerceGate` widget). An architecture test forbids importing merch/studio_v2 screens anywhere else.
4. Hide, never disable: commerce-off builds show no greyed buttons or "coming soon" placeholders.
5. Tabs are addressed by name (`AppTab`), not index, so removing the Shop tab cannot redirect notifications.
6. The server refuses too: `createMerchCart`/`getMerchPrices` check a `COMMERCE_ENABLED` functions param (default false in prod).

**Consequences:**
- Turning commerce on for users needs a new reviewed build with `ROAVVY_COMMERCE=true` **and** the server param on.
- T-shirt development continues behind the define; the code stays in the binary as dead branches (acceptable).
- CI runs the test suite in both modes.

## ADR-181 — Signature Recipes: six approved, versioned recipe packs drive the v2 T-shirt feed

**Status:** Proposed (M190)

**Context:**
v2 brings T-shirt purchasing back. The owner wants six designs that look like custom graphic design for **every** country, each developed and approved outside the app (macOS Design Lab), then shown automatically in the app: the six best first, then generated variations as the user scrolls. Today the engine can make good designs, but nothing says which ones are approved, where the safe parameter ranges are, or how a design approved for one flag behaves on the other ~200. ADR-179 (torn flag) proved the single-recipe pattern: presets hold the full recipe plus a locked `recipeId`, goldens guard them, and Lab and app share one renderer.

**Decision:**
1. **A Signature Recipe is data, not code.** `SignatureRecipe` (pure Dart, `packages/design_forge/lib/src/signature/`) holds:
   - `id`, `version`, `status` (`draft` | `approved`), `approvedAt`, `title`;
   - `base`: a `DesignRecipe` template whose country slot is filled at resolve time;
   - `envelope`: the approved variation ranges (`VariationEnvelope`: per-parameter `[min,max]` or allowed-value sets, plus which axes vary: seed, palette, texture, layout knobs). Everything outside the envelope is fixed;
   - `overrides`: a sparse per-country map of parameter deltas, each with a written `reason`. Overrides may only touch parameters, never add a flag's anatomy to the shared recipe (the ADR-179 Seychelles lesson);
   - `heroes`: per-country curated seed (optional; default seed otherwise);
   - `locks`: `{country → recipeId}` for a fixed sample of countries. A mismatch on load means the engine changed an approved design.
2. **One file per recipe, bundled.** `roavvy.signature_pack` v1 JSON at `packages/design_studio/assets/signature/<id>.pack.json`, declared as package assets. The Lab writes these files in place (it runs in the repo), so the commit of a pack **is** the approval. Remote delivery is deferred; the format carries `formatVersion` so it can be served later without changing the model.
3. **Resolution is pure and deterministic.** `SignatureResolver.hero(pack, country)` and `SignatureResolver.variation(pack, country, index)` return a `DesignRecipe`. Variation `i` samples the envelope with `DeterministicRng(hash(packId, version, country, i))`, so the same scroll position always shows the same design on every device, and a liked design is reproducible from its recipe alone (`DesignLibrary`).
4. **Quality is measured, not eyeballed alone.** `SignatureQa` (`packages/design_forge_render`) renders a recipe at preview resolution and scores hard failures (empty/near-empty artwork, artwork clipped at the print-area edge, missing asset fallback) and soft checks (ink contrast against the six stocked garment colours, minimum feature size at 300 dpi, text cap height ≥ 0.25"). A pack can only be approved when every country passes the hard checks for its hero and for a sample of variations; soft failures are listed for the owner.
5. **The app shows only approved packs.** `SignatureCatalog` (design_studio) loads bundled packs and drops `draft` ones in release builds. `SignatureFeed` (design_studio) produces the scroll order: six heroes for the chosen country, then variations interleaved round-robin across packs, deduplicated by a quantised-parameter signature and ranked by the existing `PreferenceScorer`/`DiversitySelector`. Thumbnails render on a background isolate through `RenderService`; the print file goes through the existing `production_render` path (no second renderer).
6. **Guarded by goldens and parity.** Each approved pack commits goldens for 6 sample countries (`design_forge_render/test/goldens/signature/<id>/`), and the mobile parity test renders the same recipes through the app's bundle resolver and must match.

**Consequences:**
- Adding a seventh recipe later is: draft pack in the Lab → QA → approve → commit. No app code.
- Engine changes that move an approved design fail the lock check and the goldens; the fix is to review in the Lab and re-approve (bump `version`), never to edit goldens blind.
- `portrait_torn_flag` presets (ADR-179) become the first pack's base; the preset format stays for Lab-only experiments.
- Asset coverage limits the choice of recipes: flags 272, country outlines 239, passport stamps ~196 countries, national animals 159, landmarks 1. A recipe must work from assets every country has, or declare a fallback in its pack.

## ADR-182 — Signature tees: every approved pack, sold through the one Studio V2 cart

**Status:** Accepted (2026-11-28, PRs #138, #141)

**Context:**
M200 put one Signature design (Torn Flag) on the country page, trip sheet, new-country celebration and a "My tees" screen, with a product page feeding the Studio V2 cart. There are now ten packs, and the owner asked for all of them in the purchase flow. Some packs need data beyond the country (Passport Stamp's `{{entry}}`/`{{exit}}` dates), and one pack's ink depends on the shirt colour.

**Decision:**
1. **Every bundled pack is offered for every visited country**, in `index.json` order; the first is the default design. `SignatureCatalog.load` still drops `draft` packs in release builds, so a pack reaches customers only after Lab approval. Code: `apps/mobile_flutter/lib/features/studio_v2_commerce/signature_tees/` (`teesFor`, `signatureTeesProvider`, `signatureTeeProvider((countryCode, packId))`).
2. **All surfaces go through the commerce seam.** `CommerceEntry.openSignatureTee(context, cc, {packId})`, `signatureTeeCard`, `celebrationTee`, `myTeesCard`, `openMyTees`; each widget is wrapped in `CommerceGate`, openers are no-ops when commerce is off (ADR-180). The country card shows every design in a row; the product page has a design picker, colour, size, Add to cart.
3. **One cart path.** An order is built with a headless `StudioController` and the shared `buildGarmentCartRequest`, so print files come from the same `renderPrintFiles` → `production_render` path as every Studio order. Cart title is `"<Country> · <Design>"`.
4. **The recipe stays the approved one; the shirt colour rides beside it.** Exception: a design whose ink is chosen against the shirt (`inkFollowsShirt`: garment-aware adaptive ink, or captions) gets the shirt written into `palette.garmentColour` (`teeRecipe`), because the print renderer draws on transparent and has no other way to know the shirt. Its `recipeId` then differs per shirt colour, by design.
5. **Trip tokens are never faked.** A pack using `entry`/`exit` is offered only when the traveller has a dated trip to the country, filled from the most recent one (`12 MAR 24`). The pack's sample dates never reach a shirt.
6. **Optional bundle assets are answered from the asset manifest, never by a failing load.** `official/<cc>` flag artwork exists only for the US and is probed on every torn-flag render. Throwing in an async continuation of the bundle's `SynchronousFuture` escaped as an unhandled error even when caught, so a miss is returned as an error future.

**Consequences:**
- A new pack appears in the app as soon as it is bundled and approved; no app code.
- Approved-pack locks still guard untokenised designs; shirt- or trip-dependent designs are verified by render tests (`signature_tees_render_test.dart`: every pack renders from the app bundle and produces its 1800×2400 print file through the real cart path; stamp ink is light on Black and dark on White).
- Real orders still need the production switches (`COMMERCE_ENABLED`, `studio_v2_fulfilment_enabled`); until then Add to cart stops at "Print files ready".

## ADR-183 — Shirt mockups: one shared renderer, the print baked into the fabric, ink always legible

**Status:** Accepted (2026-11-28, PRs #138, #140, #141)

**Context:**
The owner saw designs "sitting on top" of the shirt: the mockup only multiplied the photo's folds over the ink (darken-only, 40%), so the print stayed flat. The Design Lab rendered its own shirt, so the Lab and the app could disagree. Ink that depends on the shirt (Passport Stamp, I ♥ Country captions) rendered black on every colour in shirt previews, and flag-coloured captions vanished on a shirt of that colour.

**Decision:**
1. **One garment mockup for app and Lab.** Garment photos, tint, `FabricPrint`, mockup canvas/painter, placement bake, `ShirtPreview` and `StudioGarments` live in `packages/design_studio` (`garment_mockup.dart`). The app's old paths are one-line re-exports.
2. **Still previews print the design into the fabric (`FabricPrint`).** In the garment photo's own geometry: displacement along the slope of the smoothed fabric luminance (capped at 2 photo px so round designs stay round), fold light relative to the print area's mean (darker in folds, lifted on ridges), and the heather weave lighting and thinning the ink. Pure pixel maths on an isolate, cached per design + shading map + print area (~0.2 s). Used only at the default placement; the interactive placement editor keeps the live shading pass. Print files are never affected.
3. **Shirt-dependent ink is rendered against the shirt.** `ShirtPreview` passes the shirt colour as the render background whenever `inkFollowsShirt` (one shared rule in design_studio) or an automatic outline applies.
4. **Captions never vanish into the shirt.** The caption painter reads the shirt from `palette.garmentColour` (else the render background) and falls back to the legible near-white / near-black tone when the chosen ink's WCAG contrast with the shirt is below 2:1.

**Consequences:**
- A change to the mockup shows in both the Lab and the app.
- Previews read as printed garments; the baked look is a preview aid, not a print-file effect.
- Any new design with text or stamp ink must either be flag-filled or follow the shirt (`garmentAware` adaptive ink or captions); otherwise it can vanish on a matching shirt.

## ADR-184 — Signature look decisions and the WearRaster noise

**Status:** Accepted (2026-11-28, PRs #137, #139)

**Context:**
Several Signature packs were tuned with the owner this session, and one engine defect surfaced while doing so.

**Decision:**
1. **Tie-dye is a spiral.** The crumple-based Tie-Dye Flag (`effects.dyed`) read as cracked glass; it is kept but superseded by **Spiral Tie-Dye** (`effects.spiralDye`): the flag twisted into swirled arms in its own colours, white fold creases, band rings, soft ragged edge. The whole disc is cloth, so non-rectangular flags (Nepal) dye onto white cotton rather than breaking up.
2. **Spiral Tie-Dye is finished in acid wash + Beachwear** (bleach marbling over the dye; vintage grade, fade, light grain).
3. **Varsity Letters uses the Beachwear faded finish** (vintage grade 0.38, fade 0.22, grain 0.12, with envelopes). Compared on USA/JPN/GBR/BRA against acid wash (blotchy bleach on the letters), sun-faded and worn (read as speckled distress) and ink cracks (barely visible).
4. **WearRaster noise uses a fully mixed hash** (murmur3 fmix32 per input). The old single linear combine + one mix round left lattice values correlated for some seeds, giving straight-edged acid-wash patches; the bleach blotches are also domain-warped. This reshuffled the noise in every WearRaster effect (Flag Globe, Tie-Dye Flag, Spiral Tie-Dye); all were drafts, and their locks were refreshed.

**Consequences:**
- Locks of packs using WearRaster effects changed once; future engine changes that move them must go through Lab re-approval (ADR-181 §6).
- Known open items: Passport Stamp shows black boxes where trip dates sit (also in the Lab) and must be fixed before approval; Varsity's four special codes (EU, IC, PC, XX) are just under the 15% minimum span (pre-existing).

## ADR-185 — Two-country (pair) Signature packs

**Status:** Proposed (2026-11-28, M206–M214)

**Context:**
The owner wants signature T-shirts that combine two countries: split flags, a shared heart, twin hearts and a diagonal split. Signature packs (ADR-181) are single-country (`{{country}}`); locks, overrides and the QA sheet are all keyed by one country, and 272² pairs cannot be swept.

**Decision:**
1. **Arity is pack data.** The new optional pack field is `countries` (default 1). Pair packs use `{{countryA}}`/`{{countryB}}` (+Name, +3) and must not use `{{country}}`. `formatVersion` stays 1, and single-country packs are unchanged byte-for-byte.
2. **Order matters.** A is on the left/top. (a,b) and (b,a) are distinct, deterministic designs; the variation key is `id|version|a+b|i`. The UI offers a swap.
3. **Overrides stay per country** (and apply to that country's half). A rare **pair override** `"a+b"` with a reason covers clashes. Locks and heroes are keyed by pair over a fixed **sample pair set** chosen to break designs (look-alikes, emblems, canton flags on the B side, non-rectangular).
4. **Flag focus is shared engine data, not per pack.** A per-flag focus point (canton/centre/hoist, emblem box) lets any half-crop keep the recognisable part of the flag. Pair QA adds checks for seam legibility, emblem not cut, half balance, and swap sanity.
5. **One split composition.** `splitPair` (seam `straight` | `curtain` | `diagonal`, position, curve, gap) serves Curtain Split, Shared Heart and Diagonal Split. Twin Hearts uses `pairRow`. The dry-brush mask from Brush Flag (M208) is the shared edge treatment.
6. **The print path is unchanged.** A pair design is still one `DesignRecipe`, so print layout, mockups, the cart and `renderPrintFiles` need no pair awareness beyond titles.

**Consequences:**
- The Lab and app need pair pickers (M207, M213).
- More than two countries (Heart Wall) extends the same arity field to `n` later (M214, backlog).
- The app has no home country, so "home + destination" pairs need a new setting if the owner wants them.

## ADR-186 — One tee workflow (TeeFlow) on the Printful pipeline; legacy merch disabled

**Status:** Proposed (2026-11-29, M215–M226)

**Context:**
There are 12 tee/merch paths, all routed through `CommerceEntry`, that use different design systems (V1 card templates, procedural, Studio V2, signatures). The approved direction is signature packs (single, pair, list; ADR-181/185).

The Printful integration is split:
- mockups use v2 `/v2/mockup-tasks`, and orders use v1 `/orders`;
- full-front prints are composited as a 3.5" logo;
- mockup placement ignores the print layout;
- the Shopify webhook HMAC is not enforced;
- there are no order-status webhooks.

**Decision:**
1. **One flow.** `TeeFlow` (Who → Design → Make it yours → Review & buy) with one entry API, `CommerceEntry.openTee(TeeFlowArgs)`. It is pre-filled by context and filters packs by country count (1 → single, 2 → pair, n → list).
2. **Legacy disabled, not deleted.** The compile-time flag `ROAVVY_LEGACY_MERCH` defaults to off, and the code is frozen for reference. The Orders screen stays.
3. **The print path is unchanged.** A tee is always one `DesignRecipe` + `PrintLayout` → `renderPrintFiles` → `createMerchCart` → Shopify checkout → Printful order.
4. **Printful v2 everywhere, if proven.** Orders move to v2 (`placements[].layers[]`, draft → confirm) only after a dev draft-order probe shows placements survive. v1 stays as a server-flagged fallback. v2 is open beta but production-supported, and no v1 sunset is announced.
5. **The server is the source of truth for placements.** The zone → placement → print area → mockup style matrix (M215) drives print-file handling, mockup tasks and pricing. Full-front is passed through, not composited.
6. **Security before selling.** Shopify HMAC and Printful webhook signatures are enforced and fail closed.
7. **Every design is proven printable.** A CI suite renders every pack × layout × colour and checks it against Printful constraints. A live dev harness and physical samples gate release.

**Consequences:**
- Legacy screens and remote config switches become dead weight until removed in a later cleanup.
- Two-placement pricing needs a Shopify catalog change.
- The garment choice (Gildan 64000 vs Bella+Canvas 3001) is open until M215.

**Update 2026-12-15 (M215 probe → GO for v2 orders; M219 built):**
- The dev draft-order probe (`scripts/printful/v2-probe.mjs`, matrix in
  `docs/dev/printful-compatibility.md`) shows v2 keeps every placement and
  file, for tee (64000), tank (857) and micro-rib (780), front+back,
  front+mark label, mark-free and multi-item, at the same cost as v1 where v1
  accepts the order. The 2026-06-24 "v2 discards placements" result was a
  read made before Printful had processed the order (v2 is asynchronous).
- v1 **refuses** `label_inside` on both the tee and the tank ("Unsupported
  file type"); v2 accepts it (tee front + label_inside A$20.84). So every
  one-side tank order fails on v1 today; v2 fixes that.
- Decision 4 is a **go**: M219 adds v2 order creation behind the server flag
  `PRINTFUL_ORDERS_V2` (default off; v1 stays the default and the fallback).
  The v2 body is built from the same file list as v1 (same files, same
  placements, same label rule); v2 orders are always created as drafts and
  confirmed (`POST /v2/orders/{id}/confirmation`) only where v1 would
  confirm. Dev runs v2; prod stays on v1 until the owner turns it on.
- The price rule for two placements is unchanged by the API choice: Printful
  charges the same on v1 and v2 (tee back +A$8.85).
- Still open: the garment choice (the probe used the current Gildan 64000).

## ADR-187 — Dev and prod environments with approved promotion

**Status:** Proposed (2026-11-29, M227–M233)

**Context:**
Roavvy is live on the App Store, but development still points at production:
- the app is hard-wired to roavvy-prod (`firebase_options.dart`, one bundle ID `com.roavvy.prod`);
- the `.firebaserc` default is prod;
- dev and prod Functions share one secrets file, so dev can reach the real Shopify store and Printful account;
- roavvy-dev has Functions but no Firestore database, apps or extensions;
- CI only tests, and it is red.

**Decision:**
1. **Two installable apps.** Flutter flavors `dev` (`com.roavvy.dev`, "Roavvy Dev", talks to roavvy-dev) and `prod` (`com.roavvy.prod`, talks to roavvy-prod). Development and TestFlight-internal testing use dev. Real user data never leaves prod, and dev is seeded with synthetic data.
2. **Environment is explicit.** `--flavor` plus `ROAVVY_ENV` must agree, and a prod release fails fast otherwise. `.firebaserc` defaults to dev, and local prod deploys are refused without an explicit promote flag.
3. **Secrets per project** in Secret Manager. Dev uses its own Shopify dev store and Printful dev store (or prod Printful with orders forced to drafts).
4. **Backend promotion.** A merge to `main` passes required CI, then auto-deploys to dev. The `promote-prod` workflow then deploys **the same commit** to prod, with owner approval (GitHub Environment `production`), a tag, release notes and a rollback job. Remote Config promotion is a separate approved diff/import.
5. **App release.** Fastlane: dev flavor → TestFlight (Roavvy Dev, internal only); prod flavor from an `app-v*` tag → TestFlight → App Store. The backend is promoted before an app release that needs it.
6. **Deploy credentials.** CI deploys with Workload Identity Federation; no long-lived keys.

**Consequences:**
- A second App Store Connect app and bundle ID to maintain.
- Remote Config and Auth provider settings must be kept in sync by script.
- Every backend change waits for an approval click before reaching users.

## ADR-188 — Signature tee designs are content, delivered from Storage

**Status:** Accepted (2026-12-03, M243, PRs #214/#215)

**Context:**
Each tee design is a Signature pack: JSON that the Design Lab writes and the engine resolves for each country. The packs were bundled app assets, so adding or re-tuning a design needed an App Store release. The owner wants to ship designs without an app update.

**Decision:**
1. **Packs are content, not code.** They are published to Firebase Storage `signature/` (default bucket per environment) by `scripts/publish-signature-packs.sh dev|prod`:
   - prod requires `--yes`, i.e. owner approval;
   - packs upload first and `index.json` last;
   - the index is stamped with `schema` and a content-hash `rev`.
2. **The remote index is the source of truth.** It may add, remove, reorder or approve designs. Release builds still hide `draft` packs.
3. **The app falls back in layers.** It uses the last good download (app support dir), then the bundled packs. Designs never disappear when offline or on first launch.
4. **Updates are all-or-nothing.** A download replaces the cache, by an atomic folder swap, only when every listed pack decodes. Unknown fields are rejected, so a broken or half-published upload can't replace working designs.
5. **Cheap checks.** The app checks at app start, hourly, and on resume when the last check is over an hour old. Only `index.json` is fetched unless `rev` changed. The Tees tab has a manual "Check for new designs". It all runs behind the commerce seam (`CommerceEntry.keepDesignsFresh`).
6. **Versioning.** An index `schema` newer than the app supports is ignored ("update Roavvy"). Bump it only when older apps must not read the packs.
7. **Storage rules.** `signature/*` is public read and nobody can write from a client. The catch-all signed-in rule excludes `signature/`, so users can't overwrite designs. Only IAM credentials (the publish script) write. `firebase.json` now deploys `storage.rules`.

**Consequences:**
- New designs and re-tunes ship without a release. New engine recipes, art assets or pack *fields* still need an app release.
- Two copies exist, the repo (bundle) and Storage. Commit the packs after publishing so the next build's fallback stays current.
- Storage rules are now deployed from the repo, so console edits will be overwritten.
- Prod rollout (rules deploy and first publish) awaits owner approval. Until then prod uses the bundled packs.

**Amendment (2026-12-03, M244):** packs can now need a newer engine. The publish script lists `needs: {packId: level}` for packs that use a recipe section newer than level 1 (`FEATURE_LEVEL`; Flag Grid = 2). The app skips packs above its `SignaturePackStore.engineLevel` and keeps the rest, instead of rejecting the whole update. The cache keeps the raw remote index (`remote_index.json`) for change detection and a filtered `index.json`. The index `schema` remains for index-format changes only.

## ADR-189 — Tees in the prod build, gated per account by a Firestore flag

**Status:** Accepted (2026-12-03, M247)

**Context:** the owner wants every change promoted to production, with tee designs and purchasing visible only to them for now. ADR-180 kept commerce out of release builds entirely (`ROAVVY_COMMERCE` was forbidden by `build_ios_release.sh`), and all designs are still drafts, which release builds hide.

**Decision:**
- `scripts/build_ios_release.sh --commerce` compiles tees into the prod build. Without the flag the build is commerce-off, as before.
- At runtime, a commerce build also needs the Firestore flag `feature_flags/commerce`:
  - `enabled` (bool) opens tees to everyone;
  - `allowedUids` (list) opens them to those accounts while `enabled` is false;
  - `previewDrafts` (bool) also shows those listed accounts the draft designs.
  The flag is ANDed into `commerceRemoteSwitchProvider`, so it can only narrow what the build and Remote Config allow.
- **Fails closed.** A missing document, a read error, loading, or being signed out all mean no tees. The only exception is when Firebase isn't running (tests and tools), where the build decides.
- **Rules.** Any signed-in user may read `feature_flags/*`, and only the Admin SDK or console writes it. The flag therefore holds uids only, never emails.
- **Drafts.** The app now loads drafts and drops them in `signaturePacksProvider` unless `showDraftDesignsProvider` (debug builds, or an account with `previewDrafts`).
- **Account ID.** Privacy & account shows the account id with a copy button, so an account can be added to the allow-list.
- **Server.** `getMerchPrices` and `createMerchCart` check the same flag (`assertCommerceAllowed`) after `COMMERCE_ENABLED`, refusing with `permission-denied`. Prod can therefore set `COMMERCE_ENABLED=true` without opening purchasing to callers who bypass the app.

**Consequences:**
- To open tees to everyone, set `enabled: true`. No release is needed. Approve designs in the Lab first, or everyone sees only the approved ones.
- Remote Config `studio_v2_fulfilment_enabled` must be true in prod for checkout. It is safe to turn on because it is ANDed behind this flag.
- Dev also needs the document (`enabled: true`) for the dev app to keep showing tees.

## ADR-190 — One cart, one checkout, one Printful order

**Status:** Proposed (2026-12-14, M274–M282 plan)

**Context:**
- Every cart item is its own Shopify cart and checkout today.
- `shopifyOrderCreated` maps one order to one merch_config and creates a
  one-item Printful order.
- Printful bills first item + each extra item for items in one order
  (2026-12-14: AU A$10.89 + A$1.90, GB £3.53 + £1.01, NZ NZ$13.19 + NZ$2.30).
  So separate orders throw the saving away.
- Shopify splits apparel across two shipping profiles, so mixed carts pay
  twice. The Basic plan has no live carrier rates.
- The owner wants a standard cart: many items, edit and remove, Checkout or
  Continue shopping, and shipping calculated at checkout.

**Decision:**
1. **Adding to the cart prepares the design only.**
   `createMerchCart({prepareOnly: true})` writes the merch_config and the
   mockup, with no Shopify cart. The old behaviour stays for released apps.
2. **Checkout builds one fresh Shopify cart from the whole app cart.**
   - The callable is `createCartCheckout({items:[{configId, quantity}]})`.
   - One line per design carries the line attribute `_merchConfigId`, plus a
     mark-free add-on line when needed.
   - A `users/{uid}/checkoutSessions/{id}` doc is the app's watch handle.
   - It's rebuilt on every Checkout tap.
3. **One Shopify order becomes one Printful order with N items.**
   - Designs are read from line properties, with the legacy cart attribute
     still supported.
   - The new `merch_orders/{shopifyOrderId}` doc groups configs. Fulfilment
     updates fan out to every config.
   - Partial print-file failure sends the valid items and raises an alert;
     nothing is refunded automatically.
4. **Shipping is calculated at checkout by Shopify.**
   - Apparel goes into one profile.
   - Each sold country gets weight-tier rates that mirror Printful's
     first-plus-additional pricing (each apparel variant weighs 200 g as an
     item counter).
   - The rates come from Printful quotes in AUD, by
     `scripts/shopify/shipping-tiers.mjs`.
   - The app no longer shows a shipping price before checkout. It keeps
     ship-to, availability and the delivery estimate.
5. **Limits:** quantity 1–5 per design, 10 designs per cart.

**Consequences:**
- Multi-item buyers pay Printful's real combined shipping: cheaper for them,
  and no longer a loss for Roavvy on flat rates.
- The server must accept both order shapes until 1.1.x is retired, with a
  separate clean-up milestone later.
- Tier rates must be recomputed when Printful changes prices; the script
  reports the drift.
- Carrier-calculated rates (an Advanced plan or the add-on) stay an
  alternative if exact per-item weights matter later.

## ADR-191 — "My Roavvy" web stats on the marketing site

**Status:** Proposed (2026-12-15, M283–M292 plan)

**Context:**
- The owner wants users to sign in on www.roavvy.com with their app login and
  see their travel stats as dashboards: a global view plus personal stats.
  No pictures.
- www.roavvy.com is `apps/web_marketing`: React and Vite, prerendered, with
  no Firebase. `apps/web_nextjs` has an old, unused email sign-in.
- Only five collections reach Firestore:
  - `inferred_visits`, `user_added`, `user_removed`;
  - `trips` (no coordinates);
  - `unlocked_achievements`.
- XP and level, regions, heritage, the per-photo timeline and challenge stats
  are on the phone only.
- Stats rules (continents, rarity, the 54 achievements, XP levels) exist only
  in Dart.

**Decision:**
1. **A private `/me` section on the existing marketing site,** not a new app
   or `web_nextjs`.
   - A prerendered `noindex` shell, plus a Hosting rewrite for `/me/**`.
   - The Firebase JS SDK loads only there.
2. **Same Firebase Auth project and uid as the app.**
   - Apple, Google and email sign-in, with no sign-up on the web.
   - A brand-new account with no data is explained and deleted at once.
   - Anonymous app users are shown how to link an account in the app.
3. **Read-only and client-side.**
   - The browser reads the owner's collections under the existing owner-only
     rules and computes stats in TypeScript.
   - No new functions, and no web writes.
4. **No hand-copied rules.**
   - A Dart exporter generates JSON (continents, rarity, achievements, XP
     levels) from `shared_models`.
   - CI fails on stale JSON.
   - A parity test checks the TS numbers against the Dart engine on shared
     fixtures.
5. **Phone-only stats sync as one summary doc,**
   `users/{uid}/stats/summary`.
   - Counts and ids only: no names, coordinates or photo data.
   - The app writes it; the owner can read it.
   - The web shows "Update the app" until it exists.
6. **Community comparison is optional and aggregate-only.**
   - A nightly function writes `public_stats/global`: a histogram,
     percentiles and the top countries.
   - Minimum 50 users, and 10 users per published share.
7. **Dashboards are drawn from data.**
   - Tiles, bars and SVG charts.
   - An SVG world map from public-domain Natural Earth shapes, with no tiles
     or images.
   - Every chart has a table or text equivalent.

**Consequences:**
- The website stays static and fast for visitors. Only `/me` pays for
  Firebase.
- The web can't show regions, level or heritage until M290 ships in an app
  release.
- `shared_models` becomes the single source for web stats rules. Changing a
  rule in Dart means re-running the exporter.
- The stale root-level Hosting block must be removed or targeted, so a root
  deploy can't replace the site.
- Apple sign-in on the web needs the Firebase auth handler on the Services
  ID, which is an owner step.

## ADR-192 — Option-based pricing from Printful costs

**Status:** Proposed (2026-12-15, M295–M301 plan)

**Context:**
- Every garment sells for A$29.99, whatever is printed.
- Printful charges a base that includes one print area, plus each extra
  area (tee +A$8.85, tanks +A$9.25), plus a size premium from 2XL, plus 10%
  GST that Roavvy can't reclaim.
- A front-and-back tee costs A$29.37 including GST and loses about A$0.55
  per sale after card fees. A front-and-back micro-rib loses about A$8.
- Shopify is on Basic (no Plus price functions). The owner wants a
  front-and-back tee at A$49.99, prices that follow the options, and tidy
  .99 totals.

**Decision:**
1. **Rule:** work back from the margin. Minimum price = tidyUp(max((cost ×
   1.10 + A$0.30 + A$15) ÷ 0.971, (cost × 1.10 + A$0.30) ÷ 0.671)).
   - Tidy prices are …4.99 and …9.99.
   - The schedule is a simple ladder at or above it, written out in
     `pricing.json`.
   - A weekly `check-margins.mjs` run against live Printful costs fails any
     price below its minimum.
   - Phase-1 exception: one-side tee A$39.99 earns A$13.39 until M302.
2. **Schedule (AUD):**
   - tee and tank: A$39.99 one side, A$49.99 front and back;
   - micro-rib: A$49.99 / A$59.99;
   - 2XL: +A$5;
   - removing the mark: +A$5 (unchanged).
   - Front only and back only are one price.
3. **Shopify variants carry the price.**
   - Each garment product gets the option "Print: One side / Front & back",
     set by `apply-pricing.mjs`.
   - No add-on lines for print areas, and no Plus features.
4. **The server picks the variant** from the stored print files (sides),
   never from the request. So every app version is charged correctly.
   `getMerchPrices` returns the full table in the buyer's currency.
5. **The mark and the artwork don't change in phase 1.**
   - The front file never has the mark. The back file keeps it in its
     reserved box. One-side designs keep their current label.
   - Print-file parity (hash baselines) gates every pricing change.
   - Phase 2 (M302) moves the tee and rib one-side mark to the inside label.
     This needs Printful v2 orders (v1 rejects `label_inside` on Gildan
     64000) and a physical sample. The label file is reused unchanged.
6. **The app shows prices only from the table.**
   - Live price on the tee screen, with option deltas (+A$10 back, +A$5
     2XL, +A$5 no mark) and an itemised sheet.
   - The cart shows per-line prices and a notice when a price changed.
7. **GBP and NZD** are converted by Shopify Markets with .99 rounding.

**Consequences:**
- The variant count doubles (tee 50, tank 84, rib 72). Shipping weights and
  inventory settings must be copied to the new variants (M277).
- A Printful price change needs a schedule review. The weekly
  `check-margins` job flags it.
- Old apps show A$29.99 or the front-and-back price until updated, but are
  charged the correct price at checkout.

## ADR-193 — Share cards rendered on device: images and video

**Status:** Proposed (2026-12-16, M303–M310 plan)

**Context:**
- The after-scan share is a 4:5 flag grid at about 850 px wide, captured
  from an off-screen widget. It shows a count and nothing else.
- People post travel to Instagram Stories, Reels, TikTok and messaging
  apps. Those play still images and MP4 video; most don't animate GIFs.
- The app already has the globe painter, country polygons, flags, stamp
  art and an XP level label, plus a Facebook App ID.

**Decision:**
- One `ShareCardStyle.paint(canvas, size, data, format, t)` per style,
  drawn with `PictureRecorder` at full size (1080×1920 Story, 1080×1350
  post). The same code makes the still image (`t = 1`) and every video
  frame.
- Video is encoded on the phone with `AVAssetWriter` (H.264 MP4) through a
  method channel. No GIF, no ffmpeg, no server rendering.
- All rendering is on device; nothing about the person's travels is
  uploaded to share a card.
- Instagram Stories uses its documented pasteboard + URL scheme with the
  existing Facebook App ID; everything else goes through the share sheet.
- % of world uses 195, as Stats does.

**Consequences:**
- One code path per style keeps the image and video identical.
- iOS-only video for now; Android hides the button.
- A bundled display font adds about 100 KB to the app.

## ADR-194 — Flag emblems: line-art symbols with a detail layer

**Status:** Accepted, amended by ADR-196 (art is sourced from existing
assets, never generated; emblems are downloaded on demand)

**Context:**
- The owner wants the flag painted inside a national symbol (eagle, Eiffel
  Tower, Buckingham Palace) or the country outline, drawn with its interior
  detail lines, not as a flat silhouette.
- The engine can already clip a flag to a shape (`ClipStage` +
  `AssetResolver.resolveClipMask`), but masks are alpha only, and every
  symbol asset is a solid silhouette.
- Imagen is no longer available on Vertex for this account;
  `gemini-2.5-flash-image` is, and produces clean line art.

**Decision:**
- Each symbol is generated once as black line art, then split by a script
  into a **mask** (inside of the outer contour) and a **detail** layer (the
  lines), both traced to SVG, so they always line up.
- `Clip.detail` (optional) asks the clip stage to draw the detail layer in
  an ink colour over the clipped flag; `AssetResolver.resolveClipDetail`
  supplies it (default none, so nothing existing changes).
- Country detail is state/province borders and major rivers from Natural
  Earth 10m, precomputed in the same frame as the country outline.
- The feature is engine level 5; older apps skip the two new designs.

**Consequences:**
- One new optional recipe field and one resolver method; no change to
  existing designs.
- Symbol art becomes a reviewed asset set (generate → QA sheet → owner
  approval → Storage), like the signature packs.
- AI-generated art: style only, no trademarks or logos in prompts.

## ADR-196 — Emblem tees from existing art, downloaded on demand; tee-colour backdrops; looser spiral tie-dye

**Status:** Accepted (2026-12-17; shipped in 1.2.3 (32) and 1.2.4 (33))

**Context:**
- ADR-194 planned to generate symbol line art. The owner ruled that out:
  Roavvy already holds national emblem art (app silhouettes, SVG/PNG sets,
  Firestore/Storage), and images must never be generated.
- Many countries have several emblems (Seychelles: tortoise, coco de mer).
  Bundling them all would add about 11 MB to the app.
- Order screens showed every shirt on one background, so dark shirts were
  hard to see.
- Spiral Tie-Dye twisted the flag so far it was unreadable.

**Decision:**
1. **Emblem art is sourced, not made.** `scripts/build_emblem_set.py`
   collects existing SVG and PNG art into one aligned set
   (`tools/emblems/assets/<CC>/<slug>.svg`). Line art is used where it
   exists; otherwise the clip stage traces the contour from the mask.
   Empty or unusable sources are listed for review, never replaced with
   generated art.
2. **One Flag Emblem tee per emblem.** Each emblem is its own design, with
   its own pack id `flag_emblem__<slug>` (lower_snake_case, `__` separator).
   Each country's default emblem comes first.
3. **Emblems are content, downloaded on demand.** Storage holds
   `emblems/index.json` and `emblems/<CC>/<slug>.svg`, published by
   `scripts/publish-emblems.sh dev|prod [--yes]`. They are public to read,
   and clients cannot write. `EmblemStore` keeps the index and each emblem
   on disk after its first use. Only each country's default emblem is
   bundled (`assets/emblems/`, 1.5 MB) for a first, offline launch.
4. **Mockup backdrop follows the shirt colour.** `cartMockupBackdrop(colour)`:
   a light stone background behind dark shirts (black, navy, blue, red,
   dark heather) and charcoal behind light ones. It is used in the cart,
   order history and post-purchase screens, with contain fit.
5. **Spiral tie-dye is loose.** The twist is about 0.25–0.5 turns at the
   centre and fades quickly (`(1-r)^3.2`), so the flag stays readable. Fold
   creases are feathered streaks radiating outwards, and the band rings and
   arm gaps are faint (owner reference: a classic spiral tee). Amends
   ADR-184 §1.

**Consequences:**
- New emblems, and emblem swaps, ship without an app release. A new
  drawing behaviour (such as the tie-dye change) still needs one, because
  the WearRaster/engine code is in the binary.
- Pack JSON is unchanged by the tie-dye change, so recipe locks hold.
  Older apps draw the tighter spiral until they update.
- `wear_raster_test` now checks that a centred disc stays readable, instead
  of checking that it is thrown into arms.

## ADR-195 — Android on Google Play: one Flutter codebase

**Status:** Proposed (2026-12-17, M317–M324 plan)

**Context:**
- Roavvy is iOS-only; about half of phones in AU and GB run Android.
- The app is Flutter; six features use iOS-only native code (PhotoKit scan,
  thumbnails, Vision hero analysis, Image Playground, Foundation Models).

**Decision:**
- One codebase: Android uses the same `lib/`; native channels get Kotlin
  implementations with identical channel names, methods and payloads.
- Photo asset IDs on Android are the numeric MediaStore `_ID` (the id
  `photo_manager` uses), so shared Dart code resolves them on both platforms.
- Hero analysis uses on-device ML Kit (labels mapped by `LabelNormalizer`);
  AI titles and landmark images report "unavailable" on Android, so the
  existing fallbacks run.
- Sign in with Apple is hidden on Android.
- Tees stay physical goods sold through Shopify checkout (Chrome Custom
  Tab); no Play Billing.
- Distribution: Play App Signing with a separate upload key; version code =
  iOS build number; same launch countries as iOS (AU, GB, NZ).

**Consequences:**
- Shared fixes change both platforms; each release is tested on both.
- Android needs a Play photo-permission declaration (`READ_MEDIA_IMAGES`)
  because the scan reads the whole library.
- Scene labels and AI titles differ slightly from iOS.

## ADR-197 — Journey is a forward path with tiered celebrations

**Status:** Proposed (2026-12-17, M325–M344 plan)

**Context:**
- Research into Duolingo's path, celebrations and rewards
  (`docs/research/duolingo-ux-for-roavvy-journey.md`) found that the path
  draws people in because it always shows **one next step** and **reacts
  immediately** to progress.
- Roavvy's Journey has the look (M147–M154) but only looks backwards:
  - no next node, no progress shown;
  - only about 15 of 54 achievements appear;
  - no reaction to new finds.
- Duolingo's strongest published numbers come from daily-habit mechanics
  (streaks, leagues). Travel happens in episodes, and the main critique of
  Duolingo is streak anxiety and leaderboard unfairness.
- Celebration, unlock and level-up sheets are scattered across scan, Map
  and Stats. Re-scanning earns XP. The app has no production analytics.

**Decision:**
1. **One model for the path.** `JourneyModel` (pure Dart) turns trips,
   unlock rows, `XpState`, heritage visits and a local seen set into an
   ordered list of `JourneyItem`s. The screen, the reveal and the tests all
   use it.
2. **Exactly one next goal.** `NextGoalEngine` in shared_models (offline
   rules, ADR-034) ranks goals by closeness and favours goals reachable
   without a new trip.
3. **One celebration queue, two tiers.** `CelebrationQueue` is the only
   place celebrations are decided.
   - A routine event is a *beat* (under 1 s, light haptic).
   - A milestone is a full-screen *moment*: a new continent, a country
     count of 5, 10, 25, 50, 100 or 150, a level-up, or a record.
   - A scan's events merge into one sequence of at most 3 moments.
   - One tap skips everything.
   - It plays from local data before sync.
   - Commerce (ADR-094) comes last, behind the ADR-180 gates.
   - Tier rules come from Remote Config.
4. **No loss mechanics on travel.**
   - No breakable travel streaks, loss notifications or paid freezes.
   - Seasons are forgiving ("4 of the last 5 years").
   - The daily habit stays in the side quests (Heritage Challenge, World
     Leap), and their XP is capped.
5. **XP rewards discovery.**
   - Scan XP is given only when something new is found.
   - Sharing XP is given once per trip.
   - `regionCompleted` is awarded.
   - Repeatable sources are capped, and existing totals are never reduced.
6. **Records and surprises are achievement rules**, in the shared_models
   engine, so the app and the web agree.
7. **Analytics.** `firebase_analytics` sits behind `IAnalyticsLogger`.
   - Events carry no personal or location data.
   - Collection waits for consent.
   - Each phase ships behind a Remote Config flag (`journey_v2_phase1`,
     `_phase2`, `_phase3`).
8. **Celebration animations become content later** (Phase 3). They are
   downloaded and engine-levelled like the signature packs (ADR-188), using
   existing or licensed art only, never generated.

**Consequences:**
- Journey, scan and Map share one celebration path. The old sheets
  (achievement unlock, level-up, discovery) become queue presenters.
- The App Store privacy label changes for analytics, and again for
  companions in Phase 3. Both need the owner's action.
- Rules move into shared_models (next goal, records, seasons), so they are
  tested once and reusable by web stats (M283–M292).
- More motion and sound: Settings gains Celebrations Full / Calm / Off,
  and every effect respects silent mode and Reduce Motion.

## ADR-198 — One Year in Travel recap: a story you play, not a list you scroll

**Status:** Proposed (2026-12-18, M345–M354 plan)

**Context:**
- Three annual recaps exist and overlap in December and January:
  - **Year in Review** (`features/year_in_review/`): a static scrolling list
    opened from a Map banner and the 1 January notification. Its share card
    is never shown on screen, its rows can't be tapped, and it has no
    motion or haptics.
  - **Travel story** (`features/merch/travel_story_screen.dart`, M310):
    a tap-through carousel opened from Year in Review.
  - **Year in Travel** (M339, ADR-197): a 4–6 slide story with personas,
    behind `journey_v2_phase3`.
- Each one counts trips its own way (raw trips, grouped trip units,
  first-visit dates), so their numbers can disagree. Stats shows two
  "year" cards side by side, and the Stats "in Review" card can't be
  tapped.
- The notification deep link only works if the Map tab has been built
  (`getLaunchYearInReviewYear` is never called).
- Duolingo's Year in Review evidence (research report, rec. 14):
  - top 10% of users made more than half of shares until identity
    "learner styles" gave everyone something to share;
  - a share-earned badge and, in 2025, a share bonus;
  - lessons and time rose after viewing.
  Its motion rules: every animation has a beat even with sound off; don't
  bury the payoff.

**Decision:**
1. **One recap.** Year in Travel is the only annual recap. The Map banner,
   the Stats card, the Journey node and the notification all open it through
   one launcher, `openYearRecap(context, year, source)`. Year in Review and
   the travel story's recap entry are retired behind the `year_recap_v2`
   flag, then deleted after one release.
2. **One data source.** `YearInTravelData` (pure Dart) is the only place
   year numbers are computed. It gains comparison with last year,
   continent progress, a month strip, photo counts, an approximate distance,
   north/south extremes and a persona *reason*. `YearInReviewService` is
   removed; the Stats card reads `YearInTravelData`.
3. **A story player, not a page.** `RecapScript` (pure) turns the data and
   the user's choices into an ordered list of `RecapSlide`s. The
   `RecapPlayer` widget plays them:
   - auto-advance with a per-slide duration from Remote Config;
   - hold to pause, tap left/right, swipe down to close;
   - interactive slides wait for input instead of advancing.
   Beats (count-up, stamp, haptic, sound) go through the existing
   celebration mode (Full / Calm / Off) and respect Reduce Motion.
4. **Choices stay on the device.** The guess, trip of the year and chosen
   photos are stored per year in a local `RecapChoicesStore`. Photos are
   read through the existing PhotoKit bridge and leave the phone only on a
   card the user shares, and only the photos they picked.
5. **What you see is what you share.** Every slide is drawn by the same
   composable at 1080×1920 for sharing, so the share card is the slide.
6. **Everyone has something to share.** Personas cover every pattern,
   including a year with no trips. No ranking that can shame: comparisons
   are with the user's own past only. Community percentiles need a backend
   aggregate and a privacy review and are deferred (M354, owner decision).
7. **Reward the share once.** Sharing a recap earns a "{year} in Travel"
   surprise badge and +30 XP once per year (ADR-197 rule 5).
8. **Always there, refreshed in season.** From 1 December the recap is
   "your year so far"; on 1 January it becomes final ("Updated with your
   December trips"). Past years stay in a year picker all year round.
   Promotion surfaces (banner, notification, Journey node) only show in
   December and January.
9. **Measured.** Consent-gated events (no places, no photos): open (with
   source), slide view, complete, share, guess bucket. Experiments via the
   M343 service.

**Consequences:**
- Removes about 1,300 lines of overlapping recap code once the flag is
  retired; numbers agree everywhere.
- The recap depends on Journey v2 (Year in Travel lives on
  `feat/journey-v2`), so it ships with or after Journey Phase 3.
- New Remote Config keys: `year_recap_v2`, `recap_slide_ms`,
  `exp_recap_guess`.
- Distance is an estimate from trip start/end points; it is always labelled
  "at least" and never shown when a year has fewer than two located trips.
- No change to the App Store privacy label beyond ADR-197's analytics.

## ADR-199 — App-wide UX v3: value first, forgiving habits, one ladder, one notification policy

**Status:** Proposed (2026-12-18, M355–M370 plan)

**Context:**
- A Duolingo-lens review of everything outside Journey and the recap
  (`docs/research/roavvy-app-ux-review.md`) found:
  - **First run:** sign-in before any value (`app.dart:47`); no personal
    question; the iOS photo prompt has no explainer; the scan blocks the app
    although onboarding says it doesn't; the result panel has four
    near-equal buttons and hides the celebration behind "See highlights".
  - **Habit:** the Heritage streak counts *solved* days (a failed day breaks
    it), has no freeze, no XP and no real reminder; a UTC/local-date
    mismatch can zero it; Play opens straight into World Leap.
  - **Progress:** four status ladders (XP levels, Stats persona, "Top X%",
    target-based rarity); achievements are the 11th section of Stats and the
    standalone screen is unreachable; Stats plays a sound on every open.
  - **Structure:** settings live in a Map overflow menu; up to four Map
    banners at once (two collide); six notification types with no
    per-type settings, no daily cap and some guilt copy.
  - **Commerce:** a tee button on the scan result and "Wear it" straight
    after the celebration.
- Duolingo evidence: value before sign-up; "one lesson counts" (+3.3% day-14
  retention); forgiving streaks; achievements redesigned because they were
  "hard to find, harder to celebrate"; few clear tabs; cooperative social
  over leagues; critiques of streak anxiety.

**Decision:**
1. **Anonymous first.** New users start with an anonymous Firebase account;
   sign-in is offered as **"Save your map"** after the first result and from
   the You tab. Commerce checkout still requires a linked account.
2. **One status ladder.** XP levels (`xp_event.dart`) are the only everyday
   status. Personas live only in the annual recap (ADR-198). The Stats
   persona ladder, "Top X%" (unless backed by real aggregates, ADR-198 rule 6)
   and target-based rarity are removed. One level table (names, emoji,
   thresholds) in shared code.
3. **Played days count.** A habit day counts when the user plays, whatever
   the result. One **earned** streak freeze per 7 played days (max 2 held),
   never sold. All streak dates are **local calendar dates**. Reminders only
   when today is unplayed, opt-in, kind copy.
4. **Daily quests are a rule set, not a game.** A pure `QuestEngine` picks
   3 daily quests from a catalogue that points into the travel features
   (play the challenge, open a memory, add dates to a trip, share a card).
   Quest XP sits inside the existing side-quest cap (ADR-197 rule 5). A
   monthly badge for 10 quest days. No loss copy.
5. **One banner slot per screen.** A `BannerSlot` service decides the single
   banner a screen shows, by priority (Map: scan nudge > memory > challenge
   > recap). Celebrations stay in the `CelebrationQueue` (ADR-197).
6. **One notification policy.** `NotificationPolicy` owns every local
   notification: per-type user preferences (memories, challenge, recap, scan
   nudge, shop), quiet hours, **at most one per day** (priority order),
   never while the app is in the foreground, and deep links to the exact
   target. Existing schedulers call the policy instead of the plugin.
7. **Four tabs plus Tees.** Map, Journey, Play, **You** (+ Tees when commerce
   is on, ADR-180). You = profile header (level, badges, records), stats,
   settings and account. Badges get their own screen reachable from You,
   Journey milestones and celebrations.
8. **Merch after memories.** No commerce on the scan result. "Wear it" moves
   to the next app open or the trip/memory sheets, still behind ADR-180 gates
   and the 7-day mute.
9. **Flags and measurement.** Each phase ships behind Remote Config flags
   (`ux_v3_first_run`, `ux_v3_habit`, `ux_v3_progress`, `ux_v3_structure`;
   dev on, prod off). Events through `IAnalyticsLogger`, consent-gated.

**Consequences:**
- Auth routing, the shell, Stats and every notification scheduler change;
  most work is re-wiring, not new screens.
- Anonymous accounts grow; account-linking and the existing account-wipe
  rules (v1.0 build 14 fix) must be re-tested.
- Existing streaks are recomputed under the new rule (never reduced).
- Some unreachable code (old achievements screen, legacy scan views) is
  either reused (pre-permission, badges) or deleted in M370, owner-approved.
- App Store: no new data types; privacy label unchanged beyond ADR-197.

## ADR-200 — Heritage Daily v2: id matching, stars, a passport and checked clues

**Status:** Proposed (2026-12-19, M371–M378 plan)

**Context:**
- Review `docs/research/heritage-daily-ux-review.md` (on `feat/ux-v3`, after
  M355/M359/M361) found:
  - **Correctness:** a guess counts if its name is *contained* in the answer
    (8 false-correct pairs, e.g. "Anjar" → Kilimanjaro); the region filter is
    pre-set to the answer's region; reveals count as wrong guesses; the image
    share card shows the answer; unknown guesses read "0 km"; puzzle number
    uses UTC; sites run in siteId order (neighbours back to back).
  - **Experience:** no first-run teaching; a reveal costs a guess; every solve
    gets the same confetti; no score beyond solved/failed; nothing
    accumulates; "Criterion i" instead of plain language; no countdown or
    archive; no Semantics.
  - **Content:** Gemini writes clues with no checks; the fallback reveals the
    country at clue 3; no difficulty data.
- Duolingo patterns: teach by doing; forgiving "almost right"; lesson-complete
  shows how well you did; celebration size matches the achievement; progress
  accumulates; practice that doesn't touch the streak.

**Decision:**
1. **Match by site id.** The autocomplete pick carries the site id; a guess is
   correct only when ids match. Name matching survives only through an
   explicit alias table (shared, versioned).
2. **Hot/cold only for located guesses.** Same country = partial credit
   ("Right country!"), shown with a chip, not counted as solved.
3. **Reveals are free and scored.** Revealing a clue no longer uses a guess.
   Guesses and reveals are stored separately.
4. **Stars.** A pure `HeritageScore` (shared_models): 3 stars = solved with
   ≤ 2 clues seen, 2 = ≤ 4, 1 = 5, 0 = not solved. Stars drive the
   celebration tier (ADR-197: beat for 1–2, moment for 3), the share grid,
   stats and badges. Streak rules stay ADR-199 (played days count).
5. **Heritage Passport.** Every site met (solved or revealed) is a passport
   stamp (local + synced with the user's challenge rows). A stamp links to the
   user's trips when the site's country was visited or a trip GPS point is
   within 50 km ("You've been here!"); otherwise it can be added to a
   **wishlist** that the NextGoalEngine may use.
6. **Schedule and clues are checked on the server.** Daily site = seeded
   shuffle of the pool with rotation rules (no same country within 14 days,
   no same region on consecutive days). Each site gets a `difficulty` (1–5)
   from an offline popularity score; the week runs easier → harder with a
   Sunday "showcase". Generated clues pass automatic checks (no country,
   capital or site-name tokens in clues 1–3; ≤ 140 chars; type in the known
   set) before publishing, else regenerate, else a checked fallback that
   hides the country until clue 4. Server changes deploy to dev first; prod
   needs owner approval.
7. **Spoiler-free sharing.** Share cards show stars, grid and streak; the
   answer only appears in an optional "reveal" line after the day ends.
8. **One name:** "Heritage Daily". Flag `heritage_v2` (dev on, prod off) for
   M372–M377; M371 fixes ship without a flag (server part behind dev deploy).

**Consequences:**
- Shared models gain `HeritageScore`, alias table, passport stamp model.
- `whs_sites.json` gains `difficulty` and `aliases`; a one-off script builds
  them from public data (no generated images).
- Firestore `daily_challenge/{date}` gains `difficulty`, `clueAudit`; user
  challenge rows gain `reveals`, `stars`.
- Stats meaning changes (stars); existing history is converted where possible
  (solved rows → stars from clues used) and never lowers a streak.
