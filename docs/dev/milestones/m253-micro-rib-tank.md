# M253 — Women's micro-rib tank (Bella+Canvas 1012)

Owner goal (2026-12-08): add the Printful Women's Micro-Rib Tank Top
(Bella+Canvas 1012, Printful product 780) beside the T-shirt and racerback
tank, on dev and prod, testable in TestFlight.

## Printful 780 (verified by API)

- Front and back print files 7"×8" (1050×1200 @150, printfile 55).
- Outside label 3"×3" (as the tee), so the mark works as on the tee.
- Mockup styles 22786 / 22787 (Women's front / back).
- 6 colours × XS–2XL. Shopify uses friendly names (Navy, Baby Blue, Pink,
  Athletic Heather, Black, White); the server maps them to Printful's
  "Solid … Blend" variants (`apps/functions/src/garments.ts`).

## Design

- `GarmentKind` generalised: each garment declares its front/back file and a
  per-face scale; tee-inch zones scale and centre onto the file. The rib tank
  is ×0.5 on both faces (a full front 6"×8"; the chest crest 1.75").
- Photos: Printful's 1012 ghost templates (grey shading, white padding).
- App: the garment row shows every garment the store prices (T-shirt /
  Racerback / Micro-rib). The racerback's label is now "Racerback tank".
- Server: `roavvy:rib:<Colour>:<Size>`, `ribPrice`, product 780 mockups with
  the 7"×8" full area, outside-label mark.
- Shopify: "Roavvy Micro-Rib Tank" created in dev (admin API) and prod (Shopify
  CLI), A$29.99, prod added to the "Roavvy apparel" shipping profile.
- v1.1.0 build 19.
