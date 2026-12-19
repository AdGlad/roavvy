import 'achievement.dart';
import 'continent_map.dart';
import 'continent_subregion_map.dart';

/// The counts an achievement's progress is measured against (M326).
///
/// Shared by the Stats "To Unlock" carousel and the Journey next-goal engine
/// so both screens show the same numbers. Mirrors the rules in
/// [AchievementEngine.evaluate] (ADR-034): pure, offline, no I/O.
class AchievementProgress {
  const AchievementProgress({
    this.countryCount = 0,
    this.continentCount = 0,
    this.tripCount = 0,
    this.thisYearCount = 0,
    this.heritageCount = 0,
    this.continentCountryCounts = const {},
    this.regionCountryCounts = const {},
    this.heritageByCategory = const {},
  });

  /// Builds the snapshot from the visited country codes, deriving the
  /// continent, per-continent and per-region counts.
  factory AchievementProgress.fromCountryCodes(
    Iterable<String> countryCodes, {
    int tripCount = 0,
    int thisYearCount = 0,
    int heritageCount = 0,
    Map<String, int> heritageByCategory = const {},
  }) {
    final codes = {for (final c in countryCodes) c.toUpperCase()};
    final continents = <String, int>{};
    final regions = <String, int>{};
    for (final c in codes) {
      final continent = kCountryContinent[c];
      if (continent != null) {
        continents[continent] = (continents[continent] ?? 0) + 1;
      }
      final region = kCountrySubRegion[c];
      if (region != null) regions[region] = (regions[region] ?? 0) + 1;
    }
    return AchievementProgress(
      countryCount: codes.length,
      continentCount: continents.length,
      tripCount: tripCount,
      thisYearCount: thisYearCount,
      heritageCount: heritageCount,
      continentCountryCounts: continents,
      regionCountryCounts: regions,
      heritageByCategory: heritageByCategory,
    );
  }

  static const empty = AchievementProgress();

  final int countryCount;
  final int continentCount;
  final int tripCount;
  final int thisYearCount;
  final int heritageCount;

  /// Continent name ([kCountryContinent] value) → visited country count.
  final Map<String, int> continentCountryCounts;

  /// Sub-region key ([kCountrySubRegion] value) → visited country count.
  final Map<String, int> regionCountryCounts;

  /// UNESCO category (`cultural`, `natural`, `mixed`) → visited site count.
  final Map<String, int> heritageByCategory;

  /// The user's current value for [a], in the same unit as
  /// [Achievement.progressTarget].
  int current(Achievement a) {
    switch (a.category) {
      case AchievementCategory.countries:
        return countryCount;
      case AchievementCategory.continents:
        if (a.continentScope != null) {
          return continentCountryCounts[a.continentScope] ?? 0;
        }
        if (a.regionScope != null) {
          return regionCountryCounts[a.regionScope] ?? 0;
        }
        return continentCount;
      case AchievementCategory.trips:
        // Passport targets are already expressed in trips (stamps ≈ trips × 2).
        return tripCount;
      case AchievementCategory.thisYear:
        return thisYearCount;
      case AchievementCategory.heritageSites:
        final cat = heritageCategoryOf(a);
        return cat == null ? heritageCount : (heritageByCategory[cat] ?? 0);
    }
  }

  /// How many more units [a] needs (0 when the target is met).
  int remaining(Achievement a) {
    final r = a.progressTarget - current(a);
    return r < 0 ? 0 : r;
  }

  /// Progress towards [a] as 0.0–1.0.
  double fraction(Achievement a) {
    if (a.progressTarget <= 0) return 1.0;
    final f = current(a) / a.progressTarget;
    return f < 0 ? 0.0 : (f > 1 ? 1.0 : f);
  }

  /// The highest value [a]'s counter can ever reach, or null when unbounded
  /// in practice (trips, heritage sites). Used to drop impossible goals.
  static int? ceiling(Achievement a) {
    switch (a.category) {
      case AchievementCategory.countries:
        return 195;
      case AchievementCategory.continents:
        if (a.continentScope != null) {
          return kCountryContinent.values
              .where((c) => c == a.continentScope)
              .length;
        }
        if (a.regionScope != null) {
          return kCountrySubRegion.values
              .where((r) => r == a.regionScope)
              .length;
        }
        return 6;
      case AchievementCategory.thisYear:
        return 195;
      case AchievementCategory.trips:
      case AchievementCategory.heritageSites:
        return null;
    }
  }

  /// `natural` / `cultural` / `mixed` for the per-category UNESCO badges;
  /// null for the plain site-count badges.
  static String? heritageCategoryOf(Achievement a) => switch (a.id) {
        'whs_natural_1' => 'natural',
        'whs_cultural_1' => 'cultural',
        'whs_mixed_1' => 'mixed',
        _ => null,
      };
}
