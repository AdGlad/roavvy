# M246 — Service Ribbons is the default chest design

**Goal (owner):** "Make the service ribbon the default choice for the front chest option. Allow all other options but make this the default."

## What changed

- **Chest default.** On the tee page, a front printed on the **left or right chest** shows **Service Ribbons** until the traveller picks a front design.
  - **Crest + back:** the back keeps the design the page opened on, and the chest gets the ribbon(s).
  - **Crest only:** the design becomes Service Ribbons. Going back to a layout that prints the back restores the design it replaced.
  - A full-front print is not a chest print, so nothing changes there.
- **Every other design is still offered.** "Front design" + any design in the row picks it, including the back's own design, which means one design on both faces. Once picked, the chest keeps the traveller's choice through later layout changes. Picking a new back design keeps the ribbons on the chest.
- **Buy again** keeps the bought front exactly, with no default applied.
- **One-country tees** now offer Service Ribbons, as a single ribbon. The pack's `minCountries` is now 1. `teesFor` offers a list pack to a single country when it `accepts(1)`; Flag Grid stays at 2+.
- Constants and helpers in `signature_tees.dart`: `kChestDefaultPackId`, `printsOnChest`, `chestDefaultTee`.

## Remote packs / older apps

`service_ribbons.pack.json` changes only `minCountries` (and notes). Its locks are unchanged, and it is still `needs` engine level 3. Older apps ignore list packs on one-country tees, so they behave as before. Publish to dev with `scripts/publish-signature-packs.sh dev`.

## Tests

`apps/mobile_flutter/test/features/studio_v2_commerce/m246_chest_ribbons_test.dart` (7).
