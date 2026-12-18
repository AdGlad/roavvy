import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/journey/model/year_in_travel.dart';
import 'package:mobile_flutter/features/journey/model/year_in_travel_copy.dart';
import 'package:mobile_flutter/features/share_card/year_in_travel_style.dart';
import 'package:shared_models/shared_models.dart';

TripRecord _trip(
  String id,
  String cc,
  DateTime start,
  int nights, {
  int photos = 5,
  double? lat,
  double? lng,
}) => TripRecord(
  id: id,
  countryCode: cc,
  startedOn: start,
  endedOn: DateTime(start.year, start.month, start.day + nights),
  photoCount: photos,
  isManual: false,
  firstLat: lat,
  firstLng: lng,
  lastLat: lat,
  lastLng: lng,
);

void main() {
  group('yearInTravelEntryYear', () {
    test('December recaps this year, January last year, else hidden', () {
      expect(yearInTravelEntryYear(DateTime(2026, 12)), 2026);
      expect(yearInTravelEntryYear(DateTime(2026, 12, 31, 23)), 2026);
      expect(yearInTravelEntryYear(DateTime(2027, 1, 31)), 2026);
      expect(yearInTravelEntryYear(DateTime(2027, 2)), isNull);
      expect(yearInTravelEntryYear(DateTime(2026, 11, 30)), isNull);
    });
  });

  group('YearInTravelData.build', () {
    final history = [
      _trip('a', 'FR', DateTime(2024, 5, 1), 4),
      _trip('b', 'FR', DateTime(2026, 3, 10), 3),
      // Back-to-back: one unit across Italy and Switzerland.
      _trip('c', 'IT', DateTime(2026, 7, 1), 10),
      _trip('d', 'CH', DateTime(2026, 7, 12), 4),
      _trip('e', 'JP', DateTime(2026, 10, 1), 6, lat: 43.0, lng: 141.3),
      // Starts in 2026, ends in 2027: nights in 2027 are not counted.
      _trip('f', 'DE', DateTime(2026, 12, 30), 4),
    ];

    test('countries, units, first visits, continents and nights', () {
      final d = YearInTravelData.build(history, 2026);
      expect(d.countryCodes, ['FR', 'IT', 'CH', 'JP', 'DE']);
      expect(d.tripCount, 4); // FR, IT+CH, JP, DE
      expect(d.firstVisitCodes, ['IT', 'CH', 'JP', 'DE']);
      expect(d.continents, ['Asia', 'Europe']);
      expect(d.newContinents, ['Asia']);
      // FR 3 + IT 10 + CH 4 (11th overlaps nothing) + JP 6 + DE 2 (30, 31).
      expect(d.nightsAway, 3 + 10 + 4 + 6 + 2);
      expect(d.allTimeCountryCount, 5);
      expect(d.worldPercentLabel, '2.6%');
      expect(d.isHomeYear, isFalse);
      expect(d.seasonHit, isTrue);
    });

    test('biggest trip is the longest unit', () {
      final d = YearInTravelData.build(history, 2026);
      final b = d.biggestTrip!;
      expect(b.countryCodes, ['IT', 'CH']);
      expect(b.nights, 15);
      expect(b.start, DateTime(2026, 7, 1));
    });

    test('records set this year only', () {
      final d = YearInTravelData.build(history, 2026);
      final ids = d.records.map((r) => r.record.id).toList();
      expect(ids, contains(PersonalRecordIds.longestTrip));
      expect(ids, contains(PersonalRecordIds.mostCountriesInYear));
      expect(ids, contains(PersonalRecordIds.furthestNorth));
      final north = d.records.firstWhere(
        (r) => r.record.id == PersonalRecordIds.furthestNorth,
      );
      expect(north.countryCode, 'JP');
      // Photos tie at 5: the earliest (2024) trip keeps that record.
      expect(ids, isNot(contains(PersonalRecordIds.mostPhotosOnTrip)));
      final y2024 = YearInTravelData.build(history, 2024);
      expect(y2024.records.map((r) => r.record.id), [
        PersonalRecordIds.mostPhotosOnTrip,
      ]);
    });

    test('five countries make a Collector', () {
      expect(
        YearInTravelData.build(history, 2026).persona,
        TravellerPersona.collector,
      );
    });

    test('a return-only year is a Returner with a favourite', () {
      final trips = [
        _trip('a', 'FR', DateTime(2023, 5, 1), 2),
        _trip('b', 'FR', DateTime(2025, 3, 1), 2),
        _trip('c', 'FR', DateTime(2025, 6, 1), 2),
        _trip('d', 'FR', DateTime(2025, 9, 1), 2),
      ];
      final d = YearInTravelData.build(trips, 2025);
      expect(d.persona, TravellerPersona.returner);
      expect(d.favouriteReturnCode, 'FR');
      expect(d.firstVisitCodes, isEmpty);
      expect(d.seasonHit, isFalse);
      expect(YearInTravelCopy.personaReason(d), 'Back to France again.');
    });

    test('one long trip is a Deep Diver', () {
      final trips = [
        _trip('a', 'FR', DateTime(2020, 5, 1), 2),
        _trip('b', 'ES', DateTime(2026, 4, 1), 21),
      ];
      final d = YearInTravelData.build(trips, 2026);
      expect(d.persona, TravellerPersona.deepDiver);
      expect(YearInTravelCopy.personaReason(d), '21 nights in Spain.');
    });

    test('zero travel is a kind home year, not an empty state', () {
      final trips = [_trip('a', 'FR', DateTime(2024, 5, 1), 4)];
      final d = YearInTravelData.build(trips, 2026);
      expect(d.isHomeYear, isTrue);
      expect(d.persona, TravellerPersona.homeYear);
      expect(d.tripCount, 0);
      expect(d.nightsAway, 0);
      expect(d.allTimeCountryCount, 1);
      expect(d.biggestTrip, isNull);
      expect(YearInTravelCopy.personaReason(d), contains('1 country'));
      expect(YearInTravelSlideStyle.slidesFor(d), [
        YearSlideKind.intro,
        YearSlideKind.map,
        YearSlideKind.persona,
        YearSlideKind.nextYear,
      ]);
    });

    test('no trips at all still builds', () {
      final d = YearInTravelData.build(const [], 2026);
      expect(d.persona, TravellerPersona.homeYear);
      expect(d.allTimeCountryCount, 0);
      expect(d.seasonYears, isEmpty);
    });

    test('dateless trips are ignored for the year but count all-time', () {
      final trips = [
        TripRecord(
          id: 'x',
          countryCode: 'NZ',
          startedOn: DateTime.utc(1970),
          endedOn: DateTime.utc(1970),
          photoCount: 0,
          isManual: true,
        ),
        _trip('a', 'FR', DateTime(2026, 5, 1), 4),
      ];
      final d = YearInTravelData.build(trips, 2026);
      expect(d.countryCodes, ['FR']);
      expect(d.allTimeCountryCount, 2);
    });

    test('is deterministic', () {
      final a = YearInTravelData.build(history, 2026);
      final b = YearInTravelData.build(history.reversed, 2026);
      expect(b.countryCodes, a.countryCodes);
      expect(b.persona, a.persona);
      expect(b.nightsAway, a.nightsAway);
    });

    test('a travel year opens with the intro and ends with next', () {
      final slides = YearInTravelSlideStyle.slidesFor(
        YearInTravelData.build(history, 2026),
      );
      expect(slides.first, YearSlideKind.intro);
      // M351: persona, then the Next slide (drawn as the next-year card).
      expect(slides[slides.length - 2], YearSlideKind.persona);
      expect(slides.last, YearSlideKind.nextYear);
      expect(slides, contains(YearSlideKind.numbers));
    });

    test('season years end with the recap year', () {
      final d = YearInTravelData.build(history, 2026);
      expect(d.seasonYears.last.year, 2026);
      expect(d.seasonYears.first.year, 2024);
      expect(d.seasonRun, 1);
    });
  });
}
