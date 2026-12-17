// Pure-Dart data for the Year in Travel recap (M339, ADR-197; builds on the
// M310 Travel Wrapped slides).
//
// No Flutter imports: the slides, the viewer and the unit tests all read the
// same `YearInTravelData`.

import 'package:shared_models/shared_models.dart';

import 'journey_model.dart' show groupTripRuns, kDefaultTripUnitGapDays;

/// The months the Year in Travel entry shows (1 December to 31 January), and
/// for which year. December recaps the current year; January the one before.
/// Null outside the window.
int? yearInTravelEntryYear(DateTime now) => switch (now.month) {
  12 => now.year,
  1 => now.year - 1,
  _ => null,
};

/// One trip unit of the year: back-to-back trips (gaps of a few days at
/// most) count as one, as on the Journey path (M334).
class YearTripUnit {
  const YearTripUnit({
    required this.countryCodes,
    required this.start,
    required this.end,
    required this.nights,
  });

  /// Distinct countries, in visiting order.
  final List<String> countryCodes;
  final DateTime start;
  final DateTime end;

  /// Calendar nights from the first to the last day.
  final int nights;
}

/// A personal record whose current holder was set in the recap year.
class YearRecord {
  const YearRecord(this.record, {this.countryCode});

  final PersonalRecord record;

  /// The holder trip's country (trip records only).
  final String? countryCode;
}

/// Everything the Year in Travel slides show for one calendar year.
///
/// Rules:
/// - A trip belongs to the year it started in (as travel seasons, M340).
///   Dateless trips are ignored.
/// - Trips are counted as units (back-to-back trips joined, M334).
/// - Nights away are distinct calendar nights spent on trips, inside the
///   year (overlapping trips are not double-counted).
/// - A first visit is a country whose earliest dated trip started this year;
///   a new continent likewise.
/// - Records are those whose current holder is this year's (the year itself
///   for per-year records, the holder trip's start year otherwise).
class YearInTravelData {
  const YearInTravelData({
    required this.year,
    required this.countryCodes,
    required this.trips,
    required this.firstVisitCodes,
    required this.continents,
    required this.newContinents,
    required this.nightsAway,
    required this.records,
    required this.allTimeCodes,
    required this.seasonYears,
    required this.seasonRun,
    required this.persona,
    this.biggestTrip,
    this.favouriteReturnCode,
  });

  /// The total the world is measured against, as on the Stats screen.
  static const int worldCountryCount = 195;

  final int year;

  /// Distinct countries visited this year, in first-visit-this-year order.
  final List<String> countryCodes;

  /// This year's trip units, oldest first.
  final List<YearTripUnit> trips;

  /// Countries visited for the first time ever this year, in order.
  final List<String> firstVisitCodes;

  /// Continents visited this year (sorted) and those visited for the first
  /// time ever (in order).
  final List<String> continents;
  final List<String> newContinents;

  final int nightsAway;

  /// Records set this year, in [PersonalRecordIds.all] order.
  final List<YearRecord> records;

  /// Countries visited up to the end of this year.
  final Set<String> allTimeCodes;

  int get allTimeCountryCount => allTimeCodes.length;

  /// Up to the last five season years ending with this one.
  final List<SeasonYear> seasonYears;

  /// Years in a row with a new place, ending with this year.
  final int seasonRun;

  /// The longest trip unit (most nights; then most countries; then earliest).
  final YearTripUnit? biggestTrip;

  /// The country gone back to most often this year, when any was.
  final String? favouriteReturnCode;

  final TravellerPersona persona;

  int get tripCount => trips.length;
  int get countryCount => countryCodes.length;

  /// A year with no trips gets the kind "home year" story.
  bool get isHomeYear => trips.isEmpty;

  /// True when this year had a new country (a ● season).
  bool get seasonHit => firstVisitCodes.isNotEmpty;

  /// "17%" or "4.6%" of the world visited by the end of the year.
  String get worldPercentLabel {
    var p = allTimeCountryCount * 100 / worldCountryCount;
    if (p > 100) p = 100;
    if (p == 0) return '0%';
    if (p < 10) {
      final s = p.toStringAsFixed(1);
      return '${s.endsWith('.0') ? s.substring(0, s.length - 2) : s}%';
    }
    return '${p.round()}%';
  }

  static DateTime _day(DateTime d) => DateTime.utc(d.year, d.month, d.day);

  static int _nights(DateTime a, DateTime b) {
    final n = _day(b).difference(_day(a)).inDays;
    return n < 0 ? 0 : n;
  }

