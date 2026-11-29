# Roavvy Tee: one T-shirt workflow (v3)

**Status:** Plan (2026-11-29). ADR-186. Milestones M215–M226.

## 1. Why

The app has **12 T-shirt/merch paths**:
- V1 Shop hub;
- Design-for-me;
- country picker → product browser;
- card print;
- achievement merch;
- pulse merch;
- Travel Story shirt;
- Studio V2;
- signature tees;
- pair tees;
- orders;
- a dead globe-replay stub.

They are all routed through `lib/features/commerce_entry/commerce_entry.dart`. The new design system (16 signature packs: single-country, pair and list) replaces them all with **one flow**, which is easy to put anywhere in the app.

## 2. The flow: "Roavvy Tee"

One full-screen flow, `TeeFlow`, in four steps. Every entry point opens it **pre-filled** from where the user is, so most people skip straight to step 2.

```
[1 Who]  →  [2 Design]  →  [3 Make it yours]  →  [4 Review & buy]
countries    pick a look     colour · front/back     Printful mockup · size · price
1 · 2 · many swipe variations  layout · roavvy mark   Add to cart → Shopify checkout
```

1. **Who:** a three-way switch: **One country · Two countries · My countries**.
   - **One:** one chip, from the context country or a search of visited countries.
   - **Two:** A ⇄ B chips. Suggestions come from same-journey pairs and the top-2 visited countries (M213 logic); "Pick any two" covers the rest.
   - **My countries:** a checklist of visited countries. It starts as **all visited** (capped at 48), and Select all / By continent / This year make quick sets. The order is by first visit, and the user can drag to reorder.
   - The count picks the design family. Changing the count keeps the user's countries where possible.
2. **Design:** a vertical feed of **hero cards on the shirt**, only for packs matching the count (single, pair or list). Each card has **Shuffle**, which steps through variations inside the pack's envelope. Designs that need trip data (Passport Stamp) appear only when it exists.
3. **Make it yours:** shirt colour (only orderable colours), front/back with presets (Crest + back, and so on), size per zone and the roavvy.com mark. All of this already exists (`PrintLayoutControls`, `TeeSidesPreview`, `TeeBackdrop`).
4. **Review & buy:** the **real Printful mockup** (front, back or both), shown after the local preview while it generates. It also shows size, quantity, price from Shopify, **Add to cart** and **Buy now**. Saving to **My tees** is automatic.

**Rules:** the user can go back without losing choices. Nothing is uploaded until step 4. A tee is always one `DesignRecipe` plus a `PrintLayout`, so the print path is the same for every design.

## 3. Where it appears (entry points)

| Moment | Entry | Pre-fill |
|---|---|---|
| **New country found** (scan celebration) | **"Wear it" sheet** after the DiscoveryOverlay: the hero on the shirt, with **Make my tee** and **Not now** | 1 new country → One. 2 → Two (that pair). 3+ → choose "One tee with all N" (My countries) or pick one |
| Country profile (visited) | Hero "Your Greece tee" card | One: this country |
| Map tap → visited country sheet | Small "Make a tee" row | One |
| Trip detail | "Tee from this trip" | One. Multi-country journey → Two |
| Achievement unlock (country milestones: 10/25/50…) | "Celebrate N countries" | My countries (all) → Heart Wall |
| Stats → countries list | "All my countries on a tee" | My countries |
| Year in Review / Travel Story last page | "Wear your year" | My countries (this year) |
| Tees tab (replaces the Shop tab) | My tees, suggestions, orders | Empty flow |

**Guard rails for the popup:**
- At most **one** "Wear it" sheet per scan.
- It never appears on the first-ever scan's big import, which would be dozens of countries. Instead, the summary offers one My countries card.
- "Not now" mutes it for 7 days. Settings → Notifications has a "Tee suggestions" toggle.
- It shows only when commerce is enabled and at least one approved pack fits.

## 4. Printful

**Found in the code:**
- Mockups use **API v2** (`/v2/mockup-tasks`).
- Orders still use **API v1** `/orders`. A comment says v2 orders dropped `placements`, from the early beta.
- v2 is still an **open beta** but supported for production, with no v1 sunset date (developers.printful.com/docs/v2-beta).
- The garment is **Gildan 64000, catalog product 12**. 25 Shopify variants map to Printful variants: Black, White, Navy, Heather Grey and Red, sizes S–2XL.

**Defects to fix before selling:**
1. The server treats `front` as a 3.5″ centred chest logo (`index.ts:479-557`), and the mockup positions the front as a logo. So **full-front designs would print as a small logo.**
2. Mockup placement is fixed (front logo + back). It ignores the PrintLayout zones: upper back, back neck, chest sizes.
3. **Shopify webhook HMAC is not enforced** (`index.ts:787-800`, "TEMP"). The Printful mockup webhook is unsigned.
4. There is no Printful order-status webhook, so the app can't show shipped or tracking.
5. Pricing is one Shopify price per variant, but Printful charges extra for a second placement. Front + back tees need a price rule.
6. The garment colours shown (8) don't match the orderable colours (5).

**Plan:**
- First, verify v2 orders with placements on a draft order (`confirm=false`).
- If they work, migrate to v2 behind a server flag, keeping v1 as a fallback.
- Every design × layout × colour gets an automated print-file check plus a live dev-store harness (mockup task + draft order).
