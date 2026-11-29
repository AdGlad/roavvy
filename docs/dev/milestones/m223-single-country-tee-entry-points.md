# M223 — Tee entry points across the app

**Phase:** Roavvy Tee v3 (M215–M226, ADR-186, `docs/product/tee-workflow-v3.md`)
**Depends on:** M217, M216
**Parallel:** Wave 2 (parallel with M222, M224)
**Status:** Todo
**Size:** M

---

## Scope

Point every surface at TeeFlow (pre-filled):
- country profile hero card;
- map tap → visited country sheet row;
- trip detail (One, or Two for a multi-country journey);
- achievement unlock for country milestones (My countries → Heart Wall);
- stats countries list "All my countries on a tee";
- Year in Review / Travel Story last page "Wear your year";
- the memory reveal "Print on a tee" (One, that memory's country).

Replace the M200/M213 `signatureTeeCard`, `tripPairTeeCard` and `PairTeesCard` with TeeFlow launchers. Consistent component: `TeeEntryCard` (hero thumbnail on shirt, one line, chevron); a compact row variant for sheets.

## Definition of done

- [ ] Each entry opens TeeFlow with the right pre-fill (widget tests); hidden when commerce is off.
