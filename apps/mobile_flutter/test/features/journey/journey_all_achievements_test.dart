import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/journey/model/journey_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'journey_test_harness.dart';

/// Oldest-first description of the path.
List<String> _chrono(List<JourneyItem> items) => [
  for (final i in items.reversed)
    switch (i) {
      JourneySectionHeader(:final year) => 'Y$year',
      JourneyTrip(:final trip) => trip.id,
      JourneyMilestone(:final achievement) => 'A:${achievement.id}',
      JourneyCluster(:final milestones) =>
        'C:${milestones.map((m) => m.achievement.id).join('+')}',
      JourneyNext() => 'next',
      JourneyRecord() => 'record',
      JourneyTripUnit() => 'unit',
    },
];

JourneyModel _build(
  List<String> ids, {
  Map<String, DateTime> dates = const {},
  List<JourneyHeritageVisit> heritage = const [],
  required List trips,
}) => JourneyModel.build(
  trips: trips.cast(),
  unlocks: [for (final id in ids) JourneyUnlock(id, unlockedAt: dates[id])],
  allAchievements: true,
  heritageVisits: heritage,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // Back-filled history: every unlock stamped with the first scan time.
  final scan = DateTime(2026, 12, 1);

  group('placement (all categories)', () {
    final trips = [
      journeyTrip('t1', 'FR', DateTime(2015, 5)),
      journeyTrip('t2', 'JP', DateTime(2016, 5)),
      journeyTrip('t3', 'IT', DateTime(2017, 5)),
      journeyTrip('t4', 'ES', DateTime(2018, 5)),
      journeyTrip('t5', 'PT', DateTime(2019, 5)),
    ];

    test('each category is placed at its crossing trip', () {
      final ids = [
        'countries_3',
        'continents_2',
        'trips_5',
        'continent_europe_3',
        'passport_10',
        'whs_1',
      ];
      final m = _build(
        ids,
        trips: trips,
        dates: {for (final id in ids) id: scan},
        heritage: [
          JourneyHeritageVisit(
            firstSeen: DateTime(2018, 5, 3),
            category: 'cultural',
          ),
        ],
      );
      final c = _chrono(m.items);
      expect(c.indexOf('A:continents_2'), c.indexOf('t2') + 1);
      expect(c.indexOf('A:countries_3'), c.indexOf('t3') + 1);
      // t4 (ES) is the 3rd European country and the UNESCO visit → cluster.
      expect(c[c.indexOf('t4') + 1], 'C:continent_europe_3+whs_1');
      // t5 = 5th trip: trips_5 and passport_10 (5 trips) → cluster.
      expect(c[c.indexOf('t5') + 1], 'C:trips_5+passport_10');
    });

    test('year_countries is placed in the year that reached the count', () {
      final yearTrips = [
        journeyTrip('a', 'FR', DateTime(2018, 1)),
        journeyTrip('b', 'IT', DateTime(2018, 3)),
        journeyTrip('c', 'ES', DateTime(2018, 6)),
        journeyTrip('d', 'PT', DateTime(2019, 6)),
      ];
      final m = _build(
        ['year_countries_3'],
        trips: yearTrips,
        dates: {'year_countries_3': scan},
      );
      final c = _chrono(m.items);
      expect(c.indexOf('A:year_countries_3'), c.indexOf('c') + 1);
    });

    test('a live unlock dated during a trip uses unlockedAt', () {
      // UNESCO with no visits list: placed by its unlock date.
      final m = _build(
        ['whs_1'],
        trips: trips,
        dates: {'whs_1': DateTime(2016, 8)},
      );
      final c = _chrono(m.items);
      expect(c.indexOf('A:whs_1'), c.indexOf('t2') + 1);
    });

    test('a back-filled unlock goes to the crossing trip, not scan time', () {
      final m = _build(
        ['countries_5'],
        trips: trips,
        dates: {'countries_5': scan},
      );
      final c = _chrono(m.items);
      expect(c.last, 'A:countries_5');
      expect(c.indexOf('A:countries_5'), c.indexOf('t5') + 1);
    });

    test('no crossing and no date: left off the path', () {
      final m = _build(['whs_5'], trips: trips);
      expect(m.items.whereType<JourneyMilestone>(), isEmpty);
    });
  });

  group('clusters', () {
    test('several badges on one trip form one cluster', () {
      final m = _build(
        ['countries_1', 'trips_1'],
        trips: [journeyTrip('t1', 'FR', DateTime(2020, 1))],
        dates: {'countries_1': scan, 'trips_1': scan},
      );
      final cluster = m.items.whereType<JourneyCluster>().single;
      expect(cluster.milestones.map((x) => x.achievement.id), [
        'countries_1',
        'trips_1',
      ]);
    });

    test('at most one cluster per year section', () {
      final trips = [
        journeyTrip('t1', 'FR', DateTime(2020, 1)),
        journeyTrip('t2', 'IT', DateTime(2020, 3)),
        journeyTrip('t3', 'JP', DateTime(2020, 6)),
      ];
      // t1: countries_1 + trips_1; t3: countries_3 + trips_3 + continents_2.
      final ids = [
        'countries_1',
        'trips_1',
        'countries_3',
        'trips_3',
        'continents_2',
      ];
      final m = _build(
        ids,
        trips: trips,
        dates: {for (final id in ids) id: scan},
      );
      final clusters = m.items.whereType<JourneyCluster>().toList();
      expect(clusters, hasLength(1));
      expect(clusters.single.milestones, hasLength(5));
      final c = _chrono(m.items);
      expect(c.indexOf(c.firstWhere((x) => x.startsWith('C:'))), c.length - 1);
    });

    test('flag off: only country badges, no clusters (unchanged)', () {
      final m = JourneyModel.build(
        trips: [journeyTrip('t1', 'FR', DateTime(2020, 1))],
        unlocks: const [JourneyUnlock('countries_1'), JourneyUnlock('trips_1')],
      );
      expect(m.items.whereType<JourneyCluster>(), isEmpty);
      expect(
        m.items.whereType<JourneyMilestone>().single.achievement.id,
        'countries_1',
      );
    });

    test('a cluster is new when any badge is new', () {
      final m = JourneyModel.build(
        trips: [journeyTrip('t1', 'FR', DateTime(2020, 1))],
        unlocks: const [JourneyUnlock('countries_1'), JourneyUnlock('trips_1')],
        allAchievements: true,
        seenIds: {'t1', 'countries_1'},
      );
      expect(m.items.whereType<JourneyCluster>().single.isNew, isTrue);
    });
  });

  testWidgets('cluster node opens the list sheet', (tester) async {
    await tester.pumpWidget(
      journeyApp(
        trips: [journeyTrip('t1', 'FR', DateTime(2020, 1))],
        unlocked: const {'countries_1', 'trips_1'},
      ),
    );
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final cluster = find.byKey(const ValueKey('journey_cluster'));
    expect(cluster, findsOneWidget);
    expect(find.text('+2'), findsOneWidget);
    await tester.tap(cluster);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('First Stamp'), findsWidgets);
    expect(find.text('First Trip'), findsOneWidget);
  });
}
