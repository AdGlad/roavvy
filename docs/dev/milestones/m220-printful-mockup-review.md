# M220 — Real Printful mockups in Review

**Phase:** Roavvy Tee v3 (M215–M226, ADR-186, `docs/product/tee-workflow-v3.md`)
**Depends on:** M217, M218
**Parallel:** Wave 3
**Status:** Todo
**Size:** S–M

---

## Scope

- Review step: submit the mockup task as soon as the design is final, show the local `TeeSidesPreview` instantly, cross-fade to the Printful photo(s) when `mockupStatus=ready` (front / back / both styles). Timeout → keep local, with no error to the user.
- Mockup cached per (recipeId, layout, colour), so revisiting doesn't re-request. Respect Printful rate limits (120/min) with server-side de-duplication.

## Definition of done

- [ ] Mockup shown within the Review step on dev for single, pair and list designs; offline/timeout falls back cleanly.
