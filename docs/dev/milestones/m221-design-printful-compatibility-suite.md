# M221 — Every design works with Printful (automated suite)

**Phase:** Roavvy Tee v3 (M215–M226, ADR-186, `docs/product/tee-workflow-v3.md`)
**Depends on:** M218
**Parallel:** Wave 3 (parallel with M219, M220)
**Status:** Todo
**Size:** M

---

## Scope

- **Offline suite** (CI): for every pack × hero/first 3 variations × layout preset × orderable colour, render the production print file and check:
  - canvas 1800×2400, 150 DPI metadata, transparent background, art inside the zone's print area;
  - min line width ≥ 1/16″ (DTG), no near-invisible ink on that garment colour (reuse the ADR-183 contrast rules), max ink coverage (DTG white underbase cost), file size under the Printful limit.
- **Live harness** (manual, dev store): `printful_probe.ts --all-packs` submits one mockup task + one draft order (`confirm=false`) per pack and layout family, collects the mockups into a contact sheet for the owner, then deletes the drafts.
- **Owner gate:** order one physical sample per design family (flag, split, hearts, wall, stamp, typographic) before release.

## Definition of done

- [ ] The suite runs in CI with zero fails; the live harness sheet is reviewed by the owner; samples ordered.
