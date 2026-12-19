import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/journey/model/journey_model.dart';
import 'package:shared_models/shared_models.dart';

TripRecord _trip(String id, String cc, DateTime start) => TripRecord(
  id: id,
  countryCode: cc,
  startedOn: start,
  endedOn: start.add(const Duration(days: 5)),
  photoCount: 3,
  isManual: false,
);

/// Oldest-first view of the items (the model returns newest first).
List<JourneyItem> _chrono(JourneyModel m) => m.items.reversed.toList();

String _describe(JourneyItem i) => switch (i) {
  JourneySectionHeader(:final year) => 'Y$year',
  JourneyTrip(:final trip, :final isFirstVisit, :final runningUniqueCount) =>
    '${trip.countryCode}${isFirstVisit ? '*' : ''}#$runningUniqueCount',
  JourneyMilestone(:final achievement) => 'A:${achievement.id}',
  JourneyNext() => 'next',
  JourneyCluster() => 'cluster',
  JourneyRecord() => 'record',
  JourneyTripUnit() => 'unit',
};

void main() {
  test('empty: no items, zero stats', () {
    final m = JourneyModel.build(
      trips: const [],
      unlocks: const [],
      now: DateTime(2026, 12, 17),
    );
    expect(m.isEmpty, isTrue);
    expect(m.items, isEmpty);
    expect(m.stats.countryCount, 0);
    expect(m.stats.sinceYear, 2026);
    expect(m.newIds, isEmpty);
  });

  test('one trip: header then a first-visit trip', () {
    final m = JourneyModel.build(
      trips: [_trip('t1', 'jp', DateTime(2019, 4, 2))],
      unlocks: const [],
    );
    expect(_chrono(m).map(_describe), ['Y2019', 'jp*#1']);
    final header = m.items.last as JourneySectionHeader;
    expect(header.countryCount, 1);
    expect(header.continentCount, 1);
    expect(m.stats.countryCount, 1);
    expect(m.stats.visitedContinents, {'Asia'});
    expect(m.stats.sinceYear, 2019);
  });

  test('same country twice: second trip is a repeat, count unchanged', () {
    final m = JourneyModel.build(
      trips: [
        _trip('t1', 'FR', DateTime(2018, 5)),
        _trip('t2', 'FR', DateTime(2018, 9)),
      ],
      unlocks: const [],
    );
    expect(_chrono(m).map(_describe), ['Y2018', 'FR*#1', 'FR#1']);
  });

  test('achievement placed right after the crossing trip', () {
    final m = JourneyModel.build(
      trips: [
        _trip('t1', 'FR', DateTime(2017, 1)),
        _trip('t2', 'IT', DateTime(2017, 3)),
        _trip('t3', 'IT', DateTime(2017, 4)),
        _trip('t4', 'ES', DateTime(2017, 6)),
        _trip('t5', 'PT', DateTime(2017, 8)),
      ],
      unlocks: [
        JourneyUnlock('countries_1', unlockedAt: DateTime(2020)),
        const JourneyUnlock('countries_3'),
        // Non-country achievements are not placed on the path (yet).
        const JourneyUnlock('trips_5'),
      ],
    );
    expect(_chrono(m).map(_describe), [
      'Y2017',
      'FR*#1',
      'A:countries_1',
      'IT*#2',
      'IT#2',
      'ES*#3',
      'A:countries_3',
      'PT*#4',
    ]);
    final first = m.items.whereType<JourneyMilestone>().last;
    expect(first.unlockedAt, DateTime(2020));
  });

  test('several achievements crossed by one trip stay in threshold order', () {
    final day = DateTime(2022, 7, 1);
    final m = JourneyModel.build(
      trips: [
        for (final (i, cc) in ['FR', 'IT', 'ES', 'PT', 'DE'].indexed)
          _trip('t$i', cc, day),
      ],
      unlocks: const [
        JourneyUnlock('countries_5'),
        JourneyUnlock('countries_1'),
        JourneyUnlock('countries_3'),
      ],
    );
    final described = _chrono(m).map(_describe).toList();
    expect(described.first, 'Y2022');
    expect(described.indexOf('A:countries_1'), 2);
    expect(described.indexOf('A:countries_3'), 5);
    expect(described.last, 'A:countries_5');
    expect(described.where((d) => d.startsWith('A:')), hasLength(3));
  });

  test('unlocked achievement whose threshold is never reached is omitted', () {
    final m = JourneyModel.build(
      trips: [_trip('t1', 'FR', DateTime(2020))],
      unlocks: const [
        JourneyUnlock('countries_1'),
        JourneyUnlock('countries_10'),
      ],
    );
    expect(_chrono(m).map(_describe), ['Y2020', 'FR*#1', 'A:countries_1']);
  });

  test('out-of-order trips are sorted chronologically, newest first', () {
    final m = JourneyModel.build(
      trips: [
        _trip('t3', 'JP', DateTime(2021, 2)),
        _trip('t1', 'FR', DateTime(2015, 6)),
        _trip('t2', 'FR', DateTime(2019, 1)),
      ],
      unlocks: const [],
    );
    expect(_chrono(m).map(_describe), [
      'Y2015',
      'FR*#1',
      'Y2019',
      'FR#1',
      'Y2021',
      'JP*#2',
    ]);
    expect(m.items.first, isA<JourneyTrip>());
    expect(m.stats.sinceYear, 2015);
    // Source order is kept for consumers that need it (share card).
    expect(m.trips.map((t) => t.id), ['t3', 't1', 't2']);
  });

  test('year header counts distinct countries and continents', () {
    final m = JourneyModel.build(
      trips: [
        _trip('a', 'FR', DateTime(2017, 1)),
        _trip('b', 'FR', DateTime(2017, 2)),
        _trip('c', 'JP', DateTime(2017, 3)),
      ],
      unlocks: const [],
    );
    final header = m.items.whereType<JourneySectionHeader>().single;
    expect(header.countryCount, 2);
    expect(header.continentCount, 2);
  });

  group('seen ids', () {
    final trips = [
      _trip('t1', 'FR', DateTime(2017)),
      _trip('t2', 'IT', DateTime(2018)),
    ];

    test('null seen set flags nothing new', () {
      final m = JourneyModel.build(
        trips: trips,
        unlocks: const [JourneyUnlock('countries_1')],
      );
      expect(m.newIds, isEmpty);
      expect(m.items.whereType<JourneyTrip>().any((t) => t.isNew), isFalse);
    });

    test('unseen trips and achievements are flagged new', () {
      final m = JourneyModel.build(
        trips: trips,
        unlocks: const [JourneyUnlock('countries_1')],
        seenIds: {'t1'},
      );
      expect(m.newIds, {'t2', 'countries_1'});
      final byId = {
        for (final t in m.items.whereType<JourneyTrip>()) t.trip.id: t.isNew,
      };
      expect(byId, {'t1': false, 't2': true});
      expect(m.items.whereType<JourneyMilestone>().single.isNew, isTrue);
    });
  });

  group('filterJourneyItems', () {
    final items =
        JourneyModel.build(
          trips: [
            _trip('a', 'FR', DateTime(2017, 1)),
            _trip('b', 'US', DateTime(2017, 2)),
            _trip('c', 'FR', DateTime(2017, 3)),
          ],
          unlocks: const [JourneyUnlock('countries_1')],
        ).items;

    test('no filter returns the same list', () {
      expect(identical(filterJourneyItems(items), items), isTrue);
    });

    test('continent filter hides milestones earned on other continents', () {
      // countries_1 is earned on the first trip (France).
      final f = filterJourneyItems(items, activeContinent: 'Americas');
      expect(f.whereType<JourneyTrip>().map((t) => t.trip.id), ['b']);
      expect(f.whereType<JourneyMilestone>(), isEmpty);
      final h = f.whereType<JourneySectionHeader>().single;
      expect(h.countryCount, 1);
      expect(h.continentCount, 1);
    });

    test('continent filter keeps milestones earned there', () {
      final f = filterJourneyItems(items, activeContinent: 'Europe');
      expect(f.whereType<JourneyTrip>().map((t) => t.trip.id), ['c', 'a']);
      expect(f.whereType<JourneyMilestone>().map((m) => m.achievement.id), [
        'countries_1',
      ]);
    });

    test('drops a year header with nothing left under it', () {
      final two =
          JourneyModel.build(
            trips: [
              _trip('a', 'FR', DateTime(2016, 1)),
              _trip('b', 'US', DateTime(2017, 2)),
            ],
            unlocks: const [],
          ).items;
      final f = filterJourneyItems(two, activeContinent: 'Europe');
      expect(f.whereType<JourneySectionHeader>().map((h) => h.year), [2016]);
    });

    test('Africa Explorer hidden under Europe, shown under Africa', () {
      final trips = [
        _trip('fr', 'FR', DateTime(2018, 1)),
        for (final (i, cc) in ['MA', 'EG', 'KE', 'TZ', 'ZA'].indexed)
          _trip('af$i', cc, DateTime(2019, i + 1)),
      ];
      final all =
          JourneyModel.build(
            trips: trips,
            unlocks: const [JourneyUnlock('continent_africa_3')],
            allAchievements: true,
          ).items;
      bool hasAfrica(List<JourneyItem> xs) => xs.any(
        (x) =>
            (x is JourneyMilestone &&
                x.achievement.title == 'Africa Explorer') ||
            (x is JourneyCluster &&
                x.milestones.any(
                  (m) => m.achievement.title == 'Africa Explorer',
                )),
      );
      expect(hasAfrica(all), isTrue);
      expect(
        hasAfrica(filterJourneyItems(all, activeContinent: 'Europe')),
        isFalse,
      );
      expect(
        hasAfrica(filterJourneyItems(all, activeContinent: 'Africa')),
        isTrue,
      );
    });

    test('first-visit filter drops repeats', () {
      final f = filterJourneyItems(items, firstVisitOnly: true);
      expect(f.whereType<JourneyTrip>().map((t) => t.trip.id), ['b', 'a']);
    });
  });

  test('analytics types are stable', () {
    expect(const JourneyRecord(recordId: 'x').analyticsType, 'record');
    expect(const JourneyCluster([]).analyticsType, 'cluster');
    expect(const JourneyNext(goalId: 'g', progress: 0).analyticsType, 'next');
  });
}
