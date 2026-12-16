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
