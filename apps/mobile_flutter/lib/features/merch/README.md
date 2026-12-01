# features/merch — legacy tee/merch flows: FROZEN, reference only (M216)

Roavvy Tee v3 (ADR-186, `docs/product/tee-workflow-v3.md`) replaces the old
design paths with the Signature tees in `features/studio_v2_commerce/signature_tees/`.

**Frozen** (hidden unless the build passes `--dart-define=ROAVVY_LEGACY_MERCH=true`):
the V1 shop hub, achievement / memory-pulse / country merch, card print
(`local_mockup_preview_screen`), merch moments, the Travel Story shirt page and
exclusive-design unlock announcements. Keep the code for reference; don't add
features here.

**Still live** (used by the Signature tees): the cart (`merch_cart_*`), orders
(`merch_orders_screen`), Shopify pricing and variant lookup, and the shared
Printful/Shopify plumbing the Studio V2 cart adapter calls.
