import 'dart:math' as math;

import 'heritage_score.dart';
import 'trip_record.dart';

// Heritage Passport (M375, ADR-200 §5). Pure, offline.
//
// Every Heritage Daily day that ended (solved, or the answer revealed after a
// miss) is a passport stamp. A stamp is "You've been here!" when the site's
// country is one the user has visited, or a trip's GPS point is within
// [HeritageBeenHere.radiusKm] of the site.

/// One Heritage Daily day as stored on the device: a history row (finished
/// day) or a progress row (today's game, possibly unfinished).
class PassportDayRow {
  const PassportDayRow({
    required this.date,
    required this.siteId,
    required this.solved,
    required this.finished,
    required this.cluesUsed,
    this.practice = false,
  });

  /// Local date `YYYY-MM-DD`.
  final String date;

  /// [WorldHeritageSite.siteId].
  final String siteId;

  final bool solved;

  /// True once the day ended: solved, or failed / answer revealed.
  final bool finished;

  /// Clues seen (1–5): the solving clue when solved.
  final int cluesUsed;

  /// Played later from the practice archive (M377). Still a stamp.
  final bool practice;
}

/// A stamp in the Heritage Passport: one per played day.
class PassportStamp {
  const PassportStamp({
    required this.siteId,
    required this.date,
    required this.stars,
    required this.solved,
    this.beenHere = false,
    this.practice = false,
  });

  final String siteId;

  /// Local date `YYYY-MM-DD` of the day it was met.
  final String date;

  /// 0–3 ([HeritageScore]); 0 for a day the answer was revealed.
  final int stars;

  final bool solved;

  /// "You've been here!" ([HeritageBeenHere]).
  final bool beenHere;

  /// Earned in the practice archive (M377), not on the day itself.
  final bool practice;

  PassportStamp copyWith({bool? beenHere}) => PassportStamp(
        siteId: siteId,
        date: date,
        stars: stars,
        solved: solved,
        beenHere: beenHere ?? this.beenHere,
        practice: practice,
      );

  @override
  bool operator ==(Object other) =>
      other is PassportStamp &&
      other.siteId == siteId &&
      other.date == date &&
      other.stars == stars &&
      other.solved == solved &&
      other.beenHere == beenHere &&
      other.practice == practice;

  @override
  int get hashCode =>
      Object.hash(siteId, date, stars, solved, beenHere, practice);

  @override
  String toString() =>
      'PassportStamp($siteId, $date, $stars★${beenHere ? ', been here' : ''})';
}

/// Builds the passport from challenge rows.
abstract final class HeritagePassport {
  /// Region badge threshold: distinct sites met in one UNESCO region.
  static const int sitesPerRegionBadge = 10;

  /// One stamp per finished day, newest first.
  ///
  /// [history] rows (the stats table, every finished day) win over
  /// [progress] rows for the same date; a progress row adds a stamp only when
  /// its day ended and history has no row for it (older installs, or the
  /// moment before history is written). Unfinished days are not stamps.
  /// [beenHere] marks "You've been here!" stamps by site id.
  static List<PassportStamp> stamps({
    required Iterable<PassportDayRow> history,
    Iterable<PassportDayRow> progress = const [],
    bool Function(String siteId)? beenHere,
  }) {
    final byDate = <String, PassportDayRow>{};
    for (final r in progress) {
      if (r.finished || r.solved) byDate[r.date] = r;
    }
    for (final r in history) {
      byDate[r.date] = r; // a history row is always a finished day
    }
    final out = [
      for (final r in byDate.values)
        if (r.siteId.isNotEmpty)
          PassportStamp(
            siteId: r.siteId,
            date: r.date,
            stars: HeritageScore.fromHistory(
              solved: r.solved,
              cluesUsed: r.cluesUsed,
            ),
            solved: r.solved,
            beenHere: beenHere?.call(r.siteId) ?? false,
            practice: r.practice,
          ),
    ]..sort((a, b) => b.date.compareTo(a.date));
    return out;
  }

  /// Distinct sites in [stamps]: "52 sites discovered".
  static int sitesDiscovered(Iterable<PassportStamp> stamps) =>
      {for (final s in stamps) s.siteId}.length;

  /// Distinct sites with a "You've been here!" stamp.
  static int sitesBeenHere(Iterable<PassportStamp> stamps) => {
        for (final s in stamps)
          if (s.beenHere) s.siteId,
      }.length;

  /// Stamps grouped by UNESCO region (via [regionOf]), regions in
  /// [regionOrder] first then alphabetical; stamps keep their order.
  /// Stamps whose site has no known region are left out.
  static Map<String, List<PassportStamp>> byRegion(
    Iterable<PassportStamp> stamps,
    String? Function(String siteId) regionOf, {
    List<String> regionOrder = const [],
  }) {
    final groups = <String, List<PassportStamp>>{};
    for (final s in stamps) {
      final r = regionOf(s.siteId);
      if (r == null || r.isEmpty) continue;
      (groups[r] ??= []).add(s);
    }
    int rank(String r) {
      final i = regionOrder.indexOf(r);
      return i < 0 ? regionOrder.length : i;
    }

    final keys = groups.keys.toList()
      ..sort((a, b) {
        final byRank = rank(a).compareTo(rank(b));
        return byRank != 0 ? byRank : a.compareTo(b);
      });
    return {for (final k in keys) k: groups[k]!};
  }

