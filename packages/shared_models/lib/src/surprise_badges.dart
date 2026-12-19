import 'achievement.dart';
import 'personal_records.dart';
import 'trip_record.dart';

/// Stable ids for surprise badges (M335, ADR-197). Never change once shipped.
abstract final class SurpriseBadgeIds {
  static const newYearAbroad = 'surprise_new_year_abroad';
  static const threeCountriesOneDay = 'surprise_three_countries_one_day';
  static const islandHopper = 'surprise_island_hopper';
  static const samePlaceTenYears = 'surprise_same_place_ten_years';

  /// Prefix of the per-year "{year} in Travel" badge (M350, ADR-198 rule 7).
  static const yearInTravelPrefix = 'surprise_year_in_travel_';

  /// "{year} in Travel": earned by sharing that year's recap (M350).
  static String yearInTravel(int year) => '$yearInTravelPrefix$year';

  /// The year of a [yearInTravel] id, or null for any other id.
  static int? yearOfYearInTravel(String id) => id.startsWith(yearInTravelPrefix)
      ? int.tryParse(id.substring(yearInTravelPrefix.length))
      : null;

  /// Prefix of the monthly quest badge (M360, ADR-199).
  static const questMonthPrefix = 'surprise_quest_month_';

  /// The quest badge for [year]/[month], e.g. `surprise_quest_month_2026_12`.
  static String questMonth(int year, int month) =>
      '$questMonthPrefix${year}_${month.toString().padLeft(2, '0')}';

  /// The year and month of a [questMonth] id, or null for any other id.
  static ({int year, int month})? monthOfQuestMonth(String id) {
    if (!id.startsWith(questMonthPrefix)) return null;
    final parts = id.substring(questMonthPrefix.length).split('_');
    if (parts.length != 2) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (y == null || m == null || m < 1 || m > 12) return null;
    return (year: y, month: m);
  }

  /// Prefix of the Heritage Passport region badge (M375, ADR-200 §5).
  static const heritageRegionPrefix = 'surprise_heritage_region_';

  /// The region badge for UNESCO [region], e.g.
  /// `surprise_heritage_region_asia_and_the_pacific`.
  static String heritageRegion(String region) =>
      '$heritageRegionPrefix${heritageRegionSlug(region)}';

  /// The region slug of a [heritageRegion] id, or null for any other id.
  static String? slugOfHeritageRegion(String id) =>
      id.startsWith(heritageRegionPrefix)
          ? id.substring(heritageRegionPrefix.length)
          : null;
}

/// `Asia and the Pacific` → `asia_and_the_pacific`.
String heritageRegionSlug(String region) => region
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
    .replaceAll(RegExp(r'^_+|_+$'), '');

/// The five UNESCO regions, in passport order.
const List<String> kHeritageRegions = [
  'Africa',
  'Arab States',
  'Asia and the Pacific',
  'Europe and North America',
  'Latin America and the Caribbean',
];

/// The hidden Heritage Passport region badge (M375): 10 distinct sites met
/// in one UNESCO region in Heritage Daily. One per region, earned once.
/// Kept out of [kSurpriseBadges] because the daily game, not trips, earns it.
Achievement heritageRegionBadge(String region) => Achievement(
      id: SurpriseBadgeIds.heritageRegion(region),
      title: '$region Passport',
      description: 'Met 10 World Heritage sites in $region in Heritage Daily.',
      category: AchievementCategory.heritageSites,
      progressTarget: 10,
      hidden: true,
    );

/// The region badge for [id], or null when [id] is not one or the region is
/// not one of [kHeritageRegions].
Achievement? heritageRegionBadgeFor(String id) {
  final slug = SurpriseBadgeIds.slugOfHeritageRegion(id);
  if (slug == null) return null;
  for (final r in kHeritageRegions) {
    if (heritageRegionSlug(r) == slug) return heritageRegionBadge(r);
  }
  return null;
}

const _kMonthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// English month name for [month] (1–12).
String questMonthName(int month) => _kMonthNames[(month - 1) % 12];

/// The hidden monthly quest badge (M360, ADR-199): finishing every daily
/// quest on 10 days of one calendar month. One per month, earned once.
/// Kept out of [kSurpriseBadges] because quests, not trips, earn it.
Achievement questMonthBadge(int year, int month) => Achievement(
      id: SurpriseBadgeIds.questMonth(year, month),
      title: '${questMonthName(month)} Quester',
      description:
          'Finished your daily quests on 10 days in ${questMonthName(month)} $year.',
      category: AchievementCategory.thisYear,
      progressTarget: 10,
      hidden: true,
    );

/// The hidden "{year} in Travel" badge (M350, ADR-198 rule 7): one per year,
/// earned the first time that year's recap is shared. Kept out of
/// [kSurpriseBadges] because it is earned by sharing, not by trips.
Achievement yearInTravelBadge(int year) => Achievement(
      id: SurpriseBadgeIds.yearInTravel(year),
      title: '$year in Travel',
      description: 'Shared your $year in travel.',
      category: AchievementCategory.thisYear,
      progressTarget: 1,
      hidden: true,
    );

