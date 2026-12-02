# M237–M241 — The two-country designs, for any number of countries

**Owner goal:** use the current two-country designs and expand them to cover any number of countries: the same approach for each design, parameterised to take more than two countries.

## Designs
| Pack | Today (2) | Any count (K) | Max K |
|---|---|---|---|
| Curtain Split | A and B in one block, B drawn across A along a curved torn seam | K vertical strips; each later flag is drawn across the one before along its own curtain seam (K−1 seams) | 6 |
| Diagonal Split | two upright flags, cut corner to corner by a garment-colour channel | K upright flags in K diagonal bands, with K−1 parallel channels | 5 |
| Shared Heart | one heart, A in the left lobe and B in the right | one heart cut into K slices by K−1 seams | 5 |
| Twin Hearts | two hearts side by side | a row of K hearts with alternating tilt (two rows beyond 3, like Heart Wall) | 6 |

**Rules:**
- At K = 2 every design is today's design. Converted, each two-country hero has exactly the same `recipeId` as before (verified for all 6 locks of all 4 packs). Only the variations reshuffle, because their seed includes the key (`"a,b"` instead of `"a+b"`). All four packs are still drafts awaiting Lab approval.
- Countries keep the order given: the first prints on the left (or top).

## Milestones
- **M237, the pack model.** List packs (`"countries": "n"`) gain `minCountries`/`maxCountries` (defaults 1/60) and `sampleLists`. The four pair packs become list packs (`flags: "{{countries}}"`, min 2). Each stays capped at `maxCountries: 2` until its design draws more. `samplePairs` become 2-country `sampleLists`, and locks are re-keyed. The pack generator, codec, validation and Lab sample keys follow.
- **M238, the split designs for K.** `SplitPairLayout` and `SplitPairComposer` take K flags, with K−1 seams and K regions; the cap is raised to 6 or 5.
- **M239, the heart designs for K.** `HeartPairLayout` shared (K slices) and twin (K hearts) take K flags; the cap is raised to 5 or 6.
- **M240, the Lab and QA.** A custom country-list picker for list packs (any countries, any order, reverse). `PairQa` is generalised to K regions (balance, seams, reverse). Sample sheets cover 2..max.
- **M241, the app.** Tees for groups of 2..N countries: the Pick any two screen becomes pick 2 or more, the suggestions take the whole journey, the title reads "Greece, Italy & Spain", and the reverse action replaces swap. `TeeReorder` and the functions `teeDesign` accept up to 60 countries. Wear it: three or more new countries offer a group tee.

## M237 — done
- `SignatureRecipe`: `minCountries`/`maxCountries`/`sampleLists` (list packs only, validated, in the codec); `accepts(n)`, `firstList`, `sampleListsOrDefault`, `asGroupPack()`, `groupLockKeys()`.
- Packs: `tool/group_packs.dart` (caps in `tool/src/group_caps.dart`, all 2 for now) converts and re-locks the four packs. `tool/heart_pair_packs.dart` writes Shared Heart and Twin Hearts as group packs, and Heart Wall with `minCountries: 3` (two countries is Twin Hearts).
- Lab: group packs keep the A/B picker and the inspector's swap button (picked pairs are `"a,b"` lists). Their two-country cells keep the pair QA and the swapped-order check. Sheets use the 32 default sample pairs plus the standard sample lists within the pack's bounds.
- App: `pairPacksProvider` offers every pack that `accepts(2)`, and group packs resolve with `heroList`.
- Tests: `packages/design_forge/test/group_pack_test.dart`.
