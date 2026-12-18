# M352: Measurement and experiments

Part of [M345–M354](m345-m354-plan.md). ADR-198. Phase C. Area: `apps/mobile_flutter`, analytics.

## Architecture
- Consent-gated events through `IAnalyticsLogger` (no places, no photos,
  no counts beyond buckets):
  - `recap_open` (source, year_offset, so_far);
  - `recap_slide_view` (index, kind, ms_viewed, skipped);
  - `recap_complete`;
  - `recap_share` (kind, persona);
  - `recap_guess` (delta bucket: exact, under, over).
- Experiments via the M343 service: `exp_recap_guess` (on/off) and
  `recap_slide_ms` (4 s vs 6 s).
- Add the funnel and success measures to
  `docs/research/journey-experiments.md`.

## Acceptance
- Unit tests for event payloads (no PII; enums only).
- Events off until consent.
