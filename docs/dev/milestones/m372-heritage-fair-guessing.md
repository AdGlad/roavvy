# M372: First-run tips and fair guessing

Part of [M371–M378](m371-m378-plan.md). ADR-200. Area: `apps/mobile_flutter`, `packages/shared_models`, data. Flag `heritage_v2`.

## UX
- **First-run coach marks** on the real puzzle (3 steps: "Clue 1 of 5",
  "Type any World Heritage site", "Wrong guesses show how far you are and
  unlock the next clue"); skippable; never again; "?" in the header replays.
- **Search:** accent/typo tolerant, exact-start first, alias names (local and
  common names) shown as "Machu Picchu · Historic Sanctuary of…".
- **Right country:** a wrong site in the right country shows a teal chip
  "Right country! 140 km away" (not solved, still uses the guess).
- **Free reveals:** "Reveal clue" no longer uses a guess; it lowers stars
  (M373). Guesses stay at 5.

## Architecture
- Alias table in `whs_sites.json` (`aliases: []`) built by a one-off script
  from public data; shared matcher uses ids + aliases.

## Acceptance
- Alias and typo searches find the site; right-country chip logic tested;
  reveals don't change guesses left; coach marks once.
