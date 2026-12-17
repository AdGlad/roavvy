import 'personal_records.dart' show chronologicalTrips;
import 'region_visit.dart';
import 'trip_record.dart';

/// One calendar year of travel seasons (M340, ADR-197).
///
/// A year *has a new place* when the user went somewhere for the first time
/// that year: a country never visited before, or (when region data is
/// supplied) a first-time region. A year without one is simply marked ○.
/// Nothing is ever taken away for it.
class SeasonYear {
  const SeasonYear({
    required this.year,
    required this.newCountryCodes,
    this.newRegionCodes = const [],
    this.isOpen = false,
  });

  final int year;

  /// Countries first visited this year, in first-visit order.
  final List<String> newCountryCodes;

  /// ISO 3166-2 regions first visited this year (any country), sorted.
  final List<String> newRegionCodes;

  /// True for the current calendar year: it is still open, so a year with no
  /// new place yet is "not yet", not a ○.
  final bool isOpen;

  /// True when at least one new country or region was visited this year.
  bool get hasNewPlace =>
      newCountryCodes.isNotEmpty || newRegionCodes.isNotEmpty;

  /// The marker shown beside the year: ● with a new place, ○ without.
  String get marker => hasNewPlace ? '●' : '○';

  @override
  bool operator ==(Object other) =>
      other is SeasonYear &&
      other.year == year &&
      other.isOpen == isOpen &&
      _listEquals(other.newCountryCodes, newCountryCodes) &&
      _listEquals(other.newRegionCodes, newRegionCodes);

  @override
  int get hashCode => Object.hash(
    year,
    isOpen,
    Object.hashAll(newCountryCodes),
    Object.hashAll(newRegionCodes),
  );

  @override
  String toString() =>
      'SeasonYear($year ${hasNewPlace ? 'new' : 'none'}, '
      'countries: $newCountryCodes, regions: $newRegionCodes'
      '${isOpen ? ', open' : ''})';
}

/// "N of the last M years" summary.
class SeasonWindow {
  const SeasonWindow({required this.yearsWithNewPlace, required this.years});

  /// N: years in the window with a new place.
  final int yearsWithNewPlace;

  /// M: years in the window.
  final int years;

  @override
  bool operator ==(Object other) =>
      other is SeasonWindow &&
      other.yearsWithNewPlace == yearsWithNewPlace &&
      other.years == years;

  @override
  int get hashCode => Object.hash(yearsWithNewPlace, years);

  @override
  String toString() => 'SeasonWindow($yearsWithNewPlace of $years)';
}

/// Travel seasons for a user: every year from their first dated trip to the
/// current year, with run counts.
///
/// There is deliberately no "broken" or "lost" state (ADR-197 principle 4):
/// a year with no new place is only marked, and [currentRun] simply counts
/// again from the next year that has one.
class TravelSeasons {
  const TravelSeasons({
    required this.years,
    required this.currentRun,
    required this.bestRun,
    required this.lastYears,
  });

  /// No dated trips yet.
  static const empty = TravelSeasons(
    years: [],
    currentRun: 0,
    bestRun: 0,
    lastYears: SeasonWindow(yearsWithNewPlace: 0, years: 0),
  );

  /// Oldest first; contiguous from the first travel year to the current year.
  final List<SeasonYear> years;

  /// Years in a row with a new place, ending at the most recent counted year.
  /// The current (open) year counts once it has a new place; until then the
  /// run ends at last year, so January never reads as a gap.
  final int currentRun;

  /// Longest run of consecutive years with a new place.
  final int bestRun;

  /// The "N of the last M years" summary (see [TravelSeasonsEngine.compute]).
  final SeasonWindow lastYears;

  bool get isEmpty => years.isEmpty;

  /// The season for [year], or null when outside [years].
  SeasonYear? yearOf(int year) {
    for (final y in years) {
      if (y.year == year) return y;
    }
    return null;
  }

  @override
  String toString() =>
      'TravelSeasons(run: $currentRun, best: $bestRun, '
      '$lastYears, years: $years)';
}

/// Pure travel-seasons rules (M340, ADR-197, ADR-034).
///
/// Rules:
/// - A trip belongs to the calendar year of its [TripRecord.startedOn]
///   (a trip over New Year counts in the year it began).
/// - Dateless trips (epoch sentinel, end before start) and trips starting
///   after `now` are ignored. Manual and inferred trips count alike.
/// - A country is new in the year of its earliest counted trip.
/// - When [regionVisits] are supplied, a region is new in the start year of
///   the earliest counted trip it belongs to; visits whose trip is not
///   counted are ignored.
/// - Years run from the first counted trip's year to `now.year`; years with
///   no trips at all are included and marked ○.
abstract final class TravelSeasonsEngine {
  /// Default window for "N of the last M years".
  static const defaultWindow = 5;