  /// For each region with at least [sitesPerRegionBadge] distinct sites,
  /// the local date (`YYYY-MM-DD`) the threshold was reached: the day the
  /// 10th distinct site was first met. Stable as history grows, so each
  /// region's badge is earned once.
  static Map<String, String> regionBadgeDates(
    Iterable<PassportStamp> stamps,
    String? Function(String siteId) regionOf,
  ) {
    final asc = stamps.toList()..sort((a, b) => a.date.compareTo(b.date));
    final seen = <String, Set<String>>{};
    final out = <String, String>{};
    for (final s in asc) {
      final r = regionOf(s.siteId);
      if (r == null || r.isEmpty || out.containsKey(r)) continue;
      final sites = seen[r] ??= {};
      if (sites.add(s.siteId) && sites.length >= sitesPerRegionBadge) {
        out[r] = s.date;
      }
    }
    return out;
  }
}

/// Why a site counts as "You've been here!".
enum BeenHereReason {
  /// A scanned photo matched the site itself.
  photoAtSite,

  /// A trip's first or last GPS point is within [HeritageBeenHere.radiusKm].
  tripNearby,

  /// The site's country (any member country) is one the user visited.
  countryVisited,
}

/// The "You've been here!" match: why, and where to link to.
class BeenHereMatch {
  const BeenHereMatch({
    required this.reason,
    required this.countryCode,
    this.tripId,
    this.distanceKm,
  });

  final BeenHereReason reason;

  /// The visited country to link to (the trip's country for a GPS match).
  final String countryCode;

  /// The trip to link to: the nearby trip, or the latest trip in
  /// [countryCode] when there is one.
  final String? tripId;

  /// Distance from the nearby trip's GPS point to the site, for
  /// [BeenHereReason.tripNearby].
  final double? distanceKm;

  @override
  String toString() => 'BeenHereMatch($reason, $countryCode, $tripId)';
}

/// The "You've been here!" rule (M375, ADR-200 §5). Pure.
abstract final class HeritageBeenHere {
  /// A trip GPS point this close (km) to the site counts.
  static const double radiusKm = 50;

  static const double _earthRadiusKm = 6371.0;

  /// Great-circle distance in km.
  static double distanceKm(double lat1, double lng1, double lat2, double lng2) {
    double rad(double d) => d * math.pi / 180;
    final dLat = rad(lat2 - lat1);
    final dLng = rad(lng2 - lng1);
    final a = math.pow(math.sin(dLat / 2), 2) +
        math.cos(rad(lat1)) *
            math.cos(rad(lat2)) *
            math.pow(math.sin(dLng / 2), 2);
    return 2 * _earthRadiusKm * math.asin(math.sqrt(a.toDouble()));
  }

  /// Matches a site against the user's travels, or null when they have not
  /// been there.
  ///
  /// [siteCountryCodes] are every member country of the site (transboundary
  /// sites list several). Order of checks: a photo matched at the site
  /// ([visitedSiteIds]), then the nearest trip GPS point within [radiusKm],
  /// then a visited country.
  static BeenHereMatch? match({
    required String siteId,
    required Set<String> siteCountryCodes,
    required double latitude,
    required double longitude,
    required Set<String> visitedCountries,
    Iterable<TripRecord> trips = const [],
    Set<String> visitedSiteIds = const {},
  }) {
    final tripList = trips.toList();
    String? latestTripIn(String code) {
      TripRecord? best;
      for (final t in tripList) {
        if (t.countryCode != code) continue;
        if (best == null || t.startedOn.isAfter(best.startedOn)) best = t;
      }
      return best?.id;
    }

    String visitedMember() {
      for (final c in siteCountryCodes) {
        if (visitedCountries.contains(c)) return c;
      }
      return siteCountryCodes.isEmpty ? '' : siteCountryCodes.first;
    }

    // Nearest trip GPS point.
    TripRecord? nearTrip;
    double? nearKm;
    for (final t in tripList) {
      for (final (lat, lng) in [
        (t.firstLat, t.firstLng),
        (t.lastLat, t.lastLng)
      ]) {
        if (lat == null || lng == null) continue;
        final d = distanceKm(lat, lng, latitude, longitude);
        if (d <= radiusKm && (nearKm == null || d < nearKm)) {
          nearKm = d;
          nearTrip = t;
        }
      }
    }

    if (visitedSiteIds.contains(siteId)) {
      final code = nearTrip?.countryCode ?? visitedMember();
      return BeenHereMatch(
        reason: BeenHereReason.photoAtSite,
        countryCode: code,
        tripId: nearTrip?.id ?? latestTripIn(code),
        distanceKm: nearKm,
      );
    }
    if (nearTrip != null) {
      return BeenHereMatch(
        reason: BeenHereReason.tripNearby,
        countryCode: nearTrip.countryCode,
        tripId: nearTrip.id,
        distanceKm: nearKm,
      );
    }
    for (final c in siteCountryCodes) {
      if (visitedCountries.contains(c)) {
        return BeenHereMatch(
          reason: BeenHereReason.countryVisited,
          countryCode: c,
          tripId: latestTripIn(c),
        );
      }
    }
    return null;
  }
}
