# M243 — Tee designs from Storage (no app update)

**Goal:** add or re-tune Signature tee designs (recipe packs) without shipping
an app update.

## How it works

- The packs (`index.json` + `<id>.pack.json`, exactly what the Lab writes to
  `packages/design_studio/assets/signature/`) are published to Firebase Storage
  at `signature/` by `scripts/publish-signature-packs.sh dev|prod`.
  - Packs upload first, `index.json` last, stamped with `schema: 1` and a
    content-hash `rev` (any pack edit changes the index).
  - Prod needs `--yes` (owner approval). `--dry-run` validates only.
- The app (`remote_signature_packs.dart`, `SignaturePackStore`):
  - shows the last good download from its support dir, else the bundled packs;
  - on refresh downloads only `index.json`; if it changed, downloads every pack,
    and keeps the download only when the whole catalog decodes
    (broken / half-published uploads never replace working designs);
  - ignores an index with a newer `schema` ("update Roavvy");
  - the remote index is the source of truth: add, remove, reorder, approve.
- `SignaturePackSync` (Riverpod notifier): checks at app start, every hour,
  and on resume when the last check is > 1 h old; reloads
  `signatureCatalogProvider` when designs change. Started by
  `CommerceEntry.keepDesignsFresh` (no-op with commerce off).
- Tees tab app bar: **Check for new designs** (`tees-refresh-designs`) runs a
  check now and says what it found.
- Storage rules: `signature/*` public read, no client writes (the catch-all no
  longer lets signed-in users write there). `firebase.json` now deploys
  `storage.rules`.

## Limits

- A remote pack can only use engine recipes and art that the installed build
  has. A pack that can't resolve for a country just isn't offered there. New
  engine features still need an app release.
- The pack codec rejects unknown fields (seen in the dev test: an extra
  `name` field made the app keep its current designs). New pack *fields*
  need an app release; bump `schema` in the publish script when an older
  app must not read them.
- Release builds still hide `draft` packs: set `"status": "approved"` in the
  Lab, then publish.

## Owner workflow

1. Tune/approve in the Design Lab (writes the pack files).
2. `scripts/publish-signature-packs.sh dev` → test in the dev app (Tees tab →
   refresh).
3. `scripts/publish-signature-packs.sh prod --yes` once approved.
4. Commit the pack files so the next app build bundles them too.

## Status

- Dev: rules deployed, packs published (rev 309b13203b1e4bef).
- Prod: storage rules deploy + first publish **need owner approval**. Until
  then prod apps keep using the bundled packs (refresh just says it couldn't
  check).

Verified live on dev (2026-12-03): a test design published to Storage
appeared after restart (`newDesigns`), and republishing the real packs
removed it (`updated`).

Tests: `test/features/studio_v2_commerce/m243_remote_packs_test.dart`.
