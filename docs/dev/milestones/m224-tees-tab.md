# M224 — Tees tab (replaces the Shop tab)

**Phase:** Roavvy Tee v3 (M215–M226, ADR-186, `docs/product/tee-workflow-v3.md`)
**Depends on:** M216, M217
**Parallel:** Wave 2 (parallel with M222, M223)
**Status:** Todo
**Size:** S–M

---

## Scope

- The Shop tab (V1 hub) is replaced by **Tees**:
  - "Make a tee" (opens TeeFlow);
  - **My tees** (saved designs from M217, re-open to edit or reorder);
  - **Suggestions** (latest country, best pair, all my countries);
  - **Orders** (with M219 status);
  - the cart badge.
- The tab is visible only when commerce is enabled (as today).

## Definition of done

- [ ] Tab tests; legacy hub reachable only with `ROAVVY_LEGACY_MERCH`.
