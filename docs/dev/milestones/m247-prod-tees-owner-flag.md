# M247 — Promote to production; tees for the owner only (Firestore flag)

**Goal (owner):** "promote all the changes into production but I want a flag in firestore feature flagging that hides the purchasing of tshirts and their designs to me only at this time with everyone else turned off."

See ADR-189.

## Built
- `lib/core/commerce/commerce_access.dart`: `CommerceAccess`, `commerceFlagDocProvider`, `commerceAccessProvider`. Fails closed.
- `commerceRemoteSwitchProvider` is ANDed with the flag.
- `signaturePacksProvider` shows drafts only via `showDraftDesignsProvider`.
- Privacy & account has an "Account ID" row with copy.
- `firestore.rules`: `feature_flags/*` is readable by signed-in users.
- `build_ios_release.sh --commerce`.

## Promotion steps
1. Firestore doc `feature_flags/commerce`:
   - prod: `{enabled: false, allowedUids: [<owner uid>], previewDrafts: true}`;
   - dev: `{enabled: true, previewDrafts: true}`.
2. Prod deploy: firestore rules, storage rules, functions.
3. Publish the signature packs to prod.
4. Prod Remote Config: `studio_v2_fulfilment_enabled = true`.
5. Build `scripts/build_ios_release.sh --commerce --build-number N` and upload it to App Store Connect.

## Tests
- `test/core/commerce/m247_commerce_access_test.dart` (11).
- The privacy screen test adds the account id test.