/// Hidden achievements, shown only once earned (M335).
///
/// Kept out of [kAchievements] so existing galleries, progress bars and the
/// count-based [AchievementEngine] are unchanged. The birthday badge from the
/// spec is omitted: Roavvy does not know the user's birthday.
///
/// Three of four (all but "same place, 10 years apart") can be earned with a
/// single journey.
const List<Achievement> kSurpriseBadges = [
  Achievement(
    id: SurpriseBadgeIds.newYearAbroad,
    title: 'New Year Abroad',
    description: 'Saw in the New Year on a trip.',
    category: AchievementCategory.trips,
    progressTarget: 1,
    hidden: true,
  ),
  Achievement(
    id: SurpriseBadgeIds.threeCountriesOneDay,
    title: 'Border Dash',
    description: 'Were in 3 countries on the same day.',
    category: AchievementCategory.trips,
    progressTarget: 3,
    hidden: true,
  ),
  Achievement(
    id: SurpriseBadgeIds.islandHopper,
    title: 'Island Hopper',
    description: 'Visited 3 island nations in one calendar year.',
    category: AchievementCategory.trips,
    progressTarget: 3,
    hidden: true,
  ),
  Achievement(
    id: SurpriseBadgeIds.samePlaceTenYears,
    title: 'Return Ticket',
    description: 'Went back to a country 10 years after your first visit.',
    category: AchievementCategory.trips,
    progressTarget: 10,
    hidden: true,
  ),
];

/// Sovereign island nations (ISO 3166-1 alpha-2) for the Island Hopper badge.
/// Deliberately small and conventional: states commonly called island
/// nations. Countries that share a large island with a neighbour across a
/// land border are left out (Haiti, Dominican Republic, Timor-Leste, Papua
/// New Guinea, Brunei), except the UK, Ireland and Indonesia, which are
/// conventionally counted. Australia is treated as a continent, not an island.
const Set<String> kIslandNations = {
  // Atlantic / Europe
  'IS', 'IE', 'GB', 'MT', 'CY', 'CV', 'ST',
  // Caribbean
  'AG', 'BS', 'BB', 'CU', 'DM', 'GD', 'JM', 'KN', 'LC', 'VC', 'TT',
  // Indian Ocean
  'MG', 'MU', 'SC', 'MV', 'KM', 'LK',
  // Asia
  'JP', 'PH', 'SG', 'TW', 'BH', 'ID',
  // Pacific / Oceania
  'NZ', 'FJ', 'KI', 'MH', 'FM', 'NR', 'PW', 'WS', 'SB', 'TO', 'TV',
  'VU',
};

/// One unlocked surprise badge with the date and trips that earned it.
class SurpriseUnlock {
  const SurpriseUnlock({
    required this.badgeId,
    required this.unlockedAt,
    required this.tripIds,
  });

  final String badgeId;

  /// When the qualifying moment happened (the earliest one, if several).
  final DateTime unlockedAt;

  /// Trips that satisfied the rule.
  final List<String> tripIds;

  @override
  bool operator ==(Object other) =>
      other is SurpriseUnlock &&
      other.badgeId == badgeId &&
      other.unlockedAt == unlockedAt &&
      other.tripIds.length == tripIds.length &&
      Iterable.generate(tripIds.length)
          .every((i) => other.tripIds[i] == tripIds[i]);

  @override
  int get hashCode => Object.hash(badgeId, unlockedAt, Object.hashAll(tripIds));

  @override
  String toString() => 'SurpriseUnlock($badgeId, $unlockedAt, $tripIds)';
}