  /// Builds the recap for [year] from all of the person's [trips].
  static YearInTravelData build(
    Iterable<TripRecord> trips,
    int year, {
    int gapDays = kDefaultTripUnitGapDays,
  }) {
    final dated =
        trips.where(isDatedTrip).toList()..sort((a, b) {
          final c = a.startedOn.compareTo(b.startedOn);
          return c != 0 ? c : a.id.compareTo(b.id);
        });
    final yearTrips = [
      for (final t in dated)
        if (t.startedOn.year == year) t,
    ];

    // Countries this year, first visits and new continents.
    final countries = <String>[];
    for (final t in yearTrips) {
      final cc = t.countryCode.toUpperCase();
      if (!countries.contains(cc)) countries.add(cc);
    }
    final firstYearOf = <String, int>{};
    final continentFirstYear = <String, int>{};
    for (final t in dated) {
      final cc = t.countryCode.toUpperCase();
      firstYearOf.putIfAbsent(cc, () => t.startedOn.year);
      final continent = kCountryContinent[cc];
      if (continent != null) {
        continentFirstYear.putIfAbsent(continent, () => t.startedOn.year);
      }
    }
    final firstVisits = [
      for (final c in countries)
        if (firstYearOf[c] == year) c,
    ];
    final continents =
        {
            for (final c in countries)
              if (kCountryContinent[c] != null) kCountryContinent[c]!,
          }.toList()
          ..sort();
    final newContinents = <String>[];
    for (final c in countries) {
      final continent = kCountryContinent[c];
      if (continent != null &&
          continentFirstYear[continent] == year &&
          !newContinents.contains(continent)) {
        newContinents.add(continent);
      }
    }

    // Nights away: distinct nights inside the year.
    final nights = <DateTime>{};
    for (final t in yearTrips) {
      var d = _day(t.startedOn);
      final end = _day(t.endedOn);
      while (d.isBefore(end)) {
        if (d.year == year) nights.add(d);
        d = d.add(const Duration(days: 1));
      }
    }

    // Trip units and returns.
    final units = <YearTripUnit>[];
    var returnVisits = 0, visits = 0;
    final returnsByCountry = <String, int>{};
    final runs = groupTripRuns(yearTrips, gapDays: gapDays);
    for (final run in runs) {
      final codes = <String>[];
      var end = run.first.endedOn;
      for (final t in run) {
        final cc = t.countryCode.toUpperCase();
        if (!codes.contains(cc)) codes.add(cc);
        if (t.endedOn.isAfter(end)) end = t.endedOn;
      }
      final start = run.first.startedOn;
      units.add(
        YearTripUnit(
          countryCodes: List.unmodifiable(codes),
          start: start,
          end: end,
          nights: _nights(start, end),
        ),
      );
      for (final cc in codes) {
        visits++;
        final visitedBefore = dated.any(
          (t) =>
              t.countryCode.toUpperCase() == cc && t.startedOn.isBefore(start),
        );
        if (visitedBefore) {
          returnVisits++;
          returnsByCountry.update(cc, (n) => n + 1, ifAbsent: () => 1);
        }
      }
    }

    YearTripUnit? biggest;
    for (final u in units) {
      if (biggest == null ||
          u.nights > biggest.nights ||
          (u.nights == biggest.nights &&
              u.countryCodes.length > biggest.countryCodes.length)) {
        biggest = u;
      }
    }

    String? favourite;
    var favouriteCount = 0;
    for (final cc in countries) {
      final n = returnsByCountry[cc] ?? 0;
      if (n > favouriteCount) {
        favourite = cc;
        favouriteCount = n;
      }
    }

    // Records whose holder is this year's.
    final startYearOf = {for (final t in dated) t.id: t.startedOn.year};
    final countryOf = {for (final t in dated) t.id: t.countryCode};
    final current = RecordsEngine.compute(trips);
    final records = <YearRecord>[
      for (final id in PersonalRecordIds.all)
        if (current[id] case final r?)
          if (r.year != null
              ? r.year == year
              : r.tripIds.isNotEmpty && startYearOf[r.tripIds.first] == year)
            YearRecord(
              r,
              countryCode:
                  r.year == null && r.tripIds.isNotEmpty
                      ? countryOf[r.tripIds.first]?.toUpperCase()
                      : null,
            ),
    ];

    // All-time countries by the end of the year (dateless trips count).
    final allTime = <String>{
      for (final t in trips)
        if (!isDatedTrip(t) || t.startedOn.year <= year)
          t.countryCode.toUpperCase(),
    }..remove('');

    final seasons = TravelSeasonsEngine.compute(
      trips,
      now: DateTime(year, 12, 31, 23, 59, 59),
    );
    final seasonYears = [
      for (final y in seasons.years)
        if (y.year > year - 5 && y.year <= year) y,
    ];

    final shortTrips =
        units.where((u) => u.nights <= PersonaRules.shortTripMaxNights).length;
    final persona = PersonaRules.pick(
      PersonaInput(
        countryCount: countries.length,
        tripCount: units.length,
        newContinentCount: newContinents.length,
        longestTripNights: biggest?.nights ?? 0,
        shortTripCount: shortTrips,
        returnTripCount: returnVisits,
        returnVisitCount: visits,
      ),
    );

    return YearInTravelData(
      year: year,
      countryCodes: List.unmodifiable(countries),
      trips: List.unmodifiable(units),
      firstVisitCodes: List.unmodifiable(firstVisits),
      continents: List.unmodifiable(continents),
      newContinents: List.unmodifiable(newContinents),
      nightsAway: nights.length,
      records: List.unmodifiable(records),
      allTimeCodes: Set.unmodifiable(allTime),
      seasonYears: List.unmodifiable(seasonYears),
      seasonRun: seasons.currentRun,
      persona: persona,
      biggestTrip: biggest,
      favouriteReturnCode: favourite,
    );
  }
}
