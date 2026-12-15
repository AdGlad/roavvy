# M289: Achievements

Part of [M283–M292](m283-m292-plan.md). ADR-191. Area: `apps/web_marketing/src/me/pages/Achievements.tsx`.

## Design
- **Header:** "29 of 54 unlocked", with a progress ring.
- **Grid by category** (the catalogue's categories). Each card shows:
  - a badge (an icon glyph or SVG shape, not a photo);
  - the title and description;
  - for unlocked ones: the date unlocked;
  - for locked ones: progress where computable ("12 / 25 countries"),
    otherwise "Keep exploring".
- **Filter:** All · Unlocked · Locked.
- **Sort:** unlocked first, then by closeness to unlocking.
- **Recently unlocked** (the last 5) at the top.

## Data
- Titles, descriptions and rules come from the generated
  `achievements.json` (M285), never hand-written.
- Unlocked = docs in `unlocked_achievements`. An unknown id (from a newer
  app) shows "New achievement" with its date.

## Acceptance
- The unlocked set equals the app's. Locked progress agrees with the app's
  progress where the app shows it.
