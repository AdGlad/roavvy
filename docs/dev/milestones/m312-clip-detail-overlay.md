# M312: Clip detail layer in the engine

Part of [M311–M316](m311-m316-plan.md). ADR-194. Area: `packages/design_forge`,
`packages/design_forge_render`, `apps/design_lab`.

## Scope
- `ClipDetail` (`ink`, `weight`, `opacity`) on `Clip` as `clip.detail`;
  JSON round-trip; absent = no detail (all existing recipes unchanged).
- `AssetResolver.resolveClipDetail(shape, code, width, height)` returning a
  coverage image of the lines (default null).
- `ClipStage`: after the mask, draw the detail image tinted with the ink,
  thickened/thinned by `weight`, clipped to the mask.
- Lab `FlagSource`/resolver reads `tools/symbol_lineart/assets/svg/` for
  masks and details (line-art slugs win over silhouette slugs of the same
  name).
- Feature level 5 in `scripts/publish-signature-packs.sh` for packs that
  use `clip.detail`.

## Acceptance
- Golden-style render test: eagle in the US flag with black detail lines;
  detail pixels inside the mask only; no detail art → same pixels as today.
