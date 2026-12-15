# M301: Release option pricing

Part of [M295–M301](m295-m301-plan.md). ADR-192.

## Steps
1. **Dev end-to-end:**
   - `apply-pricing.mjs dev --apply`.
   - Server deployed to dev.
   - A dev build: buy a one-side tee, a front-and-back tank in 2XL and a
     no-mark rib in one cart.
   - Check the Shopify line prices, the Printful order (one order, the
     right files, the tee's mark on the inside label), and shipping.
2. **Old apps:** with a 1.2.0 build against dev, a front-only design is
   charged A$39.99.
3. **Prod,** with owner approval, in this order:
   - the server (M297), which still works with the current one-variant
     catalogue because it falls back to the existing variant;
   - `apply-pricing.mjs prod --apply`;
   - verify carts in AU, GB and NZ;
   - the app release (M298 and M299).
4. **Weekly margin check:**
   - A scheduled job (GitHub Action or Cloud Scheduler) runs
     `check-margins.mjs` against prod.
   - On failure (Printful cost changes, a colour changes tier, or a margin
     below the floor) it opens or updates a GitHub issue.
5. **Owner checklist:**
   - the Printful billing method;
   - the auto-approve setting (orders currently wait as drafts for
     approval);
   - the GST registration decision, which would change the rule's 1.10.

## Rollback
- Prices: re-run `apply-pricing.mjs` with the previous `pricing.json` (git
  history).
- The server falls back to "Front & back" variants if the map is missing.
