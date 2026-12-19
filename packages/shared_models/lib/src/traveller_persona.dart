/// Traveller personas for the Year in Travel recap (M339, ADR-197).
///
/// Every persona is meant to flatter: modest years get a persona as warm as
/// big ones, so everybody has something worth sharing.
enum TravellerPersona {
  /// Many countries in one year.
  collector('collector', 'The Collector'),

  /// A first visit to a new continent.
  trailblazer('trailblazer', 'The Trailblazer'),

  /// One long, unhurried trip.
  deepDiver('deep_diver', 'The Deep Diver'),

  /// Going back to favourite places.
  returner('returner', 'The Returner'),

  /// Short trips, often.
  weekender('weekender', 'The Weekender'),

  /// A year without travel (the kind "home year"): rest, plan, dream.
  homeYear('home_year', 'The Dreamer');

  const TravellerPersona(this.id, this.title);

  /// Stable id for analytics and share-file names. Never change once shipped.
  final String id;

  /// Default English title ("The Deep Diver").
  final String title;

  /// A one-line, data-backed reason for this persona (M346, ADR-198), in
  /// English: "because you spent 9 nights in one place".
  ///
  /// Pure: reads only the plain counts in [input], so the app and the web
  /// can share it. Every persona has a kind reason, including the home year,
  /// and the reason never ranks the person against anybody else.
  String reason(PersonaInput input) {
    String plural(int n, String one, [String? many]) =>
        '$n ${n == 1 ? one : (many ?? '${one}s')}';
    switch (this) {
      case TravellerPersona.collector:
        return 'because you visited '
            '${plural(input.countryCount, 'country', 'countries')} this year';
      case TravellerPersona.trailblazer:
        return input.newContinentCount == 1
            ? 'because you set foot on a new continent'
            : 'because you set foot on '
                '${input.newContinentCount} new continents';
      case TravellerPersona.deepDiver:
        final n = input.longestTripNights;
        return n > 0
            ? 'because you spent ${plural(n, 'night')} in one place'
            : 'because you took your time in one place';
      case TravellerPersona.returner:
        final n = input.returnTripCount;
        return n > 1
            ? 'because you went back to places you love $n times'
            : 'because you went back to a place you love';
      case TravellerPersona.weekender:
        final n = input.shortTripCount;
        if (n > 1) return 'because you squeezed in $n short trips';
        if (n == 1) return 'because you made the most of a short trip';
        return input.tripCount > 1
            ? 'because you made ${input.tripCount} trips count'
            : 'because you made your trip count';
      case TravellerPersona.homeYear:
        return 'because every great trip starts with a dream';
    }
  }
}

/// The numbers the persona rules read for one year. Plain counts, so the web
/// and the app can build it the same way.
class PersonaInput {
  const PersonaInput({
    required this.countryCount,
    required this.tripCount,
    this.newContinentCount = 0,
    this.longestTripNights = 0,
    this.shortTripCount = 0,
    this.returnTripCount = 0,
    this.returnVisitCount = 0,
  });

  /// Distinct countries visited in the year.
  final int countryCount;

  /// Trips in the year (back-to-back trips across countries count once).
  final int tripCount;

  /// Continents visited for the first time ever in the year.
  final int newContinentCount;

  /// Nights on the year's longest trip.
  final int longestTripNights;

  /// Trips of [PersonaRules.shortTripMaxNights] nights or fewer.
  final int shortTripCount;

  /// Country visits in the year (one per country per trip) that went back to
  /// a country already visited on an earlier trip.
  final int returnTripCount;

  /// All country visits in the year (one per country per trip). The share
  /// of [returnTripCount] is measured against this.
  final int returnVisitCount;
}

/// Pure persona rules (M339). Exactly one persona per account-year, always
/// the same for the same input.
///
/// Checked in order, first match wins:
/// 1. No trips → [TravellerPersona.homeYear].
/// 2. [collectorMinCountries]+ countries → [TravellerPersona.collector].
/// 3. A new continent → [TravellerPersona.trailblazer].
/// 4. A trip of [deepDiverMinNights]+ nights → [TravellerPersona.deepDiver].
/// 5. At least [returnerMinTrips] return trips making up at least half the
///    year's country visits → [TravellerPersona.returner].
/// 6. At least two trips, half or more of them short →
///    [TravellerPersona.weekender].
/// 7. Otherwise: one longer trip ([fallbackDeepDiverNights]+ nights) →
///    [TravellerPersona.deepDiver]; any return trip →
///    [TravellerPersona.returner]; else [TravellerPersona.weekender].
abstract final class PersonaRules {
  static const collectorMinCountries = 5;
  static const deepDiverMinNights = 7;
  static const returnerMinTrips = 2;
  static const shortTripMaxNights = 3;
  static const fallbackDeepDiverNights = 4;

  static TravellerPersona pick(PersonaInput i) {
    if (i.tripCount <= 0 || i.countryCount <= 0) {
      return TravellerPersona.homeYear;
    }
    if (i.countryCount >= collectorMinCountries) {
      return TravellerPersona.collector;
    }
    if (i.newContinentCount > 0) return TravellerPersona.trailblazer;
    if (i.longestTripNights >= deepDiverMinNights) {
      return TravellerPersona.deepDiver;
    }
    if (i.returnTripCount >= returnerMinTrips &&
        i.returnTripCount * 2 >= i.returnVisitCount) {
      return TravellerPersona.returner;
    }
    if (i.tripCount >= 2 && i.shortTripCount * 2 >= i.tripCount) {
      return TravellerPersona.weekender;
    }
    if (i.longestTripNights >= fallbackDeepDiverNights) {
      return TravellerPersona.deepDiver;
    }
    if (i.returnTripCount > 0) return TravellerPersona.returner;
    return TravellerPersona.weekender;
  }
}
