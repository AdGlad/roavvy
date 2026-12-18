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

/// One visited UNESCO site, for placing heritage badges at the trip where the
/// site was first photographed (M327).
class JourneyHeritageVisit {
  const JourneyHeritageVisit({required this.firstSeen, required this.category});

  final DateTime firstSeen;

  /// `cultural`, `natural` or `mixed`.
  final String category;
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
    this.badgeCount = 0,
    this.recordCount = 0,
  });

  final int year;
  final int countryCount;
  final int continentCount;

  /// Badges placed in this year's section (phase 2 chip row, M334).
  final int badgeCount;

  /// Records placed in this year's section (phase 2 chip row, M335).
  final int recordCount;

  JourneySectionHeader copyWith({int? badgeCount, int? recordCount}) =>
      JourneySectionHeader(
        year: year,
        countryCount: countryCount,
        continentCount: continentCount,
        badgeCount: badgeCount ?? this.badgeCount,
        recordCount: recordCount ?? this.recordCount,
      );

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

/// Several back-to-back trips (gaps of a few days at most) across two or more
/// countries, shown as one card with a plain-language title (M334).
final class JourneyTripUnit extends JourneyItem {
  const JourneyTripUnit({
    required this.trips,
    required this.start,
    required this.end,
    required this.title,
  });

  /// Member trips, oldest first.
  final List<JourneyTrip> trips;
  final DateTime start;
  final DateTime end;
  final String title;

  bool get isNew => trips.any((t) => t.isNew);

  /// Distinct countries, in visiting order.
  List<String> get countryCodes {
    final out = <String>[];
    for (final t in trips) {
      final cc = t.trip.countryCode.toUpperCase();
      if (!out.contains(cc)) out.add(cc);
    }
    return out;
  }

  @override
  String get analyticsType => 'trip_unit';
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

/// Several achievements unlocked on the same trip (or day) collapsed into one
/// node (M327). At most one per year section.
final class JourneyCluster extends JourneyItem {
  const JourneyCluster(this.milestones);

  final List<JourneyMilestone> milestones;

  bool get isNew => milestones.any((m) => m.isNew);

  @override
  String get analyticsType => 'cluster';
}

/// A personal record node (M335): the current holder of one record, placed
/// at the trip that holds it (for a year record, that year's latest trip).
final class JourneyRecord extends JourneyItem {
  const JourneyRecord({
    required this.recordId,
    this.record,
    this.isNew = false,
  });

  final String recordId;

  /// The record itself; null only for the reserved id-only form.
  final PersonalRecord? record;

