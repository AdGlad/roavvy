# M356: Start without an account

Part of [M355–M370](m355-m370-plan.md). ADR-199. Phase 1. Area: `apps/mobile_flutter` (auth, router). Flag `ux_v3_first_run`.

## UX
- Launch → Welcome ("Discover everywhere you've been") with **Start
  exploring** (anonymous) as the main button and "I already have an account"
  as a text link. Terms are accepted with one checkbox line on Welcome.
- **Save your map** card on the first scan result (after the reveal) and in
  You: "Keep your map safe and on all your devices" → Apple / Google
  (email in a sheet). Dismissable; reappears after the next new country,
  at most 3 times.
- Commerce cart still requires a linked account (existing rule), with the
  same Save your map sheet.

## Architecture
- Router: unauthenticated → anonymous sign-in automatically (Firebase
  `signInAnonymously`); existing link flow (`auth/apple_sign_in.dart:50`)
  reused for Save your map.
- Re-test account wipe and the v1.0 build 14 rules on anonymous → linked.

## Acceptance
- Fresh install reaches the scan with no sign-in screen.
- Linking keeps all data (trips, XP, badges); tests for link conflicts
  (account already exists) show a clear choice, never silent data loss.
