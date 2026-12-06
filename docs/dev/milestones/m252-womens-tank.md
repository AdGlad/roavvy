# M252 — Women's fitted racerback tank

Owner goal (2026-12-07): extend the tee page so a women's fitted cotton
jersey tank top can be bought. No 100% cotton fitted women's jersey tank is
in Printful's catalogue; the owner chose **Next Level 1533 Women's Ideal
Racerback Tank** (Printful product 857: 60/40 combed ring-spun cotton/poly
lightweight jersey, fitted, XS–2XL, 7 colours).

## Printful 857 facts (verified by API)

- Front print file 12"×16" (1800×2400 @150) — identical to the tee, so every
  front zone, chest crest and print file is unchanged.
- Back print file 10"×12" (1500×1800 @150).
- No `label_outside`; `label_inside` 2"×0.75". Conflicts as the tee.
- Mockup styles 29444 (Women's front) / 29445 (Women's back); no collage.
- Variant ids: Black 22536…, see `apps/functions/src/garments.ts`.

## Design

- `GarmentKind { tee, tank }` (design_studio): sizes, back file, `backScale`
  0.75. Zones stay in tee inches; a tank back zone is scaled 0.75 and
  centred on the 10"×12" file (a full back = 9"×12").
- Preview: Printful's own ghost templates, grey shading, cropped like the tee
  photos (`assets/mockups/Grey-tank-*.jpeg`); print areas from the template.
- Variant ids: the app sends `roavvy:tank:<Colour>:<Size>`; the server maps it
  per store (`TANK_STORE_GIDS`). A store without the tank reports
  `tankPrice: null` and the app hides the option, so prod switches on with a
  functions deploy, no app release.
- Mark: drawn into the back file when the back prints (as the tee); a
  front-only tank prints it as the inside label.
- Mockups: product 857, Women's front (or back when the front is blank).
- Buy again reopens a tank order as a tank.

## Environments

- Dev: Shopify product "Roavvy Travel Tank" gid://shopify/Product/9799209091161
  (42 variants, A$29.99) created via the dev admin API; dev Printful store is
  API-only (no Shopify sync).
- Prod: **owner step** — create the product in Shopify admin (not through
  Printful's Shopify app, which would re-import every order; if it is made
  there, mark its sync variants "ignored" as M250 did for the tee). Options
  Color (Black, White, Heather Gray, Hot Pink, Tahiti Blue, Cancun, Light
  Orange) × Size (XS, S, M, L, XL, 2XL), published to the app's sales
  channel. Then add the 42 GIDs to `TANK_STORE_GIDS.prod` and deploy
  functions to prod.

## Tests

functions `garments.test.ts`; design_studio `m252_garment_kind_test.dart`;
app `m252_tank_test.dart` (real print files, variant, label) and
`m252_tank_screen_test.dart`.
