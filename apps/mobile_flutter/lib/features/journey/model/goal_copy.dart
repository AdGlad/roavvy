// Copy for Journey next goals (M326, ADR-197).
//
// Calm, factual wording only: no urgency words ("SO CLOSE!", "hurry",
// "don't miss") on travel goals (plan, design principle 4).

import 'package:shared_models/shared_models.dart';

/// Unit for [g]'s remaining amount, singular or plural.
String goalUnit(NextGoal g, {required int count}) {
  final one = count == 1;
  if (g.kind == NextGoalKind.level) return 'XP';
  // M375 (heritage_v2): the Heritage wishlist goal.
  if (g.kind == NextGoalKind.wishlist) {
    return one ? 'wishlist site' : 'wishlist sites';
  }
  final a = g.achievement!;
  switch (a.category) {
    case AchievementCategory.countries:
      return one ? 'country' : 'countries';
    case AchievementCategory.continents:
      if (a.continentScope != null) {
        return one
            ? 'country in ${a.continentScope}'
            : 'countries in ${a.continentScope}';
      }
      if (a.regionScope != null) return one ? 'country' : 'countries';
      return one ? 'continent' : 'continents';
    case AchievementCategory.trips:
      return one ? 'trip' : 'trips';
    case AchievementCategory.thisYear:
      return one ? 'new country this year' : 'new countries this year';
    case AchievementCategory.heritageSites:
      final cat = AchievementProgress.heritageCategoryOf(a);
      final kind = cat == null ? '' : '$cat ';
      return one ? '${kind}UNESCO site' : '${kind}UNESCO sites';
  }
}

/// The bold next-node label, e.g. "2 more countries → Europe Explorer" or
/// "120 XP to Pathfinder".
String goalLabel(NextGoal g) {
  final n = g.remaining;
  if (g.kind == NextGoalKind.level) return '$n XP to ${g.title}';
  if (g.kind == NextGoalKind.wishlist) return g.title;
  return '$n more ${goalUnit(g, count: n)} → ${g.title}';
}

/// How to get there, for the goal sheet.
String goalHint(NextGoal g) {
  if (g.kind == NextGoalKind.level) {
    return 'Scan new photos, add dates to a trip or share your journey.';
  }
  if (g.kind == NextGoalKind.wishlist) {
    return 'Pick a World Heritage site you saved in your Heritage Passport '
        'and plan a trip there.';
  }
  final a = g.achievement!;
  switch (a.category) {
    case AchievementCategory.heritageSites:
      return 'Visit a UNESCO site, perhaps one in a country you have '
          'already been to.';
    case AchievementCategory.trips:
      return 'Scan new photos: older trips in your library count too.';
    case AchievementCategory.thisYear:
      return 'Visit a country you have not been to before this year.';
    case AchievementCategory.countries:
    case AchievementCategory.continents:
      return 'Scan new photos, or plan your next trip.';
  }
}
