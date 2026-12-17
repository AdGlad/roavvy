import 'package:shared_models/shared_models.dart';

import '../../../core/country_names.dart';
import 'year_in_travel.dart';

/// Copy for the Year in Travel story (M339). Every line is meant to flatter:
/// modest years read as warmly as big ones.
abstract final class YearInTravelCopy {
  static String country(String code) => kCountryNames[code] ?? code;

  static String plural(int n, String one, [String? many]) =>
      '$n ${n == 1 ? one : (many ?? '${one}s')}';

  /// "Your 2026 in travel" (the Journey node and the first slide).
  static String entryTitle(int year) => 'Your $year in travel';

  /// One line under the persona title.
  static String personaTagline(TravellerPersona p) => switch (p) {
    TravellerPersona.collector => 'You gather countries like stamps.',
    TravellerPersona.trailblazer => 'You go where your map is still blank.',
    TravellerPersona.deepDiver => 'You don\'t just visit. You settle in.',
    TravellerPersona.returner => 'You know exactly where your heart is.',
    TravellerPersona.weekender => 'Short trips, big memories.',
    TravellerPersona.homeYear => 'A home year: rest, plan, dream.',
  };

  /// Why this persona, from the person's own numbers.
  static String personaReason(YearInTravelData d) {
    final p = d.persona;
    switch (p) {
      case TravellerPersona.collector:
        return '${plural(d.countryCount, 'country', 'countries')} '
            'in one year.';
      case TravellerPersona.trailblazer:
        final c = d.newContinents.isEmpty ? null : d.newContinents.first;
        return c == null
            ? 'A new corner of the world.'
            : 'Your first time in $c.';
      case TravellerPersona.deepDiver:
        final b = d.biggestTrip;
        if (b == null) return 'Time to really know a place.';
        final where =
            b.countryCodes.length == 1
                ? country(b.countryCodes.first)
                : plural(b.countryCodes.length, 'country', 'countries');
        return '${plural(b.nights, 'night')} in $where.';
      case TravellerPersona.returner:
        final f = d.favouriteReturnCode;
        return f == null
            ? 'Back to the places you love.'
            : 'Back to ${country(f)} again.';
      case TravellerPersona.weekender:
        return d.tripCount == 1
            ? 'One great getaway.'
            : '${d.tripCount} getaways this year.';
      case TravellerPersona.homeYear:
        return d.allTimeCountryCount > 0
            ? 'Your ${plural(d.allTimeCountryCount, 'country', 'countries')} '
                'will wait for you.'
            : 'The best trips start as daydreams.';
    }
  }

  /// "8 countries · 5 trips · 34 nights away" (the first slide's subline).
  static String summaryLine(YearInTravelData d) => [
    plural(d.countryCount, 'country', 'countries'),
    plural(d.tripCount, 'trip'),
    if (d.nightsAway > 0) '${plural(d.nightsAway, 'night')} away',
  ].join('  ·  ');

  /// "Mar 2026", "12–19 Mar", "28 Mar – 4 Apr".
  static String dateRange(DateTime a, DateTime b) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final ma = months[a.month - 1], mb = months[b.month - 1];
    if (a.year == b.year && a.month == b.month) {
      return a.day == b.day ? '${a.day} $ma' : '${a.day}–${b.day} $ma';
    }
    return '${a.day} $ma – ${b.day} $mb';
  }

  /// "Next year is wide open" style season line.
  static String seasonLine(YearInTravelData d) {
    if (d.isHomeYear) return 'Next year is wide open.';
    if (!d.seasonHit) return 'Old favourites this year.';
    if (d.seasonRun >= 2) {
      return '${d.seasonRun} years in a row with a new place.';
    }
    return 'A new place this year.';
  }
}
