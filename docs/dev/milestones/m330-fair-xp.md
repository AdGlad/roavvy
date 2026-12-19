# M330: Fair XP

Part of [M325–M344](m325-m344-plan.md). ADR-197. Phase 1. Area: `apps/mobile_flutter` unless noted.

## Scope (XP award table in `xp_event.dart` / `XpNotifier`)
- **Scan:** +25 only when the scan finds at least one new trip or country;
  otherwise 0, and the scan summary says "Up to date". This ends the
  re-scan farming.
- **Share:** +30 once per trip or card shared from Journey (trip sheet or
  Journey share). The Map share stays +30, capped at once per day.
- **`regionCompleted`:** awarded (+100) when a region achievement unlocks,
  for example the Mediterranean.
- **Records** (M335) and **side quests** (M336) get XP values reserved in
  the table, but they are not awarded yet.
- Every award is logged with its source, for analytics and for checking
  existing balances.
- Existing XP totals are never reduced (no clawback).

## Acceptance
- Unit tests for each rule: a repeated scan gives 0; the second share of
  the same trip gives 0; the region bonus fires once.
- Level thresholds are unchanged; the Map XP bar still matches.
