# M217 — TeeFlow: one country / two / many → design → customise → review

**Phase:** Roavvy Tee v3 (M215–M226, ADR-186, `docs/product/tee-workflow-v3.md`)
**Depends on:** M206–M214 (merged)
**Parallel:** Wave 1 (parallel with M215, M216)
**Status:** Todo
**Size:** L

---

## Scope

The new flow in `lib/features/tee/` (new folder, behind `CommerceGate`). It replaces `SignatureTeeScreen`, `PairTeesScreen` and `MyTeesScreen` as the UI. It **reuses** their providers and widgets (`signature_tees.dart`, `TeeSidesPreview`, `PrintLayoutControls`, `TeeBackdrop`).
- `TeeFlowArgs { countries: List<String>, mode: one|two|many, packId?, source }` — one entry API, `CommerceEntry.openTee(ctx, args)`.
- Step 1 **Who**:
  - the One / Two / My countries segmented switch;
  - pair suggestions from M213;
  - a many-select checklist with presets (All, by continent, this year), reorder, and a cap of 48.
- Step 2 **Design**:
  - the hero feed filtered by pack kind (`isSingle` / `isPair` / `isList`), with Shuffle stepping through variations;
  - **list-pack resolution in the app** (Heart Wall) via the M214 resolver.
- Step 3 **Make it yours**: colour, layout presets, zones and the mark (existing controls).
- Step 4 **Review**: local preview now (Printful mockup arrives in M220), size, qty, price, Add to cart via the existing `StudioV2CartAdapter`, and save to My tees (Firestore `users/{uid}/tees`, local cache).
- State survives back navigation; deep-link friendly (`roavvy://tee?c=gr,it`).
- Widget tests for each step and mode; golden tests of the step layouts at phone sizes.

## Definition of done

- [ ] Flow works end to end in debug with draft packs; all three modes tested; both commerce modes green.
