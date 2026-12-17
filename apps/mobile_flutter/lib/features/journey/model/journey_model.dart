// Pure-Dart model for the Journey path (M325, ADR-197).
//
// No Flutter imports: the screen, the painter, the (later) reveal and the
// unit tests all read the same `List<JourneyItem>`.

import 'package:shared_models/shared_models.dart';

// ── Inputs ────────────────────────────────────────────────────────────────────

/// One unlocked achievement, as stored by `AchievementRepository.loadAllRows`.
///
/// [unlockedAt] is null when only the id is known (e.g. the screen has the id
/// set but the rows have not loaded yet).
class JourneyUnlock {
  const JourneyUnlock(this.achievementId, {this.unlockedAt});

  final String achievementId;
  final DateTime? unlockedAt;
}

/// The slice of the user's XP state the path needs. Mirrors `XpState` without
/// importing the app layer, so this file stays pure Dart.
class JourneyXp {
  const JourneyXp({
    required this.totalXp,
    required this.level,
    required this.levelLabel,
    required this.progressFraction,
    required this.xpToNextLevel,
  });

  final int totalXp;
  final int level;
  final String levelLabel;
  final double progressFraction;
  final int xpToNextLevel;

  static const zero = JourneyXp(
    totalXp: 0,
    level: 1,
    levelLabel: '',
    progressFraction: 0,
    xpToNextLevel: 0,
  );
}

// ── Items ─────────────────────────────────────────────────────────────────────

/// One node (or header) on the Journey path.
///
/// Types emitted today: [JourneySectionHeader], [JourneyTrip],
/// [JourneyMilestone]. [JourneyNext], [JourneyCluster] and [JourneyRecord] are
/// declared now so later milestones (M326 next node, M327 clusters, records)
/// can add them without reshaping every `switch`; the builder does not emit
/// them yet.
sealed class JourneyItem {
  const JourneyItem();

  /// Stable analytics name for this item type (no ids or place data).
  String get analyticsType;
}

/// The single forward goal at the top of the path (M326).
///
/// Emitted only with Journey v2 phase 1 on, when there are trips and at least
/// one goal. [goal] is the top-ranked goal; [alternatives] are the next few
/// for the goal sheet.
final class JourneyNext extends JourneyItem {
  const JourneyNext({
    required this.goalId,
    required this.progress,
    this.goal,
    this.alternatives = const [],
  });

  JourneyNext.fromGoals(List<NextGoal> goals)
    : goalId = goals.first.id,
      progress = goals.first.progress,
      goal = goals.first,
      alternatives = goals.skip(1).take(3).toList();

  final String goalId;

  /// 0.0–1.0.
  final double progress;

  final NextGoal? goal;
  final List<NextGoal> alternatives;

  @override
  String get analyticsType => 'next';
}

/// A year header: "2026 · 6 countries · 2 continents".
final class JourneySectionHeader extends JourneyItem {
  const JourneySectionHeader({
    required this.year,
    required this.countryCount,
    required this.continentCount,
  });

  final int year;
  final int countryCount;
  final int continentCount;

  @override
  String get analyticsType => 'section_header';
}

/// One trip node.
final class JourneyTrip extends JourneyItem {
  const JourneyTrip({
    required this.trip,
    required this.isFirstVisit,
    required this.runningUniqueCount,
    this.isNew = false,
  });

  final TripRecord trip;

  /// True when this is the chronologically first trip to its country.
  final bool isFirstVisit;

  /// Distinct countries visited up to and including this trip.
  final int runningUniqueCount;

  /// True when this trip has not been shown on Journey before.
  final bool isNew;

  @override
  String get analyticsType => 'trip';
}

/// One achievement node, placed where its threshold was crossed.
final class JourneyMilestone extends JourneyItem {
  const JourneyMilestone({
    required this.achievement,
    this.unlockedAt,
    this.isNew = false,
  });

