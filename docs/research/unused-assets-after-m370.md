# Unused assets after M370

M370 (remove or revive unused UX, ADR-199) deleted code only. No image or
asset files and no pubspec asset entries were touched.

## Assets made unused by M370

None. The removed code (Journal tab screen, trip carousel card, journal
carousel provider, World Leap leaderboard repository) referenced no image,
Lottie, font or other bundled asset.

## Dependency left for the owner

- `flutter_custom_carousel` (apps/mobile_flutter/pubspec.yaml) was only used
  by the removed `JournalScreen`. It is now unused but was left in place to
  avoid a lockfile change in a code-only cleanup; it can be dropped later.

## Kept on purpose (owner decision)

- Legacy full-screen scan view in `scan_screen.dart` (permission panels,
  `_ScanningView`, discovery feed, "Welcome to your world" cinematic, web
  fallback). The app never opens it any more: every `_goToScan` call in
  `main_shell.dart` passes `autoStart: true`. But six test files (about
  1,900 lines) use it to drive the live scan pipeline. Removing it means
  moving those tests to the autoStart/hosted scan first.
- `showReplayEntrySheet`: still called from the Map globe action bar
  (`map_screen.dart`, Replay button in globe mode).
- `kMapSharingEnabled` and its Sharing settings: a planned feature with a
  backend (share tokens); the existing link can still be removed by its owner.
- `WorldLeapConfig.leaderboardCollection` and the `world_leap_leaderboard`
  Firestore rule: kept because they describe the backend collection.
