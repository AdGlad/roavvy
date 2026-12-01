# M216 — Disable the legacy tee/merch flows

**Phase:** Roavvy Tee v3 (M215–M226, ADR-186, `docs/product/tee-workflow-v3.md`)
**Depends on:** none
**Parallel:** Wave 1 (parallel with M215, M217)
**Status:** In review (PR pending)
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

## As built (2026-12-01)

- **Flag:** `kLegacyMerch` (`ROAVVY_LEGACY_MERCH`, default off), `legacyMerchBuildProvider` and `legacyMerchEnabledProvider` (commerce AND flag) in `core/commerce/commerce_flag.dart`.
- **Seam (`CommerceEntry`):**
  - `openAchievementMerch`, `openPulseMerch`, `openCountryMerch` and `openCardPrint` go through `_pushLegacy`, so they're no-ops without the flag.
  - New `isLegacyAvailable(ref)`, `LegacyMerchGate` and `openCart`.
  - `openOrders` is unchanged: past orders stay viewable.
- **Commerce tab:** with the flag off, `shopTab()` is **"Tees"**: `MyTeesScreen` (titled "Tees", with the two-country row on top) plus a cart button in the app bar. The shell labels it "Tees" with a shirt icon. The V1 "Shop" hub comes back only with the flag. M224 still replaces this tab.
- **Hidden call sites (flag off):**
  - trip sheet: "Design a shirt" and "Design your achievement shirt";
  - achievement unlock sheet: merch button;
  - scan summary: poster CTA;
  - Stats: Merch Moments section, travel-progress hero "Create your travel tee", next-achievements "Unlocks …" label, achievement gallery merch chip;
  - memory reveal: pulse merch;
  - card editor and generator: Print;
  - globe replay: "Create T-shirt";
  - Travel Story: shirt page;
  - scan: exclusive-design unlock announcements.
- **Still shown:** the Signature entries: Stats "My tees" card, country page tee card, trip-sheet single and pair tee cards, and the new-country celebration tee strip.
- **Not changed:** `CommerceEntry.studio()`. It's only the dev `STUDIO_V2` boot entrypoint, never an in-app route.
- **Tests:**
  - `commerce_boundary_test.dart` has a new rule: any file calling a legacy opener must check the legacy gate.
  - New `test/features/commerce_entry/legacy_merch_gate_test.dart` covers the provider truth table, the gate, the legacy openers being no-ops with the flag off, and the Tees tab.
  - Existing legacy-CTA tests override `legacyMerchBuildProvider` to true.
- **READMEs:** `features/merch/README.md` and `features/studio_v2/README.md` mark the folders frozen and list what's still live (cart, orders, pricing, `studio_v2/commerce`).
