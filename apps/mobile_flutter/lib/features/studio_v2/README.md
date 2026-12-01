# features/studio_v2 — T-Shirt Studio V2 designer: FROZEN, reference only (M216)

The free-form Studio V2 designer is no longer an in-app entry point (Roavvy
Tee v3, ADR-186). It is only booted by the dev `STUDIO_V2` entrypoint
(`main_studio_v2.dart`, `CommerceEntry.studio()`).

**Still live:** `commerce/` (e.g. `GarmentCartRequest`) is used by the
Signature tees' cart path via `features/studio_v2_commerce/`. Don't change it
without checking `signature_tees/`.
