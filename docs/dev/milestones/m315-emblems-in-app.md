# M315: Flag Emblem and Flag Map in the app

Part of [M311–M316](m311-m316-plan.md). ADR-194. Area: app, Storage.

## Scope
- App `engineLevel` 5 (`remote_signature_packs.dart`); bundle resolver reads
  line-art and country-detail assets (Storage `symbols/lineart/`, bundled
  `country_detail/`).
- Upload the pilot line art to dev Storage; publish packs to dev.
- Tees tab shows both designs (drafts for allow-listed testers).

## Acceptance
- On device (dev): US eagle and FR Eiffel tees render, add to cart and the
  print file matches the preview.

## Multiple emblems per country (owner, 2026-12-16)
"Provide multiple options if there are multiple emblems." A country can have
several symbols (GB: Buckingham Palace, telephone box, Big Ben, lion,
bulldog, hedgehog, red kite, Tudor rose; US 10; AU 11; FR 5).
- **Lab (done on the branch):** the Flag Emblem inspector renders the country
  in every one of its emblems side by side; clicking one makes it the
  default (the pack's override for that country).
- **App (this milestone):** the Tees tab shows Flag Emblem once per country
  with an "Emblem" picker on the tee screen listing every emblem as a
  thumbnail (default first); the choice is the `{{symbol}}` token, so the
  cart, print file and mockup use the chosen emblem. Symbols come from a
  `symbols/index.json` in Storage (country → slugs, line art first).

## Built (2026-12-16)
- Owner approved both designs (Flag Map v1, Flag Emblem v1); goldens in
  `packages/design_forge_render/test/goldens/signature/`.
- App engine level 5. `assets/emblems/` bundles each country's default
  emblem (224 files, 1.5 MB, `scripts/bundle_emblems.py`); the bundle
  resolver reads it before `assets/silhouettes/`. Flag Emblem is offered
  only for countries with their own emblem. Flag Map's outline contour is
  traced from the mask, so `country_detail/` is not bundled.
- The emblem picker (other emblems per country) is still to come.
