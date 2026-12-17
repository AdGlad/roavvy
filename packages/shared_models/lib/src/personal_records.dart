import 'continent_map.dart';
import 'trip_record.dart';

/// Stable ids for personal records (M335, ADR-197).
///
/// Never change an id once shipped: ids key persisted "already celebrated"
/// state and XP awards.
abstract final class PersonalRecordIds {
  static const longestTrip = 'record_longest_trip';
  static const mostCountriesInYear = 'record_most_countries_year';
  static const mostPhotosOnTrip = 'record_most_photos_trip';
  static const furthestNorth = 'record_furthest_north';
  static const furthestSouth = 'record_furthest_south';
  static const furthestEast = 'record_furthest_east';
  static const furthestWest = 'record_furthest_west';
  static const mostContinentsInYear = 'record_most_continents_year';

  /// Every record id, in display order.
  static const all = <String>[
    longestTrip,
    mostCountriesInYear,
    mostContinentsInYear,
    mostPhotosOnTrip,
    furthestNorth,
    furthestSouth,
    furthestEast,
    furthestWest,
  ];

  /// Records where a smaller value is better (furthest south / west).
  static const lowerIsBetter = <String>{furthestSouth, furthestWest};
}

/// The current holder of one personal record.
///
/// [value] is nights for [PersonalRecordIds.longestTrip], a count for the
/// "most …" records and degrees of latitude / longitude for the "furthest …"
/// records. Trip records carry [tripIds] (one id); year records carry [year]
/// and the trips that contributed to it.
class PersonalRecord {
  const PersonalRecord({
    required this.id,
    required this.value,
    required this.setAt,
    this.tripIds = const [],
    this.year,
  });

  final String id;
  final num value;

  /// When the record was achieved (the moment the holding trip or year
  /// reached [value]); used for ordering on the path.
  final DateTime setAt;

  /// Holder trip(s). Sorted by trip start, then id.
  final List<String> tripIds;

  /// Holder calendar year for the per-year records; null otherwise.
  final int? year;

  /// True when [value] beats [other]'s value (strictly) for this record.
  bool beats(PersonalRecord other) =>
      PersonalRecordIds.lowerIsBetter.contains(id)
          ? value < other.value
          : value > other.value;

  @override
  bool operator ==(Object other) =>
      other is PersonalRecord &&
      other.id == id &&
      other.value == value &&
      other.setAt == setAt &&
      other.year == year &&
      _listEquals(other.tripIds, tripIds);

  @override
  int get hashCode =>
      Object.hash(id, value, setAt, year, Object.hashAll(tripIds));

  @override
  String toString() =>
      'PersonalRecord($id, value: $value, year: $year, trips: $tripIds, '
      'setAt: $setAt)';
}

