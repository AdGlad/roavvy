import 'package:shared_models/shared_models.dart';

import '../../core/country_names.dart';

/// Everything a share card can show (M303, ADR-193).
///
/// Built once from the person's visits and trips by [ShareCardData.build];
/// every card style draws from this, so the image and the video (M307) agree.
class ShareCardData {
  const ShareCardData({
    required this.visitedCodes,
    this.newCodes = const <String>{},
    this.continentCount = 0,
    this.tripCount = 0,
    this.firstYear,
    this.latestYear,
    this.mostVisitedCode,
    this.mostVisitedTrips = 0,
    this.levelLabel,
    this.displayName,
    this.firstVisitOrder = const <String>[],
  });

  /// The total the world is measured against, as on the Stats screen.
  static const int worldCountryCount = 195;

  /// Number of continents a person can visit (Antarctica included).
  static const int continentTotal = 7;

  /// Every visited country (ISO alpha-2).
  final Set<String> visitedCodes;

  /// Countries found by the scan that opened the card; a subset of
  /// [visitedCodes]. Empty when the card was opened outside a scan.
  final Set<String> newCodes;

  final int continentCount;
  final int tripCount;
  final int? firstYear;
  final int? latestYear;
  final String? mostVisitedCode;
  final int mostVisitedTrips;

  /// e.g. "Globetrotter"; null hides it.
  final String? levelLabel;

  /// The person's name; null hides it.
  final String? displayName;

  /// Visited codes ordered by first visit (earliest first); codes without a
  /// date come last. Drives the light-up order in the video.
  final List<String> firstVisitOrder;

  int get countryCount => visitedCodes.length;

  /// Share of the world visited, 0–100, capped at 100.
  double get worldPercent {
    final p = countryCount * 100 / worldCountryCount;
    return p > 100 ? 100 : p;
  }

  /// "17%" or "4.6%": one decimal under 10%, whole numbers above.
  String get worldPercentLabel {
    final p = worldPercent;
    if (p == 0) return '0%';
    if (p < 10) {
      final s = p.toStringAsFixed(1);
      return '${s.endsWith('.0') ? s.substring(0, s.length - 2) : s}%';
    }
    return '${p.round()}%';
  }

  /// "2014–2026", "2026", or null when nothing is dated.
  String? get yearsLabel {
    final a = firstYear, b = latestYear;
    if (a == null && b == null) return null;
    if (a == null || b == null || a == b) return '${a ?? b}';
    return '$a–$b';
  }

  String? get mostVisitedName =>
      mostVisitedCode == null
          ? null
          : (kCountryNames[mostVisitedCode] ?? mostVisitedCode);

  ShareCardData copyWith({
    String? levelLabel,
    String? displayName,
    bool clearLevel = false,
    bool clearName = false,
  }) => ShareCardData(
    visitedCodes: visitedCodes,
    newCodes: newCodes,
    continentCount: continentCount,
    tripCount: tripCount,
    firstYear: firstYear,
    latestYear: latestYear,
    mostVisitedCode: mostVisitedCode,
    mostVisitedTrips: mostVisitedTrips,
    levelLabel: clearLevel ? null : (levelLabel ?? this.levelLabel),
    displayName: clearName ? null : (displayName ?? this.displayName),
    firstVisitOrder: firstVisitOrder,
  );

  /// Builds the card data from the person's records.
  ///
  /// [codes] overrides the visited set (the scan result passes its totals);
  /// otherwise [visits] are used. [newCodes] outside the visited set are
  /// ignored.
  static ShareCardData build({
    required List<EffectiveVisitedCountry> visits,
    required List<TripRecord> trips,
    Iterable<String>? codes,
    Iterable<String> newCodes = const <String>[],
    String? levelLabel,
    String? displayName,
  }) {
    final visited = <String>{
      ...(codes ?? visits.map((v) => v.countryCode)),
    }..remove('');
    final fresh = {...newCodes}.intersection(visited);

    final continents = <String>{
      for (final c in visited)
        if (kCountryContinent[c] != null) kCountryContinent[c]!,
    };

    final tripCounts = <String, int>{};
    final firstDate = <String, DateTime>{};
    int? firstYear, latestYear;
    for (final t in trips) {
      if (!visited.contains(t.countryCode)) continue;
      tripCounts[t.countryCode] = (tripCounts[t.countryCode] ?? 0) + 1;
      final prev = firstDate[t.countryCode];
      if (prev == null || t.startedOn.isBefore(prev)) {
        firstDate[t.countryCode] = t.startedOn;
      }
      final y0 = t.startedOn.year, y1 = t.endedOn.year;
      if (firstYear == null || y0 < firstYear) firstYear = y0;
      if (latestYear == null || y1 > latestYear) latestYear = y1;
    }
    for (final v in visits) {
      if (!visited.contains(v.countryCode)) continue;
      final f = v.firstSeen;
      if (f != null) {
        final prev = firstDate[v.countryCode];
        if (prev == null || f.isBefore(prev)) firstDate[v.countryCode] = f;
        if (firstYear == null || f.year < firstYear) firstYear = f.year;
      }
      final l = v.lastSeen;
      if (l != null && (latestYear == null || l.year > latestYear)) {
        latestYear = l.year;
      }
    }

    String? most;
    var mostTrips = 0;
    final sortedCodes = tripCounts.keys.toList()..sort();
    for (final c in sortedCodes) {
      if (tripCounts[c]! > mostTrips) {
        most = c;
        mostTrips = tripCounts[c]!;
      }
    }

    final order =
        visited.toList()..sort((a, b) {
          final da = firstDate[a], db = firstDate[b];
          if (da == null && db == null) return a.compareTo(b);
          if (da == null) return 1;
          if (db == null) return -1;
          final c = da.compareTo(db);
          return c != 0 ? c : a.compareTo(b);
        });

    return ShareCardData(
      visitedCodes: visited,
      newCodes: fresh,
      continentCount: continents.length,
      tripCount: trips.where((t) => visited.contains(t.countryCode)).length,
      firstYear: firstYear,
      latestYear: latestYear,
      mostVisitedCode: mostTrips > 1 ? most : null,
      mostVisitedTrips: mostTrips > 1 ? mostTrips : 0,
      levelLabel: levelLabel,
      displayName: displayName,
      firstVisitOrder: order,
    );
  }
}