  final Achievement achievement;
  final DateTime? unlockedAt;
  final bool isNew;

  @override
  String get analyticsType => 'milestone';
}

/// Several achievements collapsed into one node (reserved, M327).
final class JourneyCluster extends JourneyItem {
  const JourneyCluster(this.milestones);

  final List<JourneyMilestone> milestones;

  @override
  String get analyticsType => 'cluster';
}

/// A personal record node (reserved).
final class JourneyRecord extends JourneyItem {
  const JourneyRecord({required this.recordId});

  final String recordId;

  @override
  String get analyticsType => 'record';
}

// ── Stats ─────────────────────────────────────────────────────────────────────

/// Header stats for the Journey screen.
class JourneyStats {
  const JourneyStats({
    required this.countryCount,
    required this.visitedContinents,
    required this.sinceYear,
  });

  final int countryCount;
  final Set<String> visitedContinents;
  final int sinceYear;
}

// ── Model ─────────────────────────────────────────────────────────────────────

/// A snapshot of the whole Journey path.
class JourneyModel {
  const JourneyModel({
    required this.trips,
    required this.items,
    required this.stats,
    required this.xp,
    required this.heritageSiteCount,
    required this.newIds,
  });

  /// Source trips, in repository order.
  final List<TripRecord> trips;

  /// Path items, newest first (top of screen).
  final List<JourneyItem> items;

  final JourneyStats stats;
  final JourneyXp xp;
  final int heritageSiteCount;

  /// Trip and achievement ids not yet seen on Journey.
  final Set<String> newIds;

  bool get isEmpty => trips.isEmpty;

  /// Builds the model.
  ///
  /// * [seenIds] — ids already shown on Journey; `null` means "unknown", in
  ///   which case nothing is flagged new.
  /// * [now] — used only for [JourneyStats.sinceYear] when there are no trips.
  /// * [goals] — ranked next goals (M326, `NextGoalEngine.rank`). When given
  ///   and there are trips, a [JourneyNext] heads the path. Callers pass it
  ///   only with Journey v2 phase 1 on.
  static JourneyModel build({
    required List<TripRecord> trips,
    required Iterable<JourneyUnlock> unlocks,
    JourneyXp xp = JourneyXp.zero,
    int heritageSiteCount = 0,
    Set<String>? seenIds,
    DateTime? now,
    List<NextGoal>? goals,
  }) {
    final unlockedAt = <String, DateTime?>{
      for (final u in unlocks) u.achievementId: u.unlockedAt,
    };
    final newIds = <String>{};
    if (seenIds != null) {
      for (final t in trips) {
        if (!seenIds.contains(t.id)) newIds.add(t.id);
      }
      for (final id in unlockedAt.keys) {
        if (!seenIds.contains(id)) newIds.add(id);
      }
    }
    final pathItems = buildJourneyItems(
      trips: trips,
      unlockedAt: unlockedAt,
      newIds: newIds,
    );
    return JourneyModel(
      trips: trips,
      items: [
        if (trips.isNotEmpty && goals != null && goals.isNotEmpty)
          JourneyNext.fromGoals(goals),
        ...pathItems,
      ],
      stats: computeJourneyStats(trips, now: now),
      xp: xp,
      heritageSiteCount: heritageSiteCount,
      newIds: newIds,
    );
  }
}

