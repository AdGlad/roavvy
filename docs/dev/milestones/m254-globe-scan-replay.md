# M254 — Scan animation and travel replay on the home globe

Owner goal (2026-12-08). Branch `feat/m254-globe-scan-replay`
(worktree `~/git/roavvy-m254`).

Improve the scan animation and travel replay on the existing home globe: a
journey that is easy to follow, a satisfying final reveal, and quick access to
sharing a travel card or starting a personalised T-shirt.

Reuse the existing globe, card renderer and Studio entry points. Keep photo
detection, data storage, artwork confirmation, the Printful mockup and
checkout intact. Video export is out of scope.

## 1. Easy to follow

- Journey stats stay visible through the scan, with counts updating as
  results arrive (real PhotoKit progress where available). Show clearly when
  photo processing has finished but the globe presentation hasn't.
- Camera, flight paths, country highlights and the year label move together:
  eased camera moves and a short hold on meaningful arrivals. Less spinning
  and zooming, no overlapping labels, no back-to-back effects.
- National-colour celebrations get room to land; on long histories, closely
  spaced ones are grouped or shortened.
- Replay tells the story chronologically on the same globe, with responsive
  controls (reuse the current ones). Skip, finish, cancel and app
  background/resume leave a coherent state. Skipping the presentation never
  interrupts photo processing or loses results.

## 2. A clear ending

- After the last arrival the globe settles, flight paths fade, and visited
  countries stay highlighted with the existing flags.
- First successful full scan: a compact, dismissible result panel over the
  globe ("18 countries in your camera roll"). Primary action "Share my travel
  map", secondary "Make my travel shirt".
- Share opens a ready-made travel card preview (an existing renderer and a
  phone-friendly layout) and the native share sheet. Studio opens with the
  detected countries preselected and an existing design preview where
  supported.
- Later scans lead with the change ("2 new countries found · 18 total"). An
  unchanged scan gets brief feedback. Zero results, limited photo access and
  scan failure each get their own message.
- Replay gets the same finale and sharing. Scan-specific wording and the
  first-scan panel are tied to the actual scan context.

## 3. Device performance

- Profile first: check whether scan updates, route drawing, camera animation
  or celebrations cause broad rebuilds or slow frames.
- Coalesce rapid progress updates without losing accurate counts. Reuse route
  geometry, bound queued visual work, release animation resources at the end
  of the session, and respect reduced motion (app and iOS).
- Verify: first scan, incremental scan, zero results, a long replay, fast
  repeated taps, skip during an active scan, background/resume, and that both
  result actions get the right country list. Run the relevant tests and
  profile on a physical iPhone where possible; report device checks still
  pending.

## Done when

The globe tells a readable travel story, the final count has a clear moment
on screen, and both the share and Studio actions open with the traveller's
results ready to use.

## Implementation (stage 1, 2026-12-08)

Traced first (see the code map in the PR). Changes:

- **Skip never loses results.** The scan's controls (Skip, Stop, mute) are
  drawn by the scan's own route, the one above the overlay that receives
  taps. Before, the overlay's Cancel/✕/mute sat under that route and could
  not be tapped.
  - Skip: `GlobeOverlayNotifier.skipPresentation` makes
    `LiveScanReplayController.skipToEnd` land every arrival found so far
    without animation, and later ones too (a loop, not recursion). Photo
    processing is untouched; a compact progress panel shows until it
    finishes.
  - Stop: keeps everything found but no longer advances `lastScanAt`, so the
    next incremental scan checks the photos it never reached. Before, a
    cancelled scan saved `lastScanAt`.
- **Easier to follow.**
  - Journey stats (`ScanStatsStrip`) stay under the title all scan long.
    Updates are coalesced to one write per 150 ms and the final values always
    land. When photos are done but the globe is still presenting, the strip
    says so.
  - Pacing reacts to the backlog. With up to 6 arrivals waiting, a first
    visit holds (600 ms base). With more waiting, holds, celebrations and
    year banners are halved.
  - The live presentation runs at 2× (was 3×).
  - Replay gets a Skip, and long histories (>40 legs) get shorter
    celebrations.
  - The queue badge was fixed: its counter was never incremented.
- **A clear ending.**
  - After the last arrival the finale plays: the globe stays bright (it was
    dimmed to 15%), the flight paths fade (`trailOpacity`), and the flag row
    stays.
  - Then a `JourneyResultPanel` appears, with copy for each case: first scan
    ("18 countries in your camera roll"), new ("2 new countries found · 18
    total"), unchanged (auto-dismisses after 4 s), zero results, limited
    access (with "Allow all photos"), stopped early, failure, and replay.
  - Panel actions:
    - **Share my travel map** opens a 4:5 flag-grid card from
      `CardImageRenderer` and shares it through the native sheet.
    - **Make my travel shirt** opens the Wear-it sheet with the detected (or
      new) countries, and only shows when commerce is on.
    - **See highlights** opens the existing summary, keeping achievements and
      celebrations.
  - The legacy full-screen scan keeps its old hand-off.
- **Performance.**
  - The idle globe spin no longer rebuilds under the overlay.
  - Live legs and the painter script are rebuilt per leg, not per frame.
  - Arc geometry is cached per leg, rotation terms are computed once per
    paint, and the trail is capped at 80 legs.
  - The arc marker height bug was fixed (sin applied twice).
- **Reduced motion.** `MediaQuery.disableAnimations` or iOS Reduce Motion:
  no flag pop-and-fly or confetti, no idle spin, a shorter finale.

Tests: `test/features/globe_replay/m254_journey_test.dart` (13),
`test/features/scan/m254_home_globe_scan_test.dart` (4). The related suites
pass (407).

## Pending device checks

The work was not profiled on a physical iPhone in this session. Still to do
on device (TestFlight or a profile build):

- frame timings during a long scan and a long replay
- background and resume mid-scan
- fast repeated taps on Skip, Stop and close
- the share sheet and the Wear-it sheet from the panel

## Performance pass (M258, 2026-12-08)

Owner on build 20: "jarring, often freezes a little, refresh rate not good,
speed it up a little". Measured and fixed:

- **Globe outlines.** The globe drew the full lookup geodata: 4,256
  polygons, 546,762 vertices, re-projected every frame. Drawing now uses a
  Douglas–Peucker copy at 0.08° (about 38k vertices; `globe_simplify.dart`).
  Tiny islands fall back to finer detail and never vanish. Lookup keeps the
  full geometry.
- **Draw calls.** Two draw calls per visible country (about 6,000 a frame)
  became one fill and one stroke path per colour pair, about a dozen.
  Countries don't overlap. Benchmark, one globe frame recorded
  (430×900, scale 1.7, test mode): **26 ms → 3.5 ms**, inside the 8.3 ms
  budget for 120 Hz.
- **Per-batch freezes.** The resolver isolate got the whole known-asset-id
  set with every 50-photo batch, copied on the UI thread. It now gets it once
  per scan.
- **Heat-map copy.** The home-globe scan no longer copies every photo
  location every batch; only the legacy in-screen globe used it.
- **Overlay rebuilds.** The overlay's UI rebuilds only when its content
  changes (phase, leg, flags, banner, queue), not on every camera tick, and
  the highlight map is cached per leg and phase.
- **Speed.** The live presentation runs at 2.6× (was 2×).