  static TravelSeasons compute(
    Iterable<TripRecord> trips, {
    Iterable<RegionVisit> regionVisits = const [],
    DateTime? now,
    int window = defaultWindow,
  }) {
    final today = now ?? DateTime.now();
    final counted = chronologicalTrips(
      trips,
    ).where((t) => !t.startedOn.isAfter(today));
    final ordered = counted.toList();
    if (ordered.isEmpty) return TravelSeasons.empty;

    final firstYear = ordered.first.startedOn.year;
    final lastYear = today.year < firstYear ? firstYear : today.year;

    final newCountries = <int, List<String>>{};
    final seenCountries = <String>{};
    final tripYear = <String, int>{};
    for (final t in ordered) {
      final y = t.startedOn.year;
      tripYear[t.id] = y;
      if (seenCountries.add(t.countryCode)) {
        (newCountries[y] ??= []).add(t.countryCode);
      }
    }

    final regionFirstYear = <String, int>{};
    for (final v in regionVisits) {
      final y = tripYear[v.tripId];
      if (y == null) continue;
      final prev = regionFirstYear[v.regionCode];
      if (prev == null || y < prev) regionFirstYear[v.regionCode] = y;
    }
    final newRegions = <int, List<String>>{};
    regionFirstYear.forEach((code, y) => (newRegions[y] ??= []).add(code));

    final years = <SeasonYear>[
      for (var y = firstYear; y <= lastYear; y++)
        SeasonYear(
          year: y,
          newCountryCodes: List.unmodifiable(newCountries[y] ?? const []),
          newRegionCodes: List.unmodifiable(
            (newRegions[y] ?? <String>[])..sort(),
          ),
          isOpen: y == today.year,
        ),
    ];

    // Years that count towards runs and the window: an open year only once
    // it has a new place.
    final settled = [
      for (final y in years)
        if (!y.isOpen || y.hasNewPlace) y,
    ];

    var best = 0;
    var run = 0;
    for (final y in settled) {
      run = y.hasNewPlace ? run + 1 : 0;
      if (run > best) best = run;
    }
    final current = run;

    final m = window < 1 ? 1 : window;
    final tail = settled.length > m
        ? settled.sublist(settled.length - m)
        : settled;

    return TravelSeasons(
      years: List.unmodifiable(years),
      currentRun: current,
      bestRun: best,
      lastYears: SeasonWindow(
        yearsWithNewPlace: tail.where((y) => y.hasNewPlace).length,
        years: tail.length,
      ),
    );
  }
}

/// An optional seasonal goal: "[targetNewCountries] new countries in [year]".
///
/// Missing it carries no penalty; the year-end result just reports how far
/// the user got.
class SeasonGoal {
  const SeasonGoal({required this.year, required this.targetNewCountries})
    : assert(targetNewCountries > 0);

  final int year;
  final int targetNewCountries;

  @override
  bool operator ==(Object other) =>
      other is SeasonGoal &&
      other.year == year &&
      other.targetNewCountries == targetNewCountries;

  @override
  int get hashCode => Object.hash(year, targetNewCountries);

  @override
  String toString() => 'SeasonGoal($targetNewCountries in $year)';
}

/// Progress towards a [SeasonGoal].
class SeasonGoalProgress {
  const SeasonGoalProgress({
    required this.goal,
    required this.newCountries,
    required this.isYearOver,
  });

  /// Progress for [goal] from [seasons] as of [now].
  factory SeasonGoalProgress.of(
    SeasonGoal goal,
    TravelSeasons seasons, {
    DateTime? now,
  }) {
    final today = now ?? DateTime.now();
    return SeasonGoalProgress(
      goal: goal,
      newCountries: seasons.yearOf(goal.year)?.newCountryCodes.length ?? 0,
      isYearOver: today.year > goal.year,
    );
  }

  final SeasonGoal goal;

  /// New countries so far in the goal year.
  final int newCountries;

  /// True once the goal year has ended: show the year-end result.
  final bool isYearOver;

  bool get isReached => newCountries >= goal.targetNewCountries;

  /// 0..1 for the progress arc.
  double get fraction => (newCountries / goal.targetNewCountries).clamp(0, 1);
}

/// Copy for travel seasons. Positive framing only: nothing here may speak of
/// losing, breaking or a streak (ADR-197 principle 4; copy test enforces it).
abstract final class SeasonsCopy {
  /// "4 of the last 5 years". A one-year or empty window reads naturally
  /// instead of "1 of the last 1 years".
  static String lastYears(SeasonWindow w) {
    if (w.years == 0) return 'Your first season starts with your next trip';
    if (w.years == 1) {
      return w.yearsWithNewPlace == 1
          ? 'A new place this year'
          : 'Your next new place starts a season';
    }
    return '${w.yearsWithNewPlace} of the last ${w.years} years';
  }

  /// "3 years in a row with a new place".
  static String run(int years) {
    if (years <= 0) return 'Your next new place starts a run';
    if (years == 1) return 'A new place this season';
    return '$years years in a row with a new place';
  }

  /// "Best: 6 years in a row".
  static String bestRun(int years) =>
      years <= 1 ? 'Best: $years year' : 'Best: $years years in a row';

  /// Year-header line, e.g. "2025 ● 3 new places" / "2024 ○".
  static String yearHeader(SeasonYear y) {
    final n = y.newCountryCodes.length + y.newRegionCodes.length;
    if (n == 0) return y.isOpen ? '${y.year} · still to come' : '${y.year} ○';
    return '${y.year} ● $n new ${n == 1 ? 'place' : 'places'}';
  }

  /// "2 of 3 new countries in 2027" while the year runs.
  static String goalProgress(SeasonGoalProgress p) =>
      '${p.newCountries} of ${p.goal.targetNewCountries} new '
      '${p.goal.targetNewCountries == 1 ? 'country' : 'countries'} '
      'in ${p.goal.year}';

  /// Year-end result: "You reached 2 of 3. Set a new goal?".
  static String goalResult(SeasonGoalProgress p) => p.isReached
      ? 'Goal reached: ${p.newCountries} of ${p.goal.targetNewCountries}. '
            'Set a new goal?'
      : 'You reached ${p.newCountries} of ${p.goal.targetNewCountries}. '
            'Set a new goal?';
}

bool _listEquals(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
