import 'package:shared_models/shared_models.dart';
import 'package:test/test.dart';

TravellerPersona _pick({
  int countries = 1,
  int trips = 1,
  int newContinents = 0,
  int longest = 2,
  int short = 0,
  int returns = 0,
  int visits = 1,
}) =>
    PersonaRules.pick(
      PersonaInput(
        countryCount: countries,
        tripCount: trips,
        newContinentCount: newContinents,
        longestTripNights: longest,
        shortTripCount: short,
        returnTripCount: returns,
        returnVisitCount: visits,
      ),
    );

void main() {
  group('PersonaRules', () {
    test('zero travel is a kind home year', () {
      expect(
          _pick(countries: 0, trips: 0, visits: 0), TravellerPersona.homeYear);
      expect(
          PersonaRules.pick(const PersonaInput(countryCount: 0, tripCount: 0)),
          TravellerPersona.homeYear);
    });

    test('many countries is the Collector, even with a new continent', () {
      expect(_pick(countries: 5, trips: 3, newContinents: 1, longest: 20),
          TravellerPersona.collector);
    });

    test('a new continent is the Trailblazer', () {
      expect(_pick(countries: 2, trips: 2, newContinents: 1, longest: 14),
          TravellerPersona.trailblazer);
    });

    test('one long trip is the Deep Diver', () {
      expect(_pick(longest: 21), TravellerPersona.deepDiver);
      expect(_pick(longest: 7, trips: 3, short: 2, visits: 3),
          TravellerPersona.deepDiver);
    });

    test('going back to favourite places is the Returner', () {
      expect(_pick(countries: 2, trips: 3, returns: 2, visits: 3, short: 3),
          TravellerPersona.returner);
    });

    test('return trips must be at least half the visits', () {
      // 2 of 5 visits are returns: not enough; mostly short → Weekender.
      expect(_pick(countries: 4, trips: 5, returns: 2, visits: 5, short: 4),
          TravellerPersona.weekender);
    });

    test('short trips, often, is the Weekender', () {
      expect(_pick(countries: 3, trips: 4, short: 3, visits: 4),
          TravellerPersona.weekender);
    });

    test('fallbacks: one mid-length trip, one return, one short trip', () {
      expect(_pick(longest: 5), TravellerPersona.deepDiver);
      expect(_pick(longest: 2, returns: 1), TravellerPersona.returner);
      expect(_pick(longest: 1, short: 1), TravellerPersona.weekender);
    });

    test('every input yields exactly one persona, deterministically', () {
      final seen = <TravellerPersona>{};
      for (var c = 0; c <= 6; c++) {
        for (var t = 0; t <= 5; t++) {
          for (var nc = 0; nc <= 1; nc++) {
            for (final l in [0, 1, 3, 4, 7, 15]) {
              for (var r = 0; r <= t; r++) {
                for (var s = 0; s <= t; s++) {
                  final input = PersonaInput(
                    countryCount: c,
                    tripCount: t,
                    newContinentCount: nc,
                    longestTripNights: l,
                    shortTripCount: s,
                    returnTripCount: r,
                    returnVisitCount: t,
                  );
                  final a = PersonaRules.pick(input);
                  expect(PersonaRules.pick(input), a);
                  if (c == 0 || t == 0) {
                    expect(a, TravellerPersona.homeYear);
                  } else {
                    expect(a, isNot(TravellerPersona.homeYear));
                  }
                  seen.add(a);
                }
              }
            }
          }
        }
      }
      expect(seen, TravellerPersona.values.toSet());
    });

    test('ids are stable and unique', () {
      expect(TravellerPersona.values.map((p) => p.id).toSet().length,
          TravellerPersona.values.length);
      expect(TravellerPersona.deepDiver.id, 'deep_diver');
      expect(TravellerPersona.deepDiver.title, 'The Deep Diver');
    });
  });
}