bool _listEquals(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// True when [t] carries usable dates. Trips with an epoch sentinel start or
/// an end before their start are treated as dateless and ignored by every
/// record and surprise rule.
bool isDatedTrip(TripRecord t) =>
    t.startedOn.year > 1970 && !t.endedOn.isBefore(t.startedOn);

/// Package-internal helpers (hidden from the library export).
///
/// Calendar date (UTC midnight) of [d], dropping the time of day.
DateTime calendarDate(DateTime d) => DateTime.utc(d.year, d.month, d.day);

/// Dated trips in chronological order (start, then id): the replay order
/// every rule uses, so results are deterministic and the earliest wins ties.
List<TripRecord> chronologicalTrips(Iterable<TripRecord> trips) {
  final list = trips.where(isDatedTrip).toList()
    ..sort((a, b) {
      final c = a.startedOn.compareTo(b.startedOn);
      return c != 0 ? c : a.id.compareTo(b.id);
    });
  return list;
}

/// Calendar years a trip touches (start year to end year inclusive).
Iterable<int> tripYears(TripRecord t) sync* {
  for (var y = t.startedOn.year; y <= t.endedOn.year; y++) {
    yield y;
  }
}

/// Computes personal records from trips (M335, ADR-197, ADR-034).
///
/// Pure and offline. Rules:
/// - **Longest trip**: most nights (calendar days from start to end); a trip
///   needs at least one night.
/// - **Most countries / continents in a year**: distinct countries (or
///   continents via [kCountryContinent]) across trips touching that calendar
///   year. A trip spanning New Year counts in both years.
/// - **Most photos on one trip**: [TripRecord.photoCount], or the override in
///   `photoCounts`; needs at least one photo.
/// - **Furthest north / south / east / west**: the first and last GPS points
///   of each trip. (0, 0) and out-of-range points are ignored.
///
/// Ties: the earliest holds. A later trip or year only takes a record by
/// strictly beating it, so replaying a back-filled history ends with the
/// same single holder per record as computing it once.
abstract final class RecordsEngine {
  /// The current holder of every record that has one, keyed by record id.
  /// Records with no qualifying trip are absent.
  static Map<String, PersonalRecord> compute(
    Iterable<TripRecord> trips, {
    Map<String, int> photoCounts = const {},
  }) {
    final ordered = chronologicalTrips(trips);
    final out = <String, PersonalRecord>{};

    void offer(PersonalRecord candidate) {
      final current = out[candidate.id];
      if (current == null || _better(candidate, current)) {
        out[candidate.id] = candidate;
      }
    }

    // ── Per-trip records ────────────────────────────────────────────────
    for (final t in ordered) {
      final nights =
          calendarDate(t.endedOn).difference(calendarDate(t.startedOn)).inDays;
      if (nights >= 1) {
        offer(PersonalRecord(
          id: PersonalRecordIds.longestTrip,
          value: nights,
          setAt: t.endedOn,
          tripIds: [t.id],
        ));
      }

      final photos = photoCounts[t.id] ?? t.photoCount;
      if (photos >= 1) {
        offer(PersonalRecord(
          id: PersonalRecordIds.mostPhotosOnTrip,
          value: photos,
          setAt: t.endedOn,
          tripIds: [t.id],
        ));
      }

      for (final (lat, lng, at) in [
        (t.firstLat, t.firstLng, t.startedOn),
        (t.lastLat, t.lastLng, t.endedOn),
      ]) {
        if (!_validPoint(lat, lng)) continue;
        for (final (id, v) in [
          (PersonalRecordIds.furthestNorth, lat!),
          (PersonalRecordIds.furthestSouth, lat),
          (PersonalRecordIds.furthestEast, lng!),
          (PersonalRecordIds.furthestWest, lng),
        ]) {
          offer(PersonalRecord(id: id, value: v, setAt: at, tripIds: [t.id]));
        }
      }
    }

    // ── Per-year records ────────────────────────────────────────────────
    final yearCountries = <int, Set<String>>{};
    final yearContinents = <int, Set<String>>{};
    final yearTrips = <int, List<String>>{};
    final yearCountriesAt = <int, DateTime>{};
    final yearContinentsAt = <int, DateTime>{};
    for (final t in ordered) {
      for (final y in tripYears(t)) {
        // The trip's first moment inside year y.
        final jan1 = DateTime.utc(y);
        final at = t.startedOn.isBefore(jan1) ? jan1 : t.startedOn;
        (yearTrips[y] ??= []).add(t.id);
        if ((yearCountries[y] ??= {}).add(t.countryCode)) {
          yearCountriesAt[y] = at;
        }
        final continent = kCountryContinent[t.countryCode];
        if (continent != null && (yearContinents[y] ??= {}).add(continent)) {
          yearContinentsAt[y] = at;
        }
      }
    }
    final years = yearCountries.keys.toList()..sort();
    for (final y in years) {
      offer(PersonalRecord(
        id: PersonalRecordIds.mostCountriesInYear,
        value: yearCountries[y]!.length,
        setAt: yearCountriesAt[y]!,
        tripIds: List.unmodifiable(yearTrips[y]!),
        year: y,
      ));
      final continents = yearContinents[y];
      if (continents != null && continents.isNotEmpty) {
        offer(PersonalRecord(
          id: PersonalRecordIds.mostContinentsInYear,
          value: continents.length,
          setAt: yearContinentsAt[y]!,
          tripIds: List.unmodifiable(yearTrips[y]!),
          year: y,
        ));
      }
    }
    return out;
  }

  /// The record events a full (possibly back-filled) history produces: one
  /// per record — its final holder — ordered by [PersonalRecord.setAt], then
  /// record id. Never a stream of intermediate beats.
  static List<PersonalRecord> history(
    Iterable<TripRecord> trips, {
    Map<String, int> photoCounts = const {},
  }) {
    final list = compute(trips, photoCounts: photoCounts).values.toList()
      ..sort((a, b) {
        final c = a.setAt.compareTo(b.setAt);
        return c != 0 ? c : a.id.compareTo(b.id);
      });
    return list;
  }

  static bool _validPoint(double? lat, double? lng) =>
      lat != null &&
      lng != null &&
      !lat.isNaN &&
      !lng.isNaN &&
      lat.abs() <= 90 &&
      lng.abs() <= 180 &&
      !(lat == 0 && lng == 0);

  /// [a] replaces [b] only by strictly beating it; on an equal value the one
  /// set earlier (then lower first trip id, then earlier year) holds.
  static bool _better(PersonalRecord a, PersonalRecord b) {
    if (a.beats(b)) return true;
    if (b.beats(a)) return false;
    final c = a.setAt.compareTo(b.setAt);
    if (c != 0) return c < 0;
    final ai = a.tripIds.isEmpty ? '' : a.tripIds.first;
    final bi = b.tripIds.isEmpty ? '' : b.tripIds.first;
    return ai.compareTo(bi) < 0;
  }
}
