// Pure-Dart data for the Year in Travel recap (M339, ADR-197; builds on the
// M310 Travel Wrapped slides).
//
// No Flutter imports: the slides, the viewer and the unit tests all read the
// same `YearInTravelData`.

import 'dart:math' as math;

import 'package:shared_models/shared_models.dart';

import 'journey_model.dart' show groupTripRuns, kDefaultTripUnitGapDays;
import 'trip_unit_title.dart' show TripUnitTitler;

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
    this.photoCount = 0,
    this.tripIds = const [],
    this.title,
  });

  /// Distinct countries, in visiting order.
  final List<String> countryCodes;
  final DateTime start;
  final DateTime end;

  /// Calendar nights from the first to the last day.
  final int nights;

  /// Photos across the unit's trips ([TripRecord.photoCount]).
  final int photoCount;

  /// The unit's trip ids, oldest first (for its hero photo, M348).
  final List<String> tripIds;

  /// The unit's title (M348): the country for a one-country unit, else the
  /// trip-unit titler's pick (never a single country's name). Null when
  /// built by hand in tests.
  final String? title;
}

/// One stop on the year's route (M348): a trip, in date order, at its first
/// geotagged photo when it has one (else the renderer uses the country's
/// centroid). Back-to-back trips in the same country are one stop.
class YearRouteStop {
  const YearRouteStop({
    required this.countryCode,
    required this.start,
    this.latitude,
    this.longitude,
  });

  final String countryCode;
  final DateTime start;
  final double? latitude;
  final double? longitude;

  bool get located => latitude != null && longitude != null;
}

/// Last year's headline counts, for "vs last year" (M346, ADR-198).
/// Counted with the same rules as [YearInTravelData].
class YearComparison {
  const YearComparison({
    required this.year,
    required this.countryCount,
    required this.tripCount,
    required this.nightsAway,
    required this.firstVisitCount,
  });

  final int year;
  final int countryCount;

  /// Trip units (back-to-back trips joined).
  final int tripCount;
  final int nightsAway;

  /// Countries visited for the first time ever that year.
  final int firstVisitCount;
}

/// How much of one continent has been visited by the end of the recap year
/// (M346): [visited] of [total] countries in [kCountryContinent].
class ContinentProgress {
  const ContinentProgress({
    required this.continent,
    required this.visited,
    required this.total,
  });

  /// One of the six [kCountryContinent] names ('North America', ...).
  final String continent;
  final int visited;
  final int total;

  /// 0.0 to 1.0.
  double get share => total <= 0 ? 0 : math.min(1, visited / total);
}

/// The furthest north or south the year's located trips reached (M346).
class LatitudeExtreme {
  const LatitudeExtreme({required this.countryCode, required this.latitude});

  final String countryCode;

  /// Degrees, from the trip's first or last geotagged photo.
  final double latitude;

