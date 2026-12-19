# M376: Difficulty rhythm and clue guard rails

Part of [M371–M378](m371-m378-plan.md). ADR-200. Area: `apps/functions`, tools, data. Server deploys: **dev first; prod needs owner approval.**

## Build
- **Difficulty 1–5** per site in `whs_sites.json` from an offline popularity
  score (e.g. Wikipedia page views snapshot) via a script; checked in.
- **Week rhythm** in the scheduler: Mon/Tue easier, Fri/Sat harder, Sunday
  showcase (difficulty 1–2 famous site); combined with M371 rotation rules.
- **Clue checks** before publishing: clues 1–3 contain no country, capital or
  site-name tokens (incl. aliases); ≤ 140 chars; type in the known set
  (map `cultural` → known type); regenerate up to 2 times, else a checked
  fallback that hides the country until clue 4.
- New fields on `daily_challenge/{date}`: `difficulty`, `hook` (one
  memorable line for M374), `clueAudit` (pass/fail reasons), `nextRegion`
  (teaser for M373).
- Admin: a script to list the next 7 days with audits for human review.

## Acceptance
- Unit tests for checks and rhythm; dev deploy generates a week that passes
  audits; no prod deploy without approval.
