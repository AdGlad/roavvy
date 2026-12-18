# M363: Badges screen

Part of [M355–M370](m355-m370-plan.md). ADR-199. Phase 3. Area: `apps/mobile_flutter`. Flag `ux_v3_progress`.

## UX
- **Badges** screen: header (count, newest), **Shelf** (unlocked, newest
  first), **Records** row (teal hexagons), **Surprises** row (hidden until
  earned), **Locked** grid by category with progress and "how to earn".
- **Badge detail sheet**: emblem, date earned, the trip it was earned on
  (link to Journey), **Share** (share-card engine), next badge in the series.
- Entry points: You header, Journey milestone/record taps, celebration
  moments ("See all badges"), achievement notifications.
- New-badge dot on the You tab until viewed.
- Start awarding reserved `recordSet` and `surpriseBadge` XP (M335 rules).

## Architecture
- Reuse `achievement_gallery.dart` cells; retire the unreachable
  `AchievementsScreen` (or turn it into this screen).

## Acceptance
- Every achievement reachable within 2 taps; share works for any unlocked
  badge; dot clears when seen.
