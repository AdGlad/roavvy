# M216 — Disable the legacy tee/merch flows

**Phase:** Roavvy Tee v3 (M215–M226, ADR-186, `docs/product/tee-workflow-v3.md`)
**Depends on:** none
**Parallel:** Wave 1 (parallel with M215, M217)
**Status:** Todo
**Size:** M

---

## Scope

Switch off the 11 old paths **without deleting code** (kept for reference).
- New compile-time flag `kLegacyMerch = bool.fromEnvironment('ROAVVY_LEGACY_MERCH')`, default **false**, in `core/commerce/commerce_flag.dart`.
- `CommerceEntry`:
  - `openAchievementMerch`, `openPulseMerch`, `openCountryMerch`, `openCardPrint` and `studio()` become no-ops/hidden unless `kLegacyMerch`;
  - `shopTab()` keeps returning the V1 hub only under the flag (M224 replaces it);
  - the Travel Story shirt page hides;
  - the globe-replay "Create T-shirt" stub is removed from the UI;
  - **Orders stay** (past orders must stay viewable; reorder of legacy configs is hidden).
- Remove the legacy CTAs at their call sites behind the flag: trip sheet "Design a shirt", achievement sheet, scan-summary poster, cards print, stats merch moments/hero, memory reveal, achievement gallery chips. Leave the M200/M213 signature entries for M223 to repoint.
- Remote Config `purchasing_enabled_*` stays but is unused.
- Extend `commerce_boundary_test.dart`: no reachable legacy screen with the flag off (a widget test walks each entry).
- Mark the legacy folders with a README: "frozen, reference only".

## Definition of done

- [ ] Both commerce modes green; with commerce on and the flag off, no legacy screen is reachable (test); `ROAVVY_LEGACY_MERCH=true` restores the old behaviour.
