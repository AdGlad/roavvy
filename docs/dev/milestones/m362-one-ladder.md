# M362: One status ladder

Part of [M355–M370](m355-m370-plan.md). ADR-199. Phase 3. Area: `apps/mobile_flutter`, `packages/shared_models`. Flag `ux_v3_progress`.

## Architecture
- `LevelTable` (shared): level names, emoji, thresholds, colours; used by
  the Map level chip, Journey header, level-up moment and share cards.
- Remove from everyday UI: the Stats persona ladder
  (`travel_progress_hero.dart:62`), "Top X%" (`:73`, unless backed by real
  aggregates), target-based rarity (`achievement_gallery.dart:329`).
  Personas remain only in the annual recap.
- Level-up is detected wherever XP is awarded (share, quests), not only
  after a scan, and goes through the celebration queue.

## Acceptance
- One level table; no screen shows a second ladder; level-up from a share
  celebrates immediately.
