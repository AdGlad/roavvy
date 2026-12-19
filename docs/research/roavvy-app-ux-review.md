# Roavvy app UX review (Duolingo lens)

Date: 2026-12-18. Scope: everything except Journey and Year in Travel (already
redesigned: M325–M352). Code reviewed at `feat/year-recap` 5d29af76. Paths are
under `apps/mobile_flutter/lib/`. Evidence for the Duolingo patterns is in
`reports/Duolingo UX for Roavvy Journey.md`.

## Headline

Roavvy's best moments (the scan reveal, memories, the map) are hidden behind
friction or competing buttons, its daily habit (Heritage Challenge) punishes
people, and progress is spread across four different status ladders. The fixes
are mostly about **order, focus and forgiveness**, not new features.

## Fix now (bugs and broken promises)

| # | Problem | Where | Fix |
|---|---|---|---|
| B1 | Heritage streak can reset to 0 for users ahead of UTC (today in UTC, rows stored by local date) | `challenge/daily_challenge_stats.dart:150`, `daily_challenge_service.dart:11` | Use local dates on both sides; test across time zones |
| B2 | Streak reminder fires even after today's challenge is solved; only scheduled if Stats is opened; opens Stats, not the challenge | `stats/stats_screen.dart:155`, `core/notification_service.dart` | Schedule from the challenge itself, cancel on play, deep-link to the challenge |
| B3 | `celebration.mp3` plays every time Stats opens, ignoring Celebrations Full/Calm/Off | `stats/stats_screen.dart:71` | Remove, or play only for a new unlock through the celebration queue |
| B4 | Onboarding says "You can explore the app while it runs" but the scan overlay blocks the tabs | `onboarding/onboarding_flow.dart:114`, `shell/main_shell.dart:298` | Change the copy now; allow leaving later (R4) |
| B5 | Achievement notifications fire while the user is on the scan summary and share one id, so only the last survives | `scan/scan_summary_screen.dart:558` | Don't notify in-app; one grouped notification if the app is backgrounded |
| B6 | Hard-coded "+50 XP" in the scan summary | `scan/scan_summary_screen.dart:342` | Show the real XP from the award |
| B7 | Two different level emoji sets | `map/xp_level_bar.dart:192`, `scan/level_up_sheet.dart:9` | One table in `xp_event.dart` |
| B8 | Map memory card and Daily Challenge chips overlap (+52 px vs +48 px) | `map/map_screen.dart:515,1337` | Banner slot system (R12) |
| B9 | Photo access denied → snackbar with no way to fix it | `scan/scan_screen.dart:755` | "Open Settings" button |
| B10 | Celebrations Full/Calm/Off only visible with the Journey phase-1 flag | `settings/privacy_account_screen.dart:296` | Always show (it now governs Stats, scan, recap too) |

## Recommendations

### First run: value before effort