/// Builds the interleaved list of year headers + trips + achievement
/// milestones, newest item first (top of screen).
///
/// Moved verbatim from `travel_timeline_screen.dart` (M325):
/// * trips are walked oldest first to track the running unique-country count;
/// * a year header is injected whenever the year changes;
/// * unlocked `countries` achievements are placed right after the trip whose
///   running count first reaches their threshold.
List<JourneyItem> buildJourneyItems({
  required List<TripRecord> trips,
  required Map<String, DateTime?> unlockedAt,
  Set<String> newIds = const {},
}) {
  // Work chronologically (oldest first) to track running unique-country count.
  final sorted = [...trips]..sort((a, b) => a.startedOn.compareTo(b.startedOn));

  final seen = <String>{};
  final chronological = <JourneyItem>[];

  // Country achievements sorted by threshold ascending.
  final countryAchievements =
      kAchievements
          .where(
            (a) =>
                a.category == AchievementCategory.countries &&
                unlockedAt.containsKey(a.id),
          )
          .toList()
        ..sort((a, b) => a.progressTarget.compareTo(b.progressTarget));

  // Precompute per-year stats for headers.
  final yearCountries = <int, Set<String>>{};
  final yearContinents = <int, Set<String>>{};
  for (final trip in sorted) {
    final y = trip.startedOn.year;
    final cc = trip.countryCode.toUpperCase();
    (yearCountries[y] ??= {}).add(cc);
    (yearContinents[y] ??= {}).add(kCountryContinent[cc] ?? 'Other');
  }

  int nextAchIdx = 0;
  int? lastYear;

  for (final trip in sorted) {
    final cc = trip.countryCode.toUpperCase();
    final year = trip.startedOn.year;

    // Inject a year header whenever the year changes.
    if (year != lastYear) {
      chronological.add(
        JourneySectionHeader(
          year: year,
          countryCount: yearCountries[year]?.length ?? 0,
          continentCount: yearContinents[year]?.length ?? 0,
        ),
      );
      lastYear = year;
    }

    final isFirst = !seen.contains(cc);
    if (isFirst) seen.add(cc);
    final runningCount = seen.length;

    chronological.add(
      JourneyTrip(
        trip: trip,
        isFirstVisit: isFirst,
        runningUniqueCount: runningCount,
        isNew: newIds.contains(trip.id),
      ),
    );

    // Flush any achievement milestones just crossed.
    while (nextAchIdx < countryAchievements.length &&
        runningCount >= countryAchievements[nextAchIdx].progressTarget) {
      final a = countryAchievements[nextAchIdx];
      chronological.add(
        JourneyMilestone(
          achievement: a,
          unlockedAt: unlockedAt[a.id],
          isNew: newIds.contains(a.id),
        ),
      );
      nextAchIdx++;
    }
  }

  // Newest at top.
  return chronological.reversed.toList();
}

/// Header stats: distinct countries, visited continents and earliest year.
JourneyStats computeJourneyStats(List<TripRecord> trips, {DateTime? now}) {
  final countries = <String>{};
  final continents = <String>{};
  int earliest = (now ?? DateTime.now()).year;
  for (final t in trips) {
    final cc = t.countryCode.toUpperCase();
    countries.add(cc);
    final c = kCountryContinent[cc];
    if (c != null) continents.add(c);
    if (t.startedOn.year < earliest) earliest = t.startedOn.year;
  }
  return JourneyStats(
    countryCount: countries.length,
    visitedContinents: continents,
    sinceYear: earliest,
  );
}

// ── Filters ───────────────────────────────────────────────────────────────────

bool _matchesContinent(String countryCode, String? activeContinent) {
  if (activeContinent == null) return true;
  final continent = kCountryContinent[countryCode.toUpperCase()];
  if (activeContinent == 'Americas') {
    return continent == 'North America' || continent == 'South America';
  }
  return continent == activeContinent;
}

/// Applies the Journey filter bar. Only trip nodes are filtered; headers and
/// milestones always stay.
List<JourneyItem> filterJourneyItems(
  List<JourneyItem> items, {
  String? activeContinent,
  bool firstVisitOnly = false,
}) {
  if (activeContinent == null && !firstVisitOnly) return items;
  return items.where((item) {
    if (item is JourneyTrip) {
      final cc = item.trip.countryCode.toUpperCase();
      if (!_matchesContinent(cc, activeContinent)) return false;
      if (firstVisitOnly && !item.isFirstVisit) return false;
      return true;
    }
    return true;
  }).toList();
}
