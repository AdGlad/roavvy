# M300: Prices abroad, and the words around them

Part of [M295–M301](m295-m301-plan.md). ADR-192. Area: Shopify Markets,
`apps/web_marketing`, App Store text.

## Scope
- **Markets (GB, NZ):**
  - Set price rounding to **.99** for GBP and NZD in Shopify Markets. Prices
    then round up from the converted AUD amount.
  - Check at today's rates: one-side and front-and-back tee about
    £20.99 / £25.99 and NZ$48.99 / NZ$60.99.
  - Owner choice: keep converted prices, or set a Markets adjustment so GBP
    lands on £19.99 / £24.99.
- **Copy:**
  - Website Features/FAQ: "Tees from A$39.99. A$10 more to print on both
    sides. Shipping calculated at checkout; extra items ship for less."
  - App Store "What's New" for the release.
  - The Refund/Terms pages don't change.
- **Screenshot check:** any store screenshot that shows A$29.99 gets
  retaken or is fine to leave (M272 list).

## Acceptance
- A GB and an NZ test cart show .99 prices.
- The copy is live on dev and checked on prod after release.