**R1. Start without an account.** Today the app opens on "Sign in to continue"
(`app.dart:47`) with "Continue anonymously" last. Duolingo lets people finish a
lesson before making a profile. Make anonymous the default path ("Start
exploring"), then offer **"Save your map"** (Apple/Google) on the first scan
result, when there is something to lose. Anonymous linking already exists.

**R2. One personal question at onboarding.** Ask "Where's home?" (used for
distance, "furthest from home" records and recap copy) and a playful **"How many
countries do you think you've visited?"** that the first scan answers. This
mirrors Duolingo's goal step and the recap's guess slide, and turns the scan
into a reveal of something the user cared about.

**R3. Explain before iOS asks.** One pre-permission screen for photos ("We read
locations on your phone; photos never leave it"), and ask for notifications on
the **first result** with a value line ("We'll tell you when a memory turns
one year old"), not cold on a summary many people never open.

**R4. Let the scan run while you explore.** Shrink the scan to a progress pill
above the tab bar after the first reveal, add a percentage or "about 2 min
left", and a light haptic for each new country found. Duolingo hides waits
behind the celebration; Roavvy can hide the scan behind exploring.

**R5. One next step after a scan.** The result panel has Share, Make my travel
shirt, See highlights and Allow all photos at similar weight, and the
celebration, XP and level-up sit behind the optional "See highlights". Make the
primary action **"See it on your Journey"** (the M332 reveal plays the
celebrations automatically), Share second, and show the XP earned on the panel.
No tee button on this panel.

### Daily habit: forgiving, not punishing

**R6. Rebuild the Heritage streak on Duolingo's lesson.** Duolingo's biggest
retention win was making **one lesson count** regardless of score (+3.3% day-14
retention). Today a failed day breaks the streak. Change to:
- a day counts when you **play**, solved or not;
- one free **streak freeze** earned per week of play (never sold);
- an opt-in reminder only if not played today, with kind copy ("Today's site is
  waiting: 5 clues, 2 minutes"), never "keep it alive";
- XP for playing (+10, inside the existing daily side-quest cap of 30).

**R7. One Play hub with daily quests.** Play opens straight into World Leap and
the Heritage Challenge lives on Map and Journey. Make Play a small hub: today's
Heritage site, World Leap, and **3 daily quests** that point back into the app
("Play today's challenge", "Open a memory", "Add dates to a trip"), plus a
monthly badge for completing quests on 10 days. Quests drive people to the
travel parts of the app, not just the games.

**R8. Gentler feedback.** Replace the dissonant buzz and blunt "Missed the
target!" with a soft tone, a light haptic and helpful copy ("So close: 240 km
north"). World Leap already defines haptic durations but never fires them.

**R9. Image cards for game results.** Heritage and World Leap share plain text.
Make a branded image (emoji grid + site + streak) like the other share cards,
keeping the text version for messages.

### Progress: one ladder, one trophy shelf

**R10. One status ladder.** Users see XP levels (Map, Journey), a separate
Stats persona ladder (Weekend Explorer…World Conqueror), a "Top X%" ranking,
achievement tiers and a target-based "rarity". Keep **XP levels** as the only
everyday status; move personas to the annual recap only (where they flatter
everyone); drop "Top X%" unless it comes from real community data (not verified in this
review) and the target-based rarity.

**R11. A trophy shelf people can find.** Duolingo redesigned achievements in
2023 because badges were "hard to find, harder to celebrate". Roavvy's are the
11th section of Stats and the standalone screen is unreachable. Add a
**Badges** screen (from a profile header, Journey milestone taps and
celebrations): unlocked shelf, personal records, surprise badges, locked ones
with "how to earn", a badge detail view with **Share**, and a dot on the tab
when something new is unlocked. Start awarding the reserved `recordSet` and
`surpriseBadge` XP.

**R12. Calm the Map.** Up to four banners plus the guide bubble can show at
once, and two collide. Give the Map **one banner slot** with a priority order
(scan nudge > memory > challenge > recap), a small "17% of the world" chip by
the level bar, and move Settings out of the map overflow menu (R14).

**R13. Tidy Stats into a story.** Order: level and next goal → records → badges
→ this year → details (heatmap, regions, rarest). Remove duplicates (country
count ×3, Daily Challenge ×2, next goal ×2) and the hard-coded "goal of 5"
(use the user's travel-season goal, M340). Manually adding a country should get
a celebration beat (and XP once per country, like a scan find).

### Structure and notifications

**R14. A "You" tab.** Settings, account, sign-out and dark mode hide in the Map
menu. Turn Stats into **You**: profile header (level, XP, badges, records),
stats, settings. Tabs become Map, Journey, Play, You (+ Tees when commerce is
on). Fewer, clearer tabs is a Duolingo constant.

**R15. Notification settings and rules.** There are no per-type toggles.
Add: per-type switches (memories, challenge, recap, scan nudges, shop), quiet
hours, **at most one notification a day**, deep links to the exact thing
(badge, challenge, country), and personal copy for the scan nudge ("Back from
anywhere since Japan in October?"). Memory notifications are already the best
example: personal, not guilt.

### Commerce: memories first, merch last

**R16. Keep tees out of the moment of discovery.** "Make my travel shirt" sits
under Share on the scan result, and "Wear it" opens straight after the
celebration. Remove the tee button from the result panel and show "Wear it" on
the **next** app open or from the trip/memory sheet, still behind the ADR-180
gates and the 7-day mute. Add a share moment after purchase ("My Roavvy tee is
on its way") — buyers are the most likely sharers.

### Social (later, owner decision)

**R17. Cooperation before competition.** There is no social layer, and an
unused leaderboard repository. Duolingo's research and critiques favour
cooperative features (Friend Streaks, Friends Quests) over leagues for
something like travel. Start with **"invite a travel companion"** (ties to
M342) and a referral share link; keep the World Leap leaderboard friends-only
if it ever ships.

### Housekeeping (owner decision)

**R18. Decide on dead UX.** Unreachable or unused: Journal (tab commented out),
`AchievementsScreen`, the globe replay entry sheet, the legacy scan views
(permission panels, discovery feed, "Welcome to your world"), the World Leap
leaderboard repository, `kMapSharingEnabled=false` public links. Either revive
(R3, R11 reuse some) or delete in one cleanup milestone. Images and assets are
reported only, never deleted without the owner.

## Suggested order

| Phase | Items | Why first |
|---|---|---|
| Now (small) | B1–B10 | Bugs that break trust: streak loss, nagging, false promise |
| 1 · First run | R1–R5 | Every new user goes through it; biggest drop-off risk |
| 2 · Habit | R6–R9 | The only daily loop; currently punishes failure |
| 3 · Progress | R10–R13 | Makes the rewards people already earn visible |
| 4 · Structure | R14–R16 | Navigation and notification rules; commerce placement |
| Later | R17–R18 | Owner decisions (social, deletions) |

Measure with the M325/M352 analytics: onboarding completion and time to first
reveal, day-1/day-7 return, challenge play rate and streak length, badge screen
opens, share rate, notification opt-outs.
