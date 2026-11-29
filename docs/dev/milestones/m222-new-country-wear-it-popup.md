# M222 — "Wear it" popup when a new country is found

**Phase:** Roavvy Tee v3 (M215–M226, ADR-186, `docs/product/tee-workflow-v3.md`)
**Depends on:** M217
**Parallel:** Wave 2 (parallel with M218, M223, M224)
**Status:** Todo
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