  /// True when the holder trip is a new find.
  final bool isNew;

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
  /// * [allAchievements] — place every unlocked category, with clusters
  ///   (M327, phase 1). Off: only country-count badges, as before.
  /// * [heritageVisits] — UNESCO first-seen dates, to place heritage badges.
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
    bool allAchievements = false,
    List<JourneyHeritageVisit> heritageVisits = const [],
    int? tripUnitGapDays,
    String Function(List<TripRecord> trips)? unitTitle,
    Map<String, PersonalRecord>? records,
    Map<String, SurpriseUnlock>? surprises,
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
    final pathItems =
        allAchievements
            ? buildJourneyItemsAllAchievements(
              trips: trips,
              unlockedAt: unlockedAt,
              newIds: newIds,
              heritageVisits: heritageVisits,
            )
            : buildJourneyItems(
              trips: trips,
              unlockedAt: unlockedAt,
              newIds: newIds,
            );
    var grouped =
        tripUnitGapDays == null
            ? pathItems
            : applyTripUnits(
              pathItems,
              gapDays: tripUnitGapDays,
              title: unitTitle ?? defaultTripUnitTitle,
            );
    if (records != null || surprises != null) {
      grouped = placeRecordsAndSurprises(
        grouped,
        records: records ?? const {},
        surprises: surprises ?? const {},
        newIds: newIds,
      );
    }
    return JourneyModel(
      trips: trips,
      items: [
        if (trips.isNotEmpty && goals != null && goals.isNotEmpty)
          JourneyNext.fromGoals(goals),
        ...grouped,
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

/// Phase 1 builder (M327): every unlocked achievement category on the path.
///
/// Placement, per achievement:
/// * the trip whose running totals first reach the target (countries,
///   continents, continent / region explorers, trips, passport stamps,
///   countries first visited in one year, UNESCO sites by first-seen date) —
///   used when the unlock time is missing or later than that trip, i.e. the
///   unlock was back-filled by a scan;
/// * otherwise [unlockedAt]: the latest trip that started on or before it;
/// * otherwise (no crossing trip and no date) the badge is left off.
///
/// Badges anchored to the same trip form a group; one badge is a
/// [JourneyMilestone], two or more a [JourneyCluster]. There is at most one
/// cluster per year: further multi-badge groups in that year merge into it,
/// placed at the latest such group, so trips stay the main line.
List<JourneyItem> buildJourneyItemsAllAchievements({
  required List<TripRecord> trips,
  required Map<String, DateTime?> unlockedAt,
  Set<String> newIds = const {},
  List<JourneyHeritageVisit> heritageVisits = const [],
}) {
  final sorted = [...trips]..sort((a, b) => a.startedOn.compareTo(b.startedOn));
  final unlocked = [
    for (final a in kAchievements)
      if (unlockedAt.containsKey(a.id)) a,
  ];
  final heritage = [...heritageVisits]
    ..sort((a, b) => a.firstSeen.compareTo(b.firstSeen));

  // ── Crossing trip per achievement ───────────────────────────────────────
  final crossing = <String, int>{}; // achievement id → index in sorted
  final codes = <String>{};
  final firstVisitsByYear = <int, int>{};
  var heritageIdx = 0;
  final heritageByCategory = <String, int>{};
  for (var i = 0; i < sorted.length; i++) {
    final t = sorted[i];
    final cc = t.countryCode.toUpperCase();
    if (codes.add(cc)) {
      firstVisitsByYear.update(
        t.startedOn.year,
        (n) => n + 1,
        ifAbsent: () => 1,
      );
    }
    final tripEnd = DateTime(
      t.endedOn.year,
      t.endedOn.month,
      t.endedOn.day + 1,
    );
    while (heritageIdx < heritage.length &&
        heritage[heritageIdx].firstSeen.isBefore(tripEnd)) {
      heritageByCategory.update(
        heritage[heritageIdx].category,
        (n) => n + 1,
        ifAbsent: () => 1,
      );
      heritageIdx++;
    }
    final progress = AchievementProgress.fromCountryCodes(
      codes,
      tripCount: i + 1,
      thisYearCount: firstVisitsByYear[t.startedOn.year] ?? 0,
      heritageCount: heritageIdx,
      heritageByCategory: heritageByCategory,
    );
    for (final a in unlocked) {
      if (crossing.containsKey(a.id)) continue;
      if (progress.remaining(a) == 0) crossing[a.id] = i;
    }
  }

  // ── Anchor each achievement to a trip index ─────────────────────────────
  int? byDate(DateTime d) {
    int? idx;
    for (var i = 0; i < sorted.length; i++) {
      if (!sorted[i].startedOn.isAfter(d)) idx = i;
    }
    return idx ?? (sorted.isEmpty ? null : 0);
  }

  final groups = <int, List<Achievement>>{}; // trip index → badges
  for (final a in unlocked) {
    final at = unlockedAt[a.id];
    final cross = crossing[a.id];
    int? anchor;
    if (cross != null && (at == null || at.isAfter(sorted[cross].endedOn))) {
      anchor = cross;
    } else if (at != null) {
      anchor = byDate(at);
    } else {
      anchor = cross;
    }
    if (anchor == null) continue;
    (groups[anchor] ??= []).add(a);
  }

  // ── At most one cluster per year ────────────────────────────────────────
  final clusterAt = <int, List<Achievement>>{}; // trip index → cluster badges
  final multiByYear = <int, List<int>>{};
  for (final e in groups.entries) {
    if (e.value.length >= 2) {
      (multiByYear[sorted[e.key].startedOn.year] ??= []).add(e.key);
    }
  }
  for (final idxs in multiByYear.values) {
    idxs.sort();
    final at = idxs.last;
    clusterAt[at] = [for (final i in idxs) ...groups[i]!];
    for (final i in idxs) {
      groups.remove(i);
    }
  }

  JourneyMilestone milestone(Achievement a) => JourneyMilestone(
    achievement: a,
    unlockedAt: unlockedAt[a.id],
    isNew: newIds.contains(a.id),
  );

  // ── Interleave ──────────────────────────────────────────────────────────
  final yearCountries = <int, Set<String>>{};
  final yearContinents = <int, Set<String>>{};
  for (final trip in sorted) {
    final y = trip.startedOn.year;
    final cc = trip.countryCode.toUpperCase();
    (yearCountries[y] ??= {}).add(cc);
    (yearContinents[y] ??= {}).add(kCountryContinent[cc] ?? 'Other');
  }
  final chronological = <JourneyItem>[];
  final seen = <String>{};
  int? lastYear;
  for (var i = 0; i < sorted.length; i++) {
    final trip = sorted[i];
    final year = trip.startedOn.year;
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
    final cc = trip.countryCode.toUpperCase();
    final isFirst = seen.add(cc);
    chronological.add(
      JourneyTrip(
        trip: trip,
        isFirstVisit: isFirst,
        runningUniqueCount: seen.length,
        isNew: newIds.contains(trip.id),
      ),
    );
    for (final a in groups[i] ?? const <Achievement>[]) {
      chronological.add(milestone(a));
    }
    final cluster = clusterAt[i];
    if (cluster != null) {
      chronological.add(
        JourneyCluster([for (final a in cluster) milestone(a)]),
      );
    }
  }
  return chronological.reversed.toList();
}

// ── Trip units (M334) ─────────────────────────────────────────────────────────

/// Default gap (days) between trips that still join one unit.
const kDefaultTripUnitGapDays = 3;

/// Splits [trips] into runs of back-to-back trips: each next trip starts at
/// most [gapDays] days after the run's latest end (overlaps join too).
/// Returns runs oldest first, each oldest first; single trips are runs of
/// one.
List<List<TripRecord>> groupTripRuns(
  Iterable<TripRecord> trips, {
  int gapDays = kDefaultTripUnitGapDays,
}) {
  final sorted = [...trips]..sort((a, b) {
    final c = a.startedOn.compareTo(b.startedOn);
    return c != 0 ? c : a.id.compareTo(b.id);
  });
  final runs = <List<TripRecord>>[];
  DateTime? runEnd;
  for (final t in sorted) {
    final startDay = DateTime(
      t.startedOn.year,
      t.startedOn.month,
      t.startedOn.day,
    );
    if (runEnd != null &&
        runs.isNotEmpty &&
        startDay.difference(runEnd).inDays <= gapDays) {
      runs.last.add(t);
    } else {
      runs.add([t]);
      runEnd = null;
    }
    final endDay = DateTime(t.endedOn.year, t.endedOn.month, t.endedOn.day);
    if (runEnd == null || endDay.isAfter(runEnd)) runEnd = endDay;
  }
  return runs;
}

/// Fallback unit title (tests, no generator): never a single country name.
String defaultTripUnitTitle(List<TripRecord> trips) {
  final n = {for (final t in trips) t.countryCode.toUpperCase()}.length;
  return '$n countries in a row';
}

/// Phase 2 (M334): folds runs of back-to-back trips across two or more
/// countries into one [JourneyTripUnit], placed where the run's newest trip
/// was. Runs within one country stay plain trip nodes. A year header left
/// with nothing in its section (a unit that crossed the new year) is
/// dropped. Headers also get their section's badge count.
List<JourneyItem> applyTripUnits(
  List<JourneyItem> items, {
  int gapDays = kDefaultTripUnitGapDays,
  String Function(List<TripRecord> trips) title = defaultTripUnitTitle,
}) {
  final tripItems = {
    for (final it in items)
      if (it is JourneyTrip) it.trip.id: it,
  };
  final runs = groupTripRuns(
    tripItems.values.map((t) => t.trip),
    gapDays: gapDays,
  );
  final unitOf = <String, int>{};
  final units = <JourneyTripUnit>[];
  for (final run in runs) {
    final countries = {for (final t in run) t.countryCode.toUpperCase()};
    if (countries.length < 2) continue;
    var end = run.first.endedOn;
    for (final t in run) {
      if (t.endedOn.isAfter(end)) end = t.endedOn;
    }
    for (final t in run) {
      unitOf[t.id] = units.length;
    }
    units.add(
      JourneyTripUnit(
        trips: [for (final t in run) tripItems[t.id]!],
        start: run.first.startedOn,
        end: end,
        title: title(run),
      ),
    );
  }

  final grouped = <JourneyItem>[];
  final emitted = <int>{};
  for (final it in items) {
    if (it is JourneyTrip) {
      final u = unitOf[it.trip.id];
      if (u != null) {
        if (emitted.add(u)) grouped.add(units[u]);
        continue;
      }
    }
    grouped.add(it);
  }

  return annotateSections(grouped);
}

/// Newest first, a year header closes the section made of the items above
/// it. Drops headers whose section is empty and sets each header's badge and
/// record counts (M334 chip row).
List<JourneyItem> annotateSections(List<JourneyItem> items) {
  final out = <JourneyItem>[];
  var sectionHasContent = false;
  var badges = 0;
  var records = 0;
  for (final it in items) {
    switch (it) {
      case JourneySectionHeader():
        if (sectionHasContent) {
          out.add(it.copyWith(badgeCount: badges, recordCount: records));
        }
        sectionHasContent = false;
        badges = 0;
        records = 0;
      case JourneyNext():
        out.add(it);
      case JourneyMilestone():
        badges++;
        sectionHasContent = true;
        out.add(it);
      case JourneyCluster(:final milestones):
        badges += milestones.length;
        sectionHasContent = true;
        out.add(it);
      case JourneyRecord():
        records++;
        sectionHasContent = true;
        out.add(it);
      default:
        sectionHasContent = true;
        out.add(it);
    }
  }
  return out;
}

// ── Records and surprise badges (M335) ────────────────────────────────────────

/// Phase 2 (M335): puts each current record holder ([JourneyRecord]) and
/// each unlocked surprise badge (a [JourneyMilestone]) on the path, just
/// after (above, newest first) the trip or unit holding its latest trip.
/// Ones whose trips are not on the path (filtered out, deleted) are left
/// off. Section counts are refreshed.
List<JourneyItem> placeRecordsAndSurprises(
  List<JourneyItem> items, {
  Map<String, PersonalRecord> records = const {},
  Map<String, SurpriseUnlock> surprises = const {},
  Set<String> newIds = const {},
}) {
  int? indexOfTrip(String id) {
    for (var i = 0; i < items.length; i++) {
      final it = items[i];
      if (it is JourneyTrip && it.trip.id == id) return i;
      if (it is JourneyTripUnit && it.trips.any((t) => t.trip.id == id)) {
        return i;
      }
    }
    return null;
  }

  final before = <int, List<JourneyItem>>{};
  // Records in PersonalRecordIds.all order, so a trip's records stack the
  // same way every time.
  final orderedRecords = [
    for (final id in PersonalRecordIds.all)
      if (records[id] != null) records[id]!,
    for (final r in records.values)
      if (!PersonalRecordIds.all.contains(r.id)) r,
  ];
  for (final r in orderedRecords) {
    if (r.tripIds.isEmpty) continue;
    final idx = indexOfTrip(r.tripIds.last);
    if (idx == null) continue;
    (before[idx] ??= []).add(
      JourneyRecord(
        recordId: r.id,
        record: r,
        isNew: newIds.contains(r.tripIds.last),
      ),
    );
  }
  for (final badge in kSurpriseBadges) {
    final s = surprises[badge.id];
    if (s == null || s.tripIds.isEmpty) continue;
    final idx = indexOfTrip(s.tripIds.last);
    if (idx == null) continue;
    (before[idx] ??= []).add(
      JourneyMilestone(
        achievement: badge,
        unlockedAt: s.unlockedAt,
        isNew: newIds.contains(s.tripIds.last),
      ),
    );
  }
  if (before.isEmpty) return items;
  final out = <JourneyItem>[];
  for (var i = 0; i < items.length; i++) {
    final extra = before[i];
    if (extra != null) out.addAll(extra.reversed);
    out.add(items[i]);
  }
  return annotateSections(out);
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

/// Applies the Journey filter bar (continent chips, "First visits").
///
/// * Trips are kept when they match.
/// * A multi-country unit keeps only its matching trips: two or more stay a
///   unit, one becomes a plain trip, none drops it.
/// * Milestones, clusters and records are placed directly above (newest
///   first) the trip or unit that earned them, so they follow that owner:
///   picking Europe hides "Africa Explorer" because its owner is an African
///   trip.
/// * Year headers with nothing left under them are dropped; the rest have
///   their country, continent, badge and record counts recomputed for what
///   is shown.
/// * The next-goal node always stays.
List<JourneyItem> filterJourneyItems(
  List<JourneyItem> items, {
  String? activeContinent,
  bool firstVisitOnly = false,
}) {
  if (activeContinent == null && !firstVisitOnly) return items;
  bool keep(JourneyTrip t) {
    final cc = t.trip.countryCode.toUpperCase();
    if (!_matchesContinent(cc, activeContinent)) return false;
    if (firstVisitOnly && !t.isFirstVisit) return false;
    return true;
  }

  // Walk oldest first so each owner (trip or unit) is seen before the
  // milestones, clusters and records stacked on it.
  final chrono = <JourneyItem>[];
  var ownerKept = false;
  for (final item in items.reversed) {
    switch (item) {
      case JourneyNext():
        chrono.add(item);
      case JourneySectionHeader():
        ownerKept = false;
        chrono.add(item);
      case JourneyTrip():
        ownerKept = keep(item);
        if (ownerKept) chrono.add(item);
      case JourneyTripUnit():
        final members = item.trips.where(keep).toList();
        ownerKept = members.isNotEmpty;
        if (members.length == 1) {
          chrono.add(members.single);
        } else if (members.length > 1) {
          chrono.add(
            members.length == item.trips.length
                ? item
                : JourneyTripUnit(
                  trips: members,
                  start: members.first.trip.startedOn,
                  end: members.last.trip.endedOn,
                  title: item.title,
                ),
          );
        }
      case JourneyMilestone() || JourneyCluster() || JourneyRecord():
        if (ownerKept) chrono.add(item);
    }
  }

  // Rebuild the year headers from what survived.
  final out = <JourneyItem>[];
  for (var i = 0; i < chrono.length; i++) {
    final item = chrono[i];
    if (item is! JourneySectionHeader) {
      out.add(item);
      continue;
    }
    final countries = <String>{};
    final continents = <String>{};
    var badges = 0;
    var records = 0;
    void addTrip(JourneyTrip t) {
      final cc = t.trip.countryCode.toUpperCase();
      countries.add(cc);
      continents.add(kCountryContinent[cc] ?? 'Other');
    }

    for (var j = i + 1; j < chrono.length; j++) {
      final next = chrono[j];
      if (next is JourneySectionHeader) break;
      switch (next) {
        case JourneyTrip():
          addTrip(next);
        case JourneyTripUnit():
          next.trips.forEach(addTrip);
        case JourneyMilestone():
          badges++;
        case JourneyCluster():
          badges += next.milestones.length;
        case JourneyRecord():
          records++;
        default:
          break;
      }
    }
    if (countries.isEmpty) continue;
    out.add(
      JourneySectionHeader(
        year: item.year,
        countryCount: countries.length,
        continentCount: continents.length,
        badgeCount: badges,
        recordCount: records,
      ),
    );
  }
  return out.reversed.toList();
}
