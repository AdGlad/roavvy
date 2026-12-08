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
