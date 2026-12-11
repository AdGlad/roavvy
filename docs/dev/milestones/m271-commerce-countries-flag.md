# M271: Purchasing controlled by one Firebase flag, with a country list

Owner goal (2026-12-11): "Control the purchasing feature in the app via
feature flags in Firebase. First a flag to turn it on or off. Then, finer:
if on, only a list of countries (UK, Australia and NZ), and always allow my
account."

## The flag

The existing Firestore document `feature_flags/commerce` (M247, ADR-189),
one per project (roavvy-dev, roavvy-prod), edited in the Firebase console:

```json
{ "enabled": true,                         // master switch for everyone
  "allowedCountries": ["AU", "GB", "NZ"],  // when on: only these countries
  "allowedUids": ["<uid>"],                // always: any country, even off
  "previewDrafts": true }                  // listed accounts also see drafts
```

| Account | `enabled` | Sees tees | Can buy for ship-to |
|---|---|---|---|
| listed in `allowedUids` | any | yes | any country |
| anyone else | false | no | no |
| anyone else | true, no/empty list | yes | any country |
| anyone else | true, with a list | if the phone's region is listed | only listed countries |

The build flag (`ROAVVY_COMMERCE`), the deployment switch
(`COMMERCE_ENABLED`) and Remote Config `commerce_enabled` still sit above
it: any of them off means no commerce, whatever the flag says.

## Where it's enforced

- App `CommerceAccess.from(data, uid, region:)` (`commerce_access.dart`):
  `open` (tees shown) and `canShipTo(country)`. Region: the phone's
  locale (`deviceRegionCode`). The tee page's bar says "We don't ship to
  <country> yet." and turns Add to cart off for a ship-to outside the list;
  the ship-to picker marks those countries "Not shipping here yet".
- Server `isCommerceAllowed(flag, uid, country?)` (`commerceGate.ts`):
  `createMerchCart` checks the buyer's ship-to country
  (`permission-denied`, "Purchasing isn't available in US yet.") before any
  work. Prices and shipping quotes check only the switch and the account.

Old builds (1.1.0 build 22 in the App Store) don't know the list: with
`enabled: true` they'd show tees everywhere, but the server still refuses
orders outside the list once these functions are deployed to prod.

## Set (2026-12-11)

- dev: `enabled: true`, `allowedCountries: [AU, GB, NZ]`, one test uid.
- prod: `enabled: false`, `allowedCountries: [AU, GB, NZ]`, uids: a family
  account and the App Review account. The owner's own uid is still to be
  added.

## Tests

- Functions `commerceGate.test.ts` "M271": list on, listed account anywhere
  even off, no/empty list, refused country message.
- App `m247_commerce_access_test.dart` "M271"; `m252_tank_screen_test.dart`
  "M271: a ship-to outside the flag's countries".
