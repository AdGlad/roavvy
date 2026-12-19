// When the Year in Travel recap is promoted, which years the archive offers,
// and which notifications to schedule (M351, ADR-198 rule 8).
//
// Pure Dart: no Flutter imports, so the providers, the scheduler and the
// unit tests share one set of rules.

import 'package:shared_models/shared_models.dart';

import '../model/year_in_travel.dart' show yearInTravelEntryYear;

/// The local hour the recap notifications arrive (09:00 local time).
const kRecapNotificationHour = 9;

/// True from 1 December to 31 January: the banner, the Journey node and the
/// notifications promote the recap. Outside it only the archive remains.
bool recapPromotionActive(DateTime now) => yearInTravelEntryYear(now) != null;

/// True in December, while the promoted year is still running ("so far").
bool recapSoFar(DateTime now) => now.month == 12;

/// The year the Stats year card shows and opens: the promoted year from
/// 1 December to 31 January (so in January it is last year, not the
/// near-empty new one), else the current year.
int recapStatsYear(DateTime now) => yearInTravelEntryYear(now) ?? now.year;

/// The years the archive offers, newest first: every past year with at least
/// one dated trip, plus the current year (always, even with no trips yet).
List<int> recapArchiveYears(Iterable<TripRecord> trips, DateTime now) {
  final years = <int>{now.year};
  for (final t in trips) {
    if (isDatedTrip(t) && t.startedOn.year < now.year) {
      years.add(t.startedOn.year);
    }
  }
  return years.toList()..sort((a, b) => b.compareTo(a));
}

/// The year the next slide's goal is for: the year after the recap, but
/// never a year already over; in December the coming year.
int recapNextGoalYear(int recapYear, DateTime now) {
  final floor = now.month == 12 ? now.year + 1 : now.year;
  return recapYear + 1 < floor ? floor : recapYear + 1;
}

/// True when December of [year] added travel: a dated trip that starts or
/// ends in that December, or a country first seen then.
bool decemberAddedTravel(
  int year,
  Iterable<TripRecord> trips, {
  Iterable<DateTime?> firstSeen = const [],
}) {
  bool inDecember(DateTime d) => d.year == year && d.month == 12;
  for (final t in trips) {
    if (!isDatedTrip(t)) continue;
    if (inDecember(t.startedOn) || inDecember(t.endedOn)) return true;
  }
  for (final d in firstSeen) {
    if (d != null && inDecember(d)) return true;
  }
  return false;
}

/// One recap notification to schedule.
class RecapNotification {
  const RecapNotification({
    required this.year,
    required this.at,
    required this.title,
    required this.body,
  });

  /// The recap year the notification opens.
  final int year;

  /// When it arrives, in local wall-clock time.
  final DateTime at;
  final String title;
  final String body;

  @override
  bool operator ==(Object other) =>
      other is RecapNotification &&
      other.year == year &&
      other.at == at &&
      other.title == title &&
      other.body == body;

  @override
  int get hashCode => Object.hash(year, at, title, body);

  @override
  String toString() => 'RecapNotification($year at $at: $title)';
}

/// The recap notifications as of [now] (null: none to schedule).
class RecapNotificationPlan {
  const RecapNotificationPlan({this.soFar, this.updated});

  /// 1 December, 09:00 local: "Your {year} in Travel… so far".
  final RecapNotification? soFar;

  /// 1 January, 09:00 local: "Updated with your December trips", only when
  /// December added a trip or a country.
  final RecapNotification? updated;

  static const none = RecapNotificationPlan();

  /// The plan for [now], given every trip and each country's first-seen
  /// date. Nothing is planned for a user with no dated trips, and nothing
  /// arrives after 31 January (promotions end; the archive stays).
  static RecapNotificationPlan of(
    DateTime now,
    Iterable<TripRecord> trips, {
    Iterable<DateTime?> firstSeen = const [],
  }) {
    if (!trips.any(isDatedTrip)) return none;
    final dec1 = DateTime(now.year, 12, 1, kRecapNotificationHour);
    final soFar =
        now.isBefore(dec1)
            ? RecapNotification(
              year: now.year,
              at: dec1,
              title: RecapSeasonCopy.soFarTitle(now.year),
              body: 'Your year as a story, ready to share.',
            )
            : null;
    // The January update is decided during December, from what December
    // added; it is re-planned on every app open until it fires.
    final jan1 = DateTime(now.year, 1, 1, kRecapNotificationHour);
    final decYear =
        now.month == 12
            ? now.year
            : now.isBefore(jan1)
            ? now.year - 1
            : null;
    RecapNotification? updated;
    if (decYear != null &&
        decemberAddedTravel(decYear, trips, firstSeen: firstSeen)) {
      updated = RecapNotification(
        year: decYear,
        at: DateTime(decYear + 1, 1, 1, kRecapNotificationHour),
        title: 'Your $decYear in Travel',
        body: 'Updated with your December trips.',
      );
    }
    return RecapNotificationPlan(soFar: soFar, updated: updated);
  }
}

/// Copy for the promotion surfaces.
abstract final class RecapSeasonCopy {
  /// December's banner, Journey node and notification title.
  static String soFarTitle(int year) => 'Your $year in Travel… so far';
}