  /// A coarse band for copy: 'arctic', 'north', 'tropics', 'south' or
  /// 'antarctic' (polar circles at 66.5 degrees, tropics at 23.5).
  String get band {
    if (latitude >= 66.5) return 'arctic';
    if (latitude > 23.5) return 'north';
    if (latitude >= -23.5) return 'tropics';
    if (latitude > -66.5) return 'south';
    return 'antarctic';
  }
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
    this.personaInput,
    this.previous,
    this.continentProgress = const [],
    this.monthNights = const [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    this.photoCount = 0,
    this.distanceKm,
    this.northernmost,
    this.southernmost,
    this.topCountry,
    this.routeStops = const [],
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

  /// The counts [persona] was picked from; feeds [personaReason].
  final PersonaInput? personaInput;

  /// One line on why this persona: "because you spent 9 nights in one
  /// place" (M346).
  String get personaReason => persona.reason(
    personaInput ??
        PersonaInput(countryCount: countryCount, tripCount: tripCount),
  );

  /// Last year's counts; null when this is the first year with a dated trip
  /// (nothing to compare with). A quiet last year after earlier travel is a
  /// comparison with zeros, not null.
  final YearComparison? previous;

  /// For each continent visited this year (in [continents] order): countries
  /// visited ever, up to the end of the year, out of the continent's total.
  final List<ContinentProgress> continentProgress;

  /// Nights away per month, January first (12 entries). Same rules as
  /// [nightsAway], which they sum to.
  final List<int> monthNights;

  /// 1 to 12: the month with the most nights away (earliest on a tie); null
  /// with no nights away.
  int? get busiestMonth {
    int? best;
    for (var m = 0; m < monthNights.length; m++) {
      if (monthNights[m] > 0 &&
          (best == null || monthNights[m] > monthNights[best - 1])) {
        best = m + 1;
      }
    }
    return best;
  }

  /// Photos across this year's trips ([TripRecord.photoCount]).
  final int photoCount;

  /// An estimate and a minimum, in km: the great-circle sum through each
  /// located trip's first and last geotagged photo, in date order (within a
  /// trip first to last, then on to the next trip's first). Null with fewer
  /// than two located trips. Always show as "at least".
  final double? distanceKm;

  /// The year's most northerly and southerly geotagged trip points.
  final LatitudeExtreme? northernmost;
  final LatitudeExtreme? southernmost;

  /// The country with the most photos this year (first visited on a tie);
  /// null when the year has no photos.
  final String? topCountry;

  /// The year's stops in date order (M348 route slide).
  final List<YearRouteStop> routeStops;

  /// All-time countries out of [worldCountryCount], 0.0 to 1.0.
  double get worldShare => math.min(1, allTimeCountryCount / worldCountryCount);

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

  /// Distinct nights inside [year] spent on [yearTrips] (trips that started
  /// that year; nights after 31 December are not counted).
  static Set<DateTime> _yearNights(Iterable<TripRecord> yearTrips, int year) {
    final nights = <DateTime>{};
    for (final t in yearTrips) {
      var d = _day(t.startedOn);
      final end = _day(t.endedOn);
      while (d.isBefore(end)) {
        if (d.year == year) nights.add(d);
        d = d.add(const Duration(days: 1));
      }
    }
    return nights;
  }

  static const double _earthRadiusKm = 6371.0088;

  /// Great-circle distance in km (haversine).
  static double greatCircleKm(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    double rad(double d) => d * math.pi / 180;
    final dLat = rad(lat2 - lat1);
    final dLng = rad(lng2 - lng1);
    final a =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(rad(lat1)) *
            math.cos(rad(lat2)) *
            math.pow(math.sin(dLng / 2), 2);
    return 2 * _earthRadiusKm * math.asin(math.min(1, math.sqrt(a)));
  }

  /// A trip's geotagged points in order (first, then last when different).
  static List<(double, double)> _points(TripRecord t) {
    final first =
        t.firstLat != null && t.firstLng != null
            ? (t.firstLat!, t.firstLng!)
            : null;
    final last =
        t.lastLat != null && t.lastLng != null
            ? (t.lastLat!, t.lastLng!)
            : null;
    return [if (first != null) first, if (last != null && last != first) last];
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

    // Nights away: distinct nights inside the year, and per month.
    final nights = _yearNights(yearTrips, year);
    final monthNights = List<int>.filled(12, 0);
    for (final d in nights) {
      monthNights[d.month - 1]++;
    }

    // Trip units and returns.
    final units = <YearTripUnit>[];
    var returnVisits = 0, visits = 0;
    final returnsByCountry = <String, int>{};
    final runs = groupTripRuns(yearTrips, gapDays: gapDays);
    final titler = TripUnitTitler();
    for (final run in runs) {
      final codes = <String>[];
      var end = run.first.endedOn;
      var unitPhotos = 0;
      for (final t in run) {
        final cc = t.countryCode.toUpperCase();
        if (!codes.contains(cc)) codes.add(cc);
        if (t.endedOn.isAfter(end)) end = t.endedOn;
        unitPhotos += t.photoCount;
      }
      final start = run.first.startedOn;
      units.add(
        YearTripUnit(
          countryCodes: List.unmodifiable(codes),
          start: start,
          end: end,
          nights: _nights(start, end),
          photoCount: unitPhotos,
          tripIds: List.unmodifiable([for (final t in run) t.id]),
          title: codes.length == 1 ? null : titler(run),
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

    // Last year, counted the same way; null before the first dated trip.
    YearComparison? previous;
    if (dated.isNotEmpty && dated.first.startedOn.year < year) {
      final prevYear = year - 1;
      final prevTrips = [
        for (final t in dated)
          if (t.startedOn.year == prevYear) t,
      ];
      final prevCountries = {
        for (final t in prevTrips) t.countryCode.toUpperCase(),
      };
      previous = YearComparison(
        year: prevYear,
        countryCount: prevCountries.length,
        tripCount: groupTripRuns(prevTrips, gapDays: gapDays).length,
        nightsAway: _yearNights(prevTrips, prevYear).length,
        firstVisitCount:
            prevCountries.where((c) => firstYearOf[c] == prevYear).length,
      );
    }

    // Continent progress: visited ever (to the end of the year) / total.
    final continentTotals = <String, int>{};
    for (final c in kCountryContinent.values) {
      continentTotals.update(c, (n) => n + 1, ifAbsent: () => 1);
    }
    final continentVisited = <String, int>{};
    for (final cc in allTime) {
      final c = kCountryContinent[cc];
      if (c != null) {
        continentVisited.update(c, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    final continentProgress = [
      for (final c in continents)
        ContinentProgress(
          continent: c,
          visited: continentVisited[c] ?? 0,
          total: continentTotals[c] ?? 0,
        ),
    ];

    // Photos, top country, distance and latitude extremes.
    var photoCount = 0;
    final photosByCountry = <String, int>{};
    for (final t in yearTrips) {
      photoCount += t.photoCount;
      photosByCountry.update(
        t.countryCode.toUpperCase(),
        (n) => n + t.photoCount,
        ifAbsent: () => t.photoCount,
      );
    }
    String? topCountry;
    var topPhotos = 0;
    for (final cc in countries) {
      final n = photosByCountry[cc] ?? 0;
      if (n > topPhotos) {
        topCountry = cc;
        topPhotos = n;
      }
    }

    double? distanceKm;
    LatitudeExtreme? north, south;
    var locatedTrips = 0;
    (double, double)? prev;
    var km = 0.0;
    for (final t in yearTrips) {
      final pts = _points(t);
      if (pts.isEmpty) continue;
      locatedTrips++;
      final cc = t.countryCode.toUpperCase();
      for (final p in pts) {
        if (prev != null) km += greatCircleKm(prev.$1, prev.$2, p.$1, p.$2);
        prev = p;
        if (north == null || p.$1 > north.latitude) {
          north = LatitudeExtreme(countryCode: cc, latitude: p.$1);
        }
        if (south == null || p.$1 < south.latitude) {
          south = LatitudeExtreme(countryCode: cc, latitude: p.$1);
        }
      }
    }
    if (locatedTrips >= 2) distanceKm = km;

    // Route stops: one per trip in date order, merging a repeat of the
    // previous stop's country.
    final stops = <YearRouteStop>[];
    for (final t in yearTrips) {
      final cc = t.countryCode.toUpperCase();
      final pts = _points(t);
      if (stops.isNotEmpty && stops.last.countryCode == cc) continue;
      stops.add(
        YearRouteStop(
          countryCode: cc,
          start: t.startedOn,
          latitude: pts.isEmpty ? null : pts.first.$1,
          longitude: pts.isEmpty ? null : pts.first.$2,
        ),
      );
    }

    final shortTrips =
        units.where((u) => u.nights <= PersonaRules.shortTripMaxNights).length;
    final personaInput = PersonaInput(
      countryCount: countries.length,
      tripCount: units.length,
      newContinentCount: newContinents.length,
      longestTripNights: biggest?.nights ?? 0,
      shortTripCount: shortTrips,
      returnTripCount: returnVisits,
      returnVisitCount: visits,
    );
    final persona = PersonaRules.pick(personaInput);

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
      personaInput: personaInput,
      previous: previous,
      continentProgress: List.unmodifiable(continentProgress),
      monthNights: List.unmodifiable(monthNights),
      photoCount: photoCount,
      distanceKm: distanceKm,
      northernmost: north,
      southernmost: south,
      topCountry: topCountry,
      routeStops: List.unmodifiable(stops),
    );
  }
}
