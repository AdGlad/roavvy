# M222 — "Wear it" popup when a new country is found

**Phase:** Roavvy Tee v3 (M215–M226, ADR-186, `docs/product/tee-workflow-v3.md`)
**Depends on:** M217
**Parallel:** Wave 2 (parallel with M218, M223, M224)
**Status:** Built (awaiting review)
**Size:** S–M

---

## Scope

- After `DiscoveryOverlay` / `CountryCelebrationCarousel` (`scan_summary_screen.dart` `_pushDiscoveryOverlays`): a bottom sheet showing the new country's hero tee on the shirt, with **Make my tee** (→ TeeFlow One, step 2) and **Not now**.
- 2 new countries → the sheet offers the pair (Two). 3+ → "One tee with all N" (My countries) or "Pick one".
- **Guard rails:**
  - one sheet per scan;
  - not on the first-ever import (shows one summary card instead);
  - "Not now" mutes for 7 days;
  - a Settings toggle "Tee suggestions";
  - commerce enabled + an approved pack fits.
- Replace the existing `celebrationTee` inline card with this. Analytics events: shown / opened / dismissed / purchased.

## Definition of done

- [ ] Tests for every rule (single, two, many, first import, mute, toggle, commerce off).

## As built (2026-12-02, PR — see issue #169)

**Status:** Built, awaiting review. M217 (TeeFlow) does not exist yet, so "Make my tee" routes to the existing Signature tee page; the routing is one function (`CommerceEntry.openWearIt`) for M217 to repoint.

- **Model** — `features/studio_v2_commerce/signature_tees/wear_it.dart`:
  - `wearItOfferFor` (pure): 1 new country with a tee → `WearItSingle`; exactly 2 with a two-country design → `WearItPair` (scan order, first on the left); 2 without one → the first's single; 3+ → `WearItMany` over those with a tee ("Pick one"). "One tee with all N" waits for a many-country pack to get an app entry (M217).
  - `decideWearIt` (pure) guard rails: commerce off, "Tee suggestions" off, first-ever import, muted, no design fits → no sheet.
  - `WearItStore` (SharedPreferences): `wear_it.suggestions_on` (default on), `wear_it.muted_until_ms` ("Not now" → 7 days). A swipe-away does not mute.
  - Analytics: `wear_it_shown` / `wear_it_opened` / `wear_it_dismissed` (`via: not_now|swipe`) through `wearItLoggerProvider` (debugPrint today: the app has no analytics backend). `purchased` is not logged: the cart has no hook back to the sheet; add it with M217/M219.
- **Sheet** — `wear_it_sheet.dart`: warm gradient sheet; eyebrow ("NEW COUNTRY" / "TWO NEW COUNTRIES" / "N NEW COUNTRIES"), headline "Wear Japan" / "Wear Greece & Italy", subtitle "Roavvy: …" plus "from $price" once loaded; the hero design on the shirt (`SignatureTeeArt` — the shared render + garment mockup) large, scaling/fading in; country chips to pick from for 3+; gradient **Make my tee** and **Not now**.
- **Flow** — `ScanSummaryScreen._pushDiscoveryOverlays` calls `CommerceEntry.maybeShowWearIt` once, after the DiscoveryOverlay / CountryCelebrationCarousel and before the memory tray; it awaits the tee page so the scan flow continues when the traveller comes back. Failures are swallowed (never blocks the scan). `ScanScreen` passes `isFirstImport: preScanCodes.isEmpty`.
- **First import:** the sheet is simply skipped; the spec's "summary card instead" is not built.
- **Replaced:** the inline `CelebrationTee` strip on the DiscoveryOverlay and the carousel (and `CommerceEntry.celebrationTee`) is gone.
- **Settings:** Privacy & account → Orders → **Tee suggestions** switch (commerce only). Debug, non-prod builds: About → **Preview 'Wear it' sheet** (tap: newest visited country, hold: newest two → pair sheet; JP / JP+KR when nothing is visited).
- **Tests:** `test/features/studio_v2_commerce/wear_it_test.dart` — offer rules (single, pair, pair fallback, many, none), every guard rail, the sheet end-to-end (single/pair/many → `SignatureTeeScreen` with the right country/pair; Not now mutes and the next scan is silent; swipe doesn't mute; toggle off; first import; commerce off; no design), the Settings switch, and that the celebrations no longer carry the strip.
