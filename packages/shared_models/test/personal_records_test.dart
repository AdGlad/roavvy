import 'package:shared_models/shared_models.dart';
import 'package:test/test.dart';

TripRecord _trip(
  String id,
  String country,
  DateTime start,
  DateTime end, {
  int photos = 5,
  bool manual = false,
  double? firstLat,
  double? firstLng,
  double? lastLat,
  double? lastLng,
}) =>
    TripRecord(
      id: id,
      countryCode: country,
      startedOn: start,
      endedOn: end,
      photoCount: photos,
      isManual: manual,
      firstLat: firstLat,
      firstLng: firstLng,
      lastLat: lastLat,
      lastLng: lastLng,
    );

DateTime _d(int y, int m, int d) => DateTime.utc(y, m, d);

void main() {
  group('RecordsEngine.compute', () {
    test('empty input yields no records', () {
      expect(RecordsEngine.compute(const []), isEmpty);
      expect(RecordsEngine.history(const []), isEmpty);
    });

    test('longest trip counts nights and needs at least one', () {
      final r = RecordsEngine.compute([
        _trip('a', 'FR', _d(2020, 1, 1), _d(2020, 1, 1)), // day trip
        _trip('b', 'IT', _d(2021, 3, 1), _d(2021, 3, 8)),
        _trip('c', 'ES', _d(2022, 3, 1), _d(2022, 3, 4)),
      ]);
      final rec = r[PersonalRecordIds.longestTrip]!;
      expect(rec.value, 7);
      expect(rec.tripIds, ['b']);
      expect(rec.setAt, _d(2021, 3, 8));

      final dayOnly = RecordsEngine.compute([
        _trip(
            'a',
            'FR',
            _d(2020, 1, 1),
            _d(
              2020,
              1,
              1,
            )),
      ]);
      expect(dayOnly.containsKey(PersonalRecordIds.longestTrip), isFalse);
    });

    test('nights ignore time of day', () {
      final r = RecordsEngine.compute([
        _trip('a', 'FR', DateTime.utc(2020, 1, 1, 23),
            DateTime.utc(2020, 1, 2, 1)),
      ]);
      expect(r[PersonalRecordIds.longestTrip]!.value, 1);
    });

    test('ties: the earliest trip holds', () {
      final r = RecordsEngine.compute([
        _trip('late', 'IT', _d(2023, 3, 1), _d(2023, 3, 6), photos: 10),
        _trip('early', 'FR', _d(2019, 3, 1), _d(2019, 3, 6), photos: 10),
      ]);
      expect(r[PersonalRecordIds.longestTrip]!.tripIds, ['early']);
      expect(r[PersonalRecordIds.mostPhotosOnTrip]!.tripIds, ['early']);
    });

    test('ties on the same day fall back to trip id', () {
      final r = RecordsEngine.compute([
        _trip('z', 'IT', _d(2023, 3, 1), _d(2023, 3, 6)),
        _trip('a', 'FR', _d(2023, 3, 1), _d(2023, 3, 6)),
      ]);
      expect(r[PersonalRecordIds.longestTrip]!.tripIds, ['a']);
    });

    test('most photos uses the override map when given', () {
      final trips = [
        _trip('a', 'FR', _d(2020, 1, 1), _d(2020, 1, 3), photos: 100),
        _trip('b', 'IT', _d(2021, 1, 1), _d(2021, 1, 3), photos: 1),
      ];
      expect(
        RecordsEngine.compute(trips)[PersonalRecordIds.mostPhotosOnTrip]!
            .tripIds,
        ['a'],
      );
      final r = RecordsEngine.compute(trips, photoCounts: {'b': 500});
      expect(r[PersonalRecordIds.mostPhotosOnTrip]!.value, 500);
      expect(r[PersonalRecordIds.mostPhotosOnTrip]!.tripIds, ['b']);
    });

    test('compass records use first and last GPS points', () {
      final r = RecordsEngine.compute([
        _trip('no', 'NO', _d(2020, 6, 1), _d(2020, 6, 10),
            firstLat: 60, firstLng: 10, lastLat: 78.2, lastLng: 15.6),
        _trip('nz', 'NZ', _d(2021, 1, 1), _d(2021, 1, 10),
            firstLat: -46.4, firstLng: 168.3, lastLat: -36.8, lastLng: 174.7),
        _trip('us', 'US', _d(2022, 1, 1), _d(2022, 1, 10),
            firstLat: 21.3, firstLng: -157.8),
      ]);
      expect(r[PersonalRecordIds.furthestNorth]!.value, 78.2);
      expect(r[PersonalRecordIds.furthestNorth]!.tripIds, ['no']);
      expect(r[PersonalRecordIds.furthestNorth]!.setAt, _d(2020, 6, 10));
      expect(r[PersonalRecordIds.furthestSouth]!.value, -46.4);
      expect(r[PersonalRecordIds.furthestSouth]!.setAt, _d(2021, 1, 1));
      expect(r[PersonalRecordIds.furthestEast]!.value, 174.7);
      expect(r[PersonalRecordIds.furthestWest]!.value, -157.8);
      expect(r[PersonalRecordIds.furthestWest]!.tripIds, ['us']);
    });

    test('ignores missing, (0,0) and out-of-range points', () {
      final r = RecordsEngine.compute([
        _trip('a', 'GH', _d(2020, 1, 1), _d(2020, 1, 3),
            firstLat: 0, firstLng: 0, lastLat: 95, lastLng: 10),
        _trip('b', 'FR', _d(2020, 2, 1), _d(2020, 2, 3)),
      ]);
      expect(r.containsKey(PersonalRecordIds.furthestNorth), isFalse);
      expect(r.containsKey(PersonalRecordIds.furthestWest), isFalse);
    });

    test('most countries and continents in a calendar year', () {
      final r = RecordsEngine.compute([
        _trip('fr', 'FR', _d(2019, 5, 1), _d(2019, 5, 3)),
        _trip('it', 'IT', _d(2019, 6, 1), _d(2019, 6, 3)),
        _trip('jp', 'JP', _d(2022, 1, 1), _d(2022, 1, 5)),
        _trip('us', 'US', _d(2022, 4, 1), _d(2022, 4, 5)),
        _trip('br', 'BR', _d(2022, 9, 1), _d(2022, 9, 5)),
        _trip('us2', 'US', _d(2022, 11, 1), _d(2022, 11, 5)),
      ]);
      final countries = r[PersonalRecordIds.mostCountriesInYear]!;
      expect(countries.value, 3);
      expect(countries.year, 2022);
      expect(countries.setAt, _d(2022, 9, 1)); // third country reached
      expect(countries.tripIds, ['jp', 'us', 'br', 'us2']);
      final continents = r[PersonalRecordIds.mostContinentsInYear]!;
      expect(continents.value, 3);
      expect(continents.year, 2022);
    });

    test('year ties: the earliest year holds', () {
      final r = RecordsEngine.compute([
        _trip('a', 'FR', _d(2018, 5, 1), _d(2018, 5, 3)),
        _trip('b', 'IT', _d(2018, 6, 1), _d(2018, 6, 3)),
        _trip('c', 'ES', _d(2021, 5, 1), _d(2021, 5, 3)),
        _trip('d', 'PT', _d(2021, 6, 1), _d(2021, 6, 3)),
      ]);
      expect(r[PersonalRecordIds.mostCountriesInYear]!.year, 2018);
      expect(r[PersonalRecordIds.mostContinentsInYear]!.year, 2018);
    });

    test('a trip spanning New Year counts in both years', () {
      final r = RecordsEngine.compute([
        _trip('a', 'FR', _d(2019, 12, 28), _d(2020, 1, 3)),
        _trip('b', 'IT', _d(2020, 2, 1), _d(2020, 2, 3)),
      ]);
      final rec = r[PersonalRecordIds.mostCountriesInYear]!;
      expect(rec.year, 2020);
      expect(rec.value, 2);
    });

    test('countries without a continent mapping skip the continent record', () {
      final r = RecordsEngine.compute([
        _trip('a', 'XX', _d(2020, 1, 1), _d(2020, 1, 3)),
      ]);
      expect(r[PersonalRecordIds.mostCountriesInYear]!.value, 1);
      expect(r.containsKey(PersonalRecordIds.mostContinentsInYear), isFalse);
    });

    test('dateless trips are ignored; manual trips count', () {
      final r = RecordsEngine.compute([
        _trip('epoch', 'FR', DateTime.utc(1970), DateTime.utc(1970, 3),
            photos: 999, firstLat: 80, firstLng: 10),
        _trip('backwards', 'IT', _d(2020, 5, 10), _d(2020, 5, 1)),
        _trip('manual_ab12cd34', 'ES', _d(2021, 1, 1), _d(2021, 1, 4),
            photos: 0, manual: true),
      ]);
      expect(r[PersonalRecordIds.longestTrip]!.tripIds, ['manual_ab12cd34']);
      expect(r.containsKey(PersonalRecordIds.mostPhotosOnTrip), isFalse);
      expect(r.containsKey(PersonalRecordIds.furthestNorth), isFalse);
      expect(r[PersonalRecordIds.mostCountriesInYear]!.year, 2021);
    });

    test('result does not depend on input order', () {
      final trips = [
        _trip('a', 'FR', _d(2019, 5, 1), _d(2019, 5, 9), photos: 3),
        _trip('b', 'IT', _d(2020, 6, 1), _d(2020, 6, 9), photos: 3),
        _trip('c', 'JP', _d(2020, 7, 1), _d(2020, 7, 2), photos: 3),
      ];
      expect(
        RecordsEngine.compute(trips.reversed),
        RecordsEngine.compute(trips),
      );
    });
  });

  group('back-filled history', () {
    final trips = [
      _trip('t1', 'FR', _d(2015, 1, 1), _d(2015, 1, 3), photos: 10),
      _trip('t2', 'IT', _d(2016, 1, 1), _d(2016, 1, 6), photos: 20),
      _trip('t3', 'ES', _d(2017, 1, 1), _d(2017, 1, 11), photos: 30),
      _trip('t4', 'PT', _d(2018, 1, 1), _d(2018, 1, 21), photos: 40),
    ];

    test('history has one event per record: the final holder', () {
      final h = RecordsEngine.history(trips);
      final ids = h.map((r) => r.id).toList();
      expect(ids.toSet().length, ids.length);
      final longest =
          h.singleWhere((r) => r.id == PersonalRecordIds.longestTrip);
      expect(longest.tripIds, ['t4']);
      expect(longest.value, 20);
      // Ordered by setAt.
      for (var i = 1; i < h.length; i++) {
        expect(h[i].setAt.isBefore(h[i - 1].setAt), isFalse);
      }
    });

    test('first diff over a back-filled history: one event per record', () {
      final diff = diffJourneyRewards(
        previousRecords: const {},
        currentRecords: RecordsEngine.compute(trips),
      );
      expect(
        diff.newRecords
            .where((r) => r.id == PersonalRecordIds.longestTrip)
            .length,
        1,
      );
      expect(diff.newRecords.length, RecordsEngine.compute(trips).length);
    });

    test('re-evaluating unchanged history yields nothing new', () {
      final r = RecordsEngine.compute(trips);
      final diff = diffJourneyRewards(previousRecords: r, currentRecords: r);
      expect(diff.isEmpty, isTrue);
    });

    test('back-filling an older trip that ties does not re-fire', () {
      final before = RecordsEngine.compute(trips);
      final after = RecordsEngine.compute([
        ...trips,
        _trip('old', 'DE', _d(2010, 1, 1), _d(2010, 1, 21), photos: 1),
      ]);
      expect(after[PersonalRecordIds.longestTrip]!.tripIds, ['old']);
      final diff =
          diffJourneyRewards(previousRecords: before, currentRecords: after);
      expect(
        diff.newRecords.any((r) => r.id == PersonalRecordIds.longestTrip),
        isFalse,
      );
    });

    test('a beaten record fires once', () {
      final before = RecordsEngine.compute(trips);
      final after = RecordsEngine.compute([
        ...trips,
        _trip('t5', 'GR', _d(2019, 1, 1), _d(2019, 2, 1), photos: 1),
      ]);
      final diff =
          diffJourneyRewards(previousRecords: before, currentRecords: after);
      expect(diff.newRecords.map((r) => r.id), [PersonalRecordIds.longestTrip]);
      expect(diff.newRecords.single.tripIds, ['t5']);
    });

    test('a worse record after deleting a trip is not celebrated', () {
      final before = RecordsEngine.compute(trips);
      final after = RecordsEngine.compute(trips.take(3));
      final diff =
          diffJourneyRewards(previousRecords: before, currentRecords: after);
      expect(diff.newRecords, isEmpty);
    });

    test('lower-is-better records beat downwards', () {
      final south = PersonalRecord(
        id: PersonalRecordIds.furthestSouth,
        value: -40,
        setAt: _d(2020, 1, 1),
      );
      final further = PersonalRecord(
        id: PersonalRecordIds.furthestSouth,
        value: -50,
        setAt: _d(2021, 1, 1),
      );
      expect(further.beats(south), isTrue);
      expect(south.beats(further), isFalse);
    });
  });

  group('SurpriseBadgeEngine', () {
    test('catalogue: hidden, distinct ids, not in kAchievements', () {
      expect(kSurpriseBadges, hasLength(4));
      expect(kSurpriseBadges.every((a) => a.hidden), isTrue);
      expect(kAchievements.any((a) => a.hidden), isFalse);
      final ids = kSurpriseBadges.map((a) => a.id).toSet();
      expect(ids.length, 4);
      expect(kAchievements.map((a) => a.id).toSet().intersection(ids), isEmpty);
    });

    test('empty input unlocks nothing', () {
      expect(SurpriseBadgeEngine.evaluate(const []), isEmpty);
    });

    test('New Year abroad needs a trip over 31 Dec → 1 Jan', () {
      expect(
        SurpriseBadgeEngine.evaluate([
          _trip('a', 'FR', _d(2019, 12, 20), _d(2019, 12, 31)),
          _trip('b', 'IT', _d(2020, 1, 1), _d(2020, 1, 5)),
        ]),
        isEmpty,
      );
      final u = SurpriseBadgeEngine.evaluate([
        _trip('a', 'FR', _d(2019, 12, 30), _d(2020, 1, 2)),
      ])[SurpriseBadgeIds.newYearAbroad]!;
      expect(u.tripIds, ['a']);
      expect(u.unlockedAt, _d(2020, 1, 1));
    });

    test('New Year at home does not count when home is known', () {
      final trips = [_trip('a', 'GB', _d(2019, 12, 30), _d(2020, 1, 2))];
      expect(
        SurpriseBadgeEngine.evaluate(trips, homeCountryCode: 'GB'),
        isEmpty,
      );
      expect(SurpriseBadgeEngine.evaluate(trips), hasLength(1));
    });

    test('three countries in one day', () {
      final trips = [
        _trip('fr', 'FR', _d(2021, 7, 1), _d(2021, 7, 10)),
        _trip('ch', 'CH', _d(2021, 7, 10), _d(2021, 7, 10)),
        _trip('it', 'IT', _d(2021, 7, 10), _d(2021, 7, 14)),
      ];
      final u = SurpriseBadgeEngine.evaluate(
          trips)[SurpriseBadgeIds.threeCountriesOneDay]!;
      expect(u.unlockedAt, _d(2021, 7, 10));
      expect(u.tripIds.toSet(), {'fr', 'ch', 'it'});

      // Two countries, even with two trips to one of them, is not enough.
      expect(
        SurpriseBadgeEngine.evaluate([
          _trip('fr', 'FR', _d(2021, 7, 1), _d(2021, 7, 10)),
          _trip('fr2', 'FR', _d(2021, 7, 10), _d(2021, 7, 12)),
          _trip('it', 'IT', _d(2021, 7, 10), _d(2021, 7, 14)),
        ]).containsKey(SurpriseBadgeIds.threeCountriesOneDay),
        isFalse,
      );
    });

    test('island hopper: three island nations in one calendar year', () {
      final u = SurpriseBadgeEngine.evaluate([
        _trip('mt', 'MT', _d(2022, 3, 1), _d(2022, 3, 5)),
        _trip('cy', 'CY', _d(2022, 5, 1), _d(2022, 5, 5)),
        _trip('fr', 'FR', _d(2022, 6, 1), _d(2022, 6, 5)),
        _trip('is', 'IS', _d(2022, 8, 1), _d(2022, 8, 5)),
      ])[SurpriseBadgeIds.islandHopper]!;
      expect(u.unlockedAt, _d(2022, 8, 1));
      expect(u.tripIds, ['mt', 'cy', 'is']);

      expect(
        SurpriseBadgeEngine.evaluate([
          _trip('mt', 'MT', _d(2021, 3, 1), _d(2021, 3, 5)),
          _trip('cy', 'CY', _d(2022, 5, 1), _d(2022, 5, 5)),
          _trip('is', 'IS', _d(2023, 8, 1), _d(2023, 8, 5)),
        ]),
        isEmpty,
      );
    });

    test('same place 10 years apart', () {
      expect(
        SurpriseBadgeEngine.evaluate([
          _trip('a', 'FR', _d(2010, 6, 2), _d(2010, 6, 9)),
          _trip('b', 'FR', _d(2020, 6, 1), _d(2020, 6, 9)),
        ]),
        isEmpty,
        reason: 'one day short of 10 years',
      );
      final u = SurpriseBadgeEngine.evaluate([
        _trip('a', 'FR', _d(2010, 6, 1), _d(2010, 6, 9)),
        _trip('x', 'IT', _d(2005, 6, 1), _d(2005, 6, 9)),
        _trip('b', 'FR', _d(2020, 6, 1), _d(2020, 6, 9)),
        _trip('c', 'FR', _d(2024, 6, 1), _d(2024, 6, 9)),
      ])[SurpriseBadgeIds.samePlaceTenYears]!;
      expect(u.tripIds, ['a', 'b']);
      expect(u.unlockedAt, _d(2020, 6, 1));
    });

    test('dateless trips are ignored', () {
      expect(
        SurpriseBadgeEngine.evaluate([
          _trip('a', 'FR', DateTime.utc(1970), DateTime.utc(1971, 1, 2)),
        ]),
        isEmpty,
      );
    });

    test('at least half the badges are earnable with one journey', () {
      // One journey: Malta → Cyprus → Iceland over New Year, three
      // countries on one travel day.
      final unlocked = SurpriseBadgeEngine.evaluate([
        _trip('mt', 'MT', _d(2022, 12, 28), _d(2022, 12, 30)),
        _trip('cy', 'CY', _d(2022, 12, 30), _d(2022, 12, 30)),
        _trip('is', 'IS', _d(2022, 12, 30), _d(2023, 1, 3)),
      ]);
      expect(
        unlocked.keys.toSet(),
        {
          SurpriseBadgeIds.newYearAbroad,
          SurpriseBadgeIds.threeCountriesOneDay,
          SurpriseBadgeIds.islandHopper,
        },
      );
      expect(unlocked.length * 2, greaterThanOrEqualTo(kSurpriseBadges.length));
    });

    test('unlock is stable as history back-fills', () {
      final base = [_trip('a', 'FR', _d(2019, 12, 30), _d(2020, 1, 2))];
      final before = SurpriseBadgeEngine.evaluate(base);
      final after = SurpriseBadgeEngine.evaluate([
        ...base,
        _trip('old', 'IT', _d(2015, 12, 30), _d(2016, 1, 2)),
      ]);
      final diff = diffJourneyRewards(
        previousRecords: const {},
        currentRecords: const {},
        previousSurprises: before,
        currentSurprises: after,
      );
      expect(diff.newSurprises, isEmpty);
      expect(after[SurpriseBadgeIds.newYearAbroad]!.tripIds, ['old']);
    });

    test('diff reports newly unlocked surprises in date order', () {
      final current = SurpriseBadgeEngine.evaluate([
        _trip('a', 'FR', _d(2010, 6, 1), _d(2010, 6, 9)),
        _trip('b', 'FR', _d(2020, 12, 30), _d(2021, 1, 2)),
      ]);
      final diff = diffJourneyRewards(
        previousRecords: const {},
        currentRecords: const {},
        currentSurprises: current,
      );
      expect(diff.newSurprises.map((s) => s.badgeId), [
        SurpriseBadgeIds.samePlaceTenYears,
        SurpriseBadgeIds.newYearAbroad,
      ]);
    });
  });
}