/// Evaluates [kSurpriseBadges] against trips (M335, ADR-034: pure, offline).
///
/// Dateless trips (see [isDatedTrip]) are ignored. Each badge reports its
/// earliest qualifying moment, so the result is stable as history back-fills.
abstract final class SurpriseBadgeEngine {
  /// Unlocked badges keyed by badge id.
  ///
  /// [homeCountryCode], when known, excludes trips in that country from
  /// "New Year abroad". Roavvy has no home country today, so by default every
  /// trip counts as abroad.
  static Map<String, SurpriseUnlock> evaluate(
    Iterable<TripRecord> trips, {
    String? homeCountryCode,
  }) {
    final ordered = chronologicalTrips(trips);
    final out = <String, SurpriseUnlock>{};

    // New Year abroad: a trip covering 31 Dec and 1 Jan.
    for (final t in ordered) {
      if (t.countryCode == homeCountryCode) continue;
      if (t.endedOn.year > t.startedOn.year) {
        out[SurpriseBadgeIds.newYearAbroad] = SurpriseUnlock(
          badgeId: SurpriseBadgeIds.newYearAbroad,
          unlockedAt: DateTime.utc(t.startedOn.year + 1),
          tripIds: [t.id],
        );
        break;
      }
    }

    // Three countries in one day: border crossings happen at trip
    // boundaries, so a country is "on" a day when one of its trips starts or
    // ends that day.
    final byDay = <DateTime, Map<String, String>>{}; // day → country → trip
    for (final t in ordered) {
      for (final d in {calendarDate(t.startedOn), calendarDate(t.endedOn)}) {
        (byDay[d] ??= {}).putIfAbsent(t.countryCode, () => t.id);
      }
    }
    final days = byDay.keys.toList()..sort();
    for (final d in days) {
      final countries = byDay[d]!;
      if (countries.length >= 3) {
        out[SurpriseBadgeIds.threeCountriesOneDay] = SurpriseUnlock(
          badgeId: SurpriseBadgeIds.threeCountriesOneDay,
          unlockedAt: d,
          tripIds: countries.values.toList(),
        );
        break;
      }
    }

    // Island hopper: 3 distinct island nations in one calendar year. Unlocks
    // when the third island is reached, earliest year first.
    final islandsByYear = <int, Map<String, String>>{};
    SurpriseUnlock? island;
    for (final t in ordered) {
      if (!kIslandNations.contains(t.countryCode)) continue;
      for (final y in tripYears(t)) {
        final seen = islandsByYear[y] ??= {};
        if (seen.containsKey(t.countryCode)) continue;
        seen[t.countryCode] = t.id;
        if (seen.length == 3) {
          final jan1 = DateTime.utc(y);
          final at = t.startedOn.isBefore(jan1) ? jan1 : t.startedOn;
          if (island == null || at.isBefore(island.unlockedAt)) {
            island = SurpriseUnlock(
              badgeId: SurpriseBadgeIds.islandHopper,
              unlockedAt: at,
              tripIds: seen.values.toList(),
            );
          }
        }
      }
    }
    if (island != null) out[SurpriseBadgeIds.islandHopper] = island;

    // Same place, 10 years apart: a trip starting at least 10 calendar years
    // after the first trip to the same country.
    final firstVisit = <String, TripRecord>{};
    for (final t in ordered) {
      final first = firstVisit[t.countryCode];
      if (first == null) {
        firstVisit[t.countryCode] = t;
        continue;
      }
      final s = first.startedOn;
      final tenYearsOn = DateTime.utc(s.year + 10, s.month, s.day);
      if (!calendarDate(t.startedOn).isBefore(tenYearsOn)) {
        out[SurpriseBadgeIds.samePlaceTenYears] = SurpriseUnlock(
          badgeId: SurpriseBadgeIds.samePlaceTenYears,
          unlockedAt: t.startedOn,
          tripIds: [first.id, t.id],
        );
        break; // chronological, so this is the earliest qualifying return
      }
    }

    return out;
  }

  /// The "{year} in Travel" badges (M350) for the years whose recap was
  /// shared, keyed by badge id. [sharedAt] maps a year to its first share.
  /// They carry no trips: sharing, not travel, earns them.
  static Map<String, SurpriseUnlock> recapShareUnlocks(
    Map<int, DateTime> sharedAt,
  ) =>
      {
        for (final e in sharedAt.entries)
          SurpriseBadgeIds.yearInTravel(e.key): SurpriseUnlock(
            badgeId: SurpriseBadgeIds.yearInTravel(e.key),
            unlockedAt: e.value,
            tripIds: const [],
          ),
      };

  /// The Heritage Passport region badges (M375) earned, keyed by badge id.
  /// [reachedOn] maps a UNESCO region to the local date (`YYYY-MM-DD`) its
  /// 10th distinct site was met ([HeritagePassport.regionBadgeDates]).
  static Map<String, SurpriseUnlock> heritageRegionUnlocks(
    Map<String, String> reachedOn,
  ) {
    final out = <String, SurpriseUnlock>{};
    for (final e in reachedOn.entries) {
      final d = DateTime.tryParse(e.value);
      if (d == null) continue;
      final id = SurpriseBadgeIds.heritageRegion(e.key);
      out[id] = SurpriseUnlock(
        badgeId: id,
        unlockedAt: DateTime.utc(d.year, d.month, d.day),
        tripIds: const [],
      );
    }
    return out;
  }

  /// The monthly quest badges (M360) earned, keyed by badge id.
  /// [awardedAt] maps `YYYY-MM` to when that month's badge was earned.
  static Map<String, SurpriseUnlock> questMonthUnlocks(
    Map<String, DateTime> awardedAt,
  ) {
    final out = <String, SurpriseUnlock>{};
    for (final e in awardedAt.entries) {
      final parts = e.key.split('-');
      if (parts.length != 2) continue;
      final y = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      if (y == null || m == null || m < 1 || m > 12) continue;
      final id = SurpriseBadgeIds.questMonth(y, m);
      out[id] = SurpriseUnlock(
        badgeId: id,
        unlockedAt: e.value,
        tripIds: const [],
      );
    }
    return out;
  }
}
