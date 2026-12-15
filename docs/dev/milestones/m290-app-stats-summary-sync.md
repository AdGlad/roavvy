# M290: The app syncs its phone-only stats

Part of [M283–M292](m283-m292-plan.md). ADR-191. Area: `apps/mobile_flutter`
(`data/firestore_sync_service.dart`), `firestore.rules`.

## Goal
The website can show level, XP, regions and heritage sites, which today
exist only in the phone's local database.

## Design
- One doc, `users/{uid}/stats/summary`, written by the app after a scan
  completes, after an XP event, and on app start if the doc is stale. It is
  debounced to at most once a minute.
- Fields:
  - `schemaVersion: 1`;
  - `xpTotal`, `level`, `levelLabel`;
  - `regionCount`, plus `regionsByCountry`: a map of country code to
    `{visited, total}`. Codes and counts only, no names or coordinates;
  - `heritageCount`, plus `heritageSiteIds`: UNESCO ids only;
  - `photosScanned`, `photosWithLocation`, `lastScanAt`;
  - `appVersion`, `updatedAt`.
- No photo data, no coordinates, no per-photo dates.
- **Rules:** the owner can read; the owner can write only that doc, with
  field and type validation (`hasOnly`, number ranges). Server timestamp on
  `updatedAt`.
- **Restore:** a fresh install ignores the summary, because local data is
  the truth. The summary is output only.
- **Old apps:** with no summary doc, the web shows "Update the app to see
  this".

## Web follow-up (small, in M286, M287 and M289)
- Level tile.
- A regions line per country in Global.
- A heritage tile.
- XP-based achievements' progress.

## Acceptance
- After a scan on a dev build, the summary doc appears with correct counts
  that match the app's stats screen.
- Rules tests cover owner write and read, plus denial for other users and bad
  fields.
- Ships in the next app release. App Review privacy labels: no new data
  types (it's travel data already declared).
