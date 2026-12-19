# Heritage Daily challenge: UX review (Duolingo lens)

Date: 2026-12-19. Code: `feat/ux-v3` (includes M355 local dates, M359 forgiving
streak, M360 Play hub, M361 gentle feedback). Paths under
`apps/mobile_flutter/lib/` unless noted; server = `apps/functions/src/dailyChallenge.ts`.

## How it works today (short)

Open from Play, Map chip, Journey pill or a reminder → clue 1 is already on
screen (no intro) → type a site name, pick from autocomplete (region filter
pre-set to the answer's region) → wrong guess shows hot/cold distance and the
next clue; "Reveal clue" also costs a guess → 5 guesses → result sheet (photo,
facts, clue grid, streak strip, share, map, Learn more, Stats). Sites come from
1,246 UNESCO sites in siteId order; clues are written by Gemini, hard → easy,
text only; clue 5 names the country and the first word of the site.

## What already works

- Five graded clues and hot/cold distance: a real "getting warmer" loop.
- M359/M361: playing counts for the streak, soft feedback, freezes, image cards.
- The result sheet teaches something (photo, year, criteria, description).

## Fix first (correctness and trust)

| # | Problem | Where | Fix |
|---|---|---|---|
| H1 | **Wrong answers marked correct**: a guess counts if its name is *contained* in the answer's ("Anjar" solves Kilimanjaro; 8 such pairs) | `challenge/guess_normalizer.dart:34-39` | Match by site **id** from the autocomplete pick; keep name matching only for an alias list |
| H2 | Region filter is pre-set to the answer's region, giving it away | `daily_challenge_screen.dart:400,698` | Default to "All regions"; region becomes a clue, not a setting |
| H3 | Clue reveals are counted as wrong guesses ("N wrong guesses", Avg Guesses) | `:1141,1303`, stats `:137` | Store reveals separately from guesses |
| H4 | The image share card shows the site name and country (spoiler) | `play/game_share_card.dart:194-209` | Spoiler-free card (grid, streak, "Heritage Daily #N"); answer only after tomorrow or in "Reveal" text |
| H5 | Unknown guess → distance 0 km ("On fire") | notifier `:282` | Hide hot/cold when the guess can't be located |
| H6 | Puzzle number from UTC date, puzzle from local date | `:1086` | Use the local date everywhere; fix stale "UTC" doc in shared_models |
| H7 | Consecutive days are neighbouring siteIds (two Swedish sites in a row) | server `:44-63,312-334` | Seeded shuffle of the pool with a region-rotation rule (no same country within 14 days, no same region 2 days running) |
| H8 | Clue chime ignores Celebrations mode; game screen has no Semantics; Reduce Motion ignored except confetti | `:303`, whole screen | Route sound through the mode; add labels; respect Reduce Motion |

## Recommendations

### 1. A first-run "how to play" (Duolingo teaches by doing)
Duolingo never shows a rules page; the first lesson *is* the tutorial. On the
first ever play, show three quick coach marks on the real puzzle: "This is
clue 1 of 5", "Type any World Heritage site", "Wrong guesses tell you how far
you are and unlock the next clue". Skippable, never shown again. Also add a
"?" in the header.

### 2. Make guessing fair and forgiving
- **Pick by id** (H1) and accept known aliases (Machu Picchu / Historic
  Sanctuary of Machu Picchu; local names), with accent and typo tolerance in
  search, ranking exact-start matches first.
- **Partial credit for the country.** A guess in the right country shows "Right
  country! 140 km away" with a gold country chip, like Duolingo's "almost
  correct" that still teaches. Keeps people going on hard days.
- **Reveal no longer costs a guess.** Today a hint uses up a life, which feels
  like a trap. Duolingo's hints are free but affect the result. Make reveals
  free and let them affect the score (below).

### 3. Score the day with stars, not just solved/failed
Duolingo's lesson-complete screen shows how well you did (XP, accuracy,
"Perfect lesson"). Give each day **1–3 stars**: 3 = solved with ≤ 2 clues, 2 =
solved with ≤ 4, 1 = solved with all 5; 0 = not solved (still counts for the
streak). Stars feed:
- celebration size (below),
- a weekly "star total" and a monthly badge (ties into the M360 quests),
- the share grid (stars instead of coloured squares).

