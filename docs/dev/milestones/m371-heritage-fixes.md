# M371: Heritage Daily fixes

Part of [M371–M378](m371-m378-plan.md). ADR-200. Area: `apps/mobile_flutter`, `apps/functions`. App fixes: no flag. Server: deploy to dev only.

1. **H1 id matching:** the autocomplete pick carries the site id; correct only
   when ids match (`challenge/guess_normalizer.dart:34-39` containment rule
   removed). Test the 8 known false-correct pairs.
2. **H2 region filter** defaults to "All regions" (`daily_challenge_screen.dart:400,698`).
3. **H3 reveals** stored separately from guesses; "N wrong guesses" and Avg
   Guesses count real guesses only (`:1141,1303`, stats `:137`); migrate history.
4. **H4 spoiler-free share card** (`play/game_share_card.dart:194-209`).
5. **H5** no hot/cold when the guessed site can't be located (notifier `:282`).
6. **H6** puzzle number from the local date (`:1086`); fix "UTC" doc in
   `shared_models/lib/src/daily_challenge.dart:24`.
7. **H7 server rotation** (`dailyChallenge.ts:44-63,312-334`): seeded shuffle,
   no same country within 14 days, no same region on consecutive days;
   existing published days unchanged. Unit tests; deploy to dev.
8. **H8** clue chime respects Celebrations mode (`:303`); Semantics labels on
   clue cards, guess field, hot/cold chip; Reduce Motion for slide-ins.

## Acceptance
- No false-correct pair passes; share card shows no answer; rotation test over
  365 days meets the rules; dev function deployed and a day generated.
