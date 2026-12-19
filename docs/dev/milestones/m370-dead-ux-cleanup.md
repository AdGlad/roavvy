# M370: Remove or revive unused UX (later)

Part of [M355–M370](m355-m370-plan.md). ADR-199. Area: `apps/mobile_flutter`. **Owner decision needed.**

## Candidates (from the review)
- Journal (tab commented out, `shell/main_shell.dart:376`).
- `AchievementsScreen` (never pushed; reused by M363 or deleted).
- Globe replay entry sheet (`showReplayEntrySheet`, no callers).
- Legacy scan views (permission panels, discovery feed, "Welcome to your
  world"; parts reused by M357).
- World Leap leaderboard repository (unused).
- Public map links (`kMapSharingEnabled = false`).

## Rules
- Code only; image and asset files are listed for the owner, never deleted
  without approval.