### 4. Celebrate by tier
Today every solve gets the same 20-particle confetti. Use ADR-197's two tiers:
- **Beat** for 1 star (light haptic, "Solved!").
- **Moment** for 3 stars: "Expert eye! Solved on clue 2", heavy haptic,
  `celebration.mp3` (Full mode), larger confetti, a stamp of the site landing in
  the passport (below).
- **Not solved:** no failure sound; a calm reveal ("Today's site was Petra")
  with the learning card first.
Show the **XP earned** and **streak +1** as the closing beat, then one next
step.

### 5. Turn each day into a memory: the Heritage Passport
Duolingo's progress feels real because it accumulates. Add a **Heritage
Passport**: every site you meet (solved or revealed) becomes a stamp with its
photo, stars and date; filter by region; count "52 sites discovered". Connect
it to Roavvy's core:
- **"You've been here!"** if the site is in a country you've visited (or within
  50 km of a trip's GPS): extra celebration and a link to that trip.
- **"Add to your wishlist"** for sites you haven't visited (future goal for the
  next-goal engine).
- Badges for regions completed in the passport (e.g. 10 sites in Asia-Pacific).

### 6. A better learning card
The result sheet is the "lesson". Lead with the photo and one memorable line
("Gray whales travel 10,000 km to calve in these lagoons"), then the facts.
Add **"Why it's World Heritage"** in plain words instead of "Criterion i",
and keep Learn more. One fact per day, short, like Duolingo's "Did you know".

### 7. Gentle difficulty rhythm
Add a `difficulty` (the client already reads one the server never writes) from
how famous the site is (Wikipedia page views or an editorial list). Run a week
rhythm: easier on Monday, hardest on Saturday, a famous "Sunday showcase".
Tell the player ("Saturday: tricky one!"). Duolingo keeps people in flow by
matching difficulty to the moment.

### 8. Clue quality guard rails
Gemini writes the clues. Add server checks before publishing:
- clues 1–3 must not contain the country, capital or site name (string check);
- each clue ≤ 140 characters; no pop-culture clue that only works for one
  culture as the *only* easy clue;
- a fallback that doesn't reveal the country at clue 3 (today it does);
- store a `clueAudit` flag and keep a small human review queue for the next
  7 days in the admin tools.

### 9. Tomorrow and missed days
- After finishing: **"Next site in 9h 12m"** countdown and a teaser ("Tomorrow:
  somewhere in Africa").
- **Practice archive**: play missed days for fun and stamps (no streak, no XP
  beyond the side-quest cap). Duolingo's practice hub keeps people playing
  without breaking the daily rhythm.

### 10. Stats that motivate
Add a **star distribution** (like Wordle's guess histogram), passport count,
best region, and "average clue solved". Rename "Current Streak" to "Days
played" when the habit flag is on (it no longer means solved days), and make the
30-day grid show stars (with shapes, not colour only).

### 11. One name, one voice
Use **"Heritage Daily"** everywhere (Play hub, Map chip, share, notifications,
stats) and a consistent friendly voice ("Today's site", "Expert eye!").
Remove habit-off duplicates once the flag ships.

### 12. Accessibility
Semantics for clue cards ("Clue 2 of 5: …"), the guess field, hot/cold chip
("Warm, 812 kilometres north-east"), grid and stars; Dynamic Type for clue text
and the guess row; Reduce Motion for slide-ins and chips; never colour-only.

## Suggested order

| Phase | Items | Size |
|---|---|---|
| Fix | H1–H8 | S–M |
| Flow | 1 how-to-play, 2 fair guessing, 9 countdown | M |
| Reward | 3 stars, 4 tiered celebration, 10 stats, 11 naming | M |
| Meaning | 5 Heritage Passport, 6 learning card | M–L |
| Content | 7 difficulty rhythm, 8 clue guard rails (server) | M |
| Later | 9 practice archive, localisation | M |

Measure (M352 analytics): play rate, solve rate by clue, star mix, reveal use,
share rate, D7 return, passport opens.
