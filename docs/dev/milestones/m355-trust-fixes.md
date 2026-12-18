# M355: Trust fixes

Part of [M355–M370](m355-m370-plan.md). ADR-199. Phase 0. Area: `apps/mobile_flutter`. No flag (bug fixes).

Fix B1–B10 from the [review](../../research/roavvy-app-ux-review.md):
1. **Streak dates:** compute "today" and stored rows in local calendar dates
   (`challenge/daily_challenge_stats.dart:150`, `daily_challenge_service.dart:11`).
2. **Streak reminder:** schedule from the challenge, cancel when today is
   played, deep-link to the challenge (`stats_screen.dart:155`).
3. **Stats sound:** stop playing `celebration.mp3` on every open
   (`stats_screen.dart:71`).
4. **Onboarding copy:** remove "You can explore the app while it runs"
   until M358 (`onboarding_flow.dart:114`).
5. **Achievement notifications:** none while the app is foreground; one
   grouped notification otherwise (`scan_summary_screen.dart:558`).
6. **XP text:** show real awarded XP, not "+50" (`scan_summary_screen.dart:342`).
7. **Level emoji:** one table (`xp_level_bar.dart:192`, `level_up_sheet.dart:9`).
8. **Map overlap:** memory card and challenge chips no longer collide
   (`map_screen.dart:515,1337`); a full fix comes with BannerSlot (M364).
9. **Photo denied:** add an "Open Settings" button (`scan_screen.dart:755`).
10. **Celebrations setting** always visible, not only with the Journey flag
    (`privacy_account_screen.dart:296`).

## Acceptance
- A test for each fix; streak tests across UTC+11, UTC, UTC−8 and midnight.
- No behaviour change beyond the listed fixes.
