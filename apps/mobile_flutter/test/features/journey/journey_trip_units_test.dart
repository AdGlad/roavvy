import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/country_names.dart';
import 'package:mobile_flutter/features/journey/model/journey_model.dart';
import 'package:mobile_flutter/features/journey/model/trip_unit_title.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'journey_test_harness.dart';

TripRecord _t(String id, String cc, DateTime start, int nights) => TripRecord(
  id: id,
  countryCode: cc,
  startedOn: start,
  endedOn: start.add(Duration(days: nights)),
  photoCount: 3,
  isManual: false,
);

List<JourneyItem> _units(List<TripRecord> trips, {int gap = 3}) =>
    JourneyModel.build(
      trips: trips,
      unlocks: const [],
      tripUnitGapDays: gap,
    ).items;

void main() {
  group('groupTripRuns / applyTripUnits', () {
    test('gap of 3 days joins; 4 days does not', () {
      final joined = _units([
        _t('a', 'TH', DateTime(2024, 3, 1), 5), // ends 6th
        _t('b', 'VN', DateTime(2024, 3, 9), 4), // starts 3 days later
      ]);
      expect(joined.whereType<JourneyTripUnit>(), hasLength(1));
      expect(joined.whereType<JourneyTrip>(), isEmpty);

      final apart = _units([
        _t('a', 'TH', DateTime(2024, 3, 1), 5),
        _t('b', 'VN', DateTime(2024, 3, 10), 4), // 4 days later
      ]);
      expect(apart.whereType<JourneyTripUnit>(), isEmpty);
      expect(apart.whereType<JourneyTrip>(), hasLength(2));
    });

    test('the gap is configurable', () {
      final items = _units([
        _t('a', 'TH', DateTime(2024, 3, 1), 5),
        _t('b', 'VN', DateTime(2024, 3, 10), 4),
      ], gap: 4);
      expect(items.whereType<JourneyTripUnit>(), hasLength(1));
    });

    test('overlapping trips join, ordered oldest first', () {
      final items = _units([
        _t('c', 'KH', DateTime(2024, 3, 12), 3),
        _t('a', 'TH', DateTime(2024, 3, 1), 10),
        _t('b', 'LA', DateTime(2024, 3, 4), 2), // inside a
      ]);
      final unit = items.whereType<JourneyTripUnit>().single;
      expect(unit.trips.map((t) => t.trip.id), ['a', 'b', 'c']);
      expect(unit.start, DateTime(2024, 3, 1));
      expect(unit.end, DateTime(2024, 3, 15));
      expect(unit.countryCodes, ['TH', 'LA', 'KH']);
    });

    test('a one-country run stays plain trip nodes', () {
      final items = _units([
        _t('a', 'FR', DateTime(2024, 3, 1), 2),
        _t('b', 'FR', DateTime(2024, 3, 4), 2),
      ]);
      expect(items.whereType<JourneyTripUnit>(), isEmpty);
      expect(items.whereType<JourneyTrip>(), hasLength(2));
    });

    test('a unit across the new year appears once, no empty header', () {
      final items = _units([
        _t('old', 'GB', DateTime(2023, 6, 1), 3),
        _t('a', 'AT', DateTime(2023, 12, 28), 4), // ends 1 Jan
        _t('b', 'CZ', DateTime(2024, 1, 2), 3),
      ]);
      final units = items.whereType<JourneyTripUnit>().toList();
      expect(units, hasLength(1));
      expect(units.single.trips.map((t) => t.trip.id), ['a', 'b']);
      final headers = [
        for (final h in items.whereType<JourneySectionHeader>()) h.year,
      ];
      // 2024's section holds the unit (placed at its newest trip); 2023
      // keeps the GB trip. No header is left empty.
      expect(headers, [2024, 2023]);
      expect(items.first, isA<JourneyTripUnit>());
    });

    test('headers carry the section badge count', () {
      final model = JourneyModel.build(
        trips: [
          _t('a', 'FR', DateTime(2020, 1, 1), 2),
          _t('b', 'IT', DateTime(2021, 1, 1), 2),
        ],
        unlocks: const [JourneyUnlock('countries_1')],
        tripUnitGapDays: 3,
      );
      final h = {
        for (final x in model.items.whereType<JourneySectionHeader>())
          x.year: x.badgeCount,
      };
      expect(h[2020], 1);
      expect(h[2021], 0);
    });

    test('filters keep only the matching members of a unit', () {
      final items = _units([
        _t('a', 'FR', DateTime(2024, 3, 1), 2),
        _t('b', 'JP', DateTime(2024, 3, 4), 2),
        _t('c', 'TH', DateTime(2024, 3, 7), 2),
        _t('d', 'DE', DateTime(2024, 3, 10), 2),
      ]);
      final asia = filterJourneyItems(items, activeContinent: 'Asia');
      final unit = asia.whereType<JourneyTripUnit>().single;
      expect(unit.countryCodes, ['JP', 'TH']);
      final europe = filterJourneyItems(items, activeContinent: 'Europe');
      expect(europe.whereType<JourneyTripUnit>().single.countryCodes, [
        'FR',
        'DE',
      ]);
      // A single match becomes a plain trip node.
      final two = _units([
        _t('a', 'FR', DateTime(2024, 3, 1), 2),
        _t('b', 'JP', DateTime(2024, 3, 4), 2),
      ]);
      final one = filterJourneyItems(two, activeContinent: 'Asia');
      expect(one.whereType<JourneyTripUnit>(), isEmpty);
      expect(one.whereType<JourneyTrip>().single.trip.countryCode, 'JP');
      expect(
        filterJourneyItems(
          two,
          activeContinent: 'Africa',
        ).whereType<JourneyTripUnit>(),
        isEmpty,
      );
      expect(
        filterJourneyItems(
          items,
          activeContinent: 'Africa',
        ).whereType<JourneyTripUnit>(),
        isEmpty,
      );
    });
  });

  group('TripUnitTitler', () {
    final countryNames = kCountryNames.values.toSet();

    test('never a single country name; stable per unit', () {
      final runs = [
        [_t('x1', 'FR', DateTime(2024), 2), _t('x2', 'BE', DateTime(2024), 2)],
        [_t('y1', 'GB', DateTime(2024), 2), _t('y2', 'IE', DateTime(2024), 2)],
        [_t('z1', 'TH', DateTime(2024), 2), _t('z2', 'VN', DateTime(2024), 2)],
      ];
      for (final run in runs) {
        final a = TripUnitTitler()(run);
        final b = TripUnitTitler()(run);
        expect(countryNames.contains(a), isFalse, reason: a);
        expect(a, b);
      }
    });

    test('titles vary across units on one path', () {
      final titler = TripUnitTitler();
      final titles = [
        for (var i = 0; i < 3; i++)
          titler([
            _t('e$i', 'FR', DateTime(2020 + i), 2),
            _t('f$i', 'DE', DateTime(2020 + i), 2),
          ]),
      ];
      expect(titles.toSet(), hasLength(3));
    });

    test('subtitle reads length, countries and month', () {
      final unit =
          _units([
            _t('a', 'TH', DateTime(2024, 3, 1), 10),
            _t('b', 'VN', DateTime(2024, 3, 12), 9),
          ]).whereType<JourneyTripUnit>().single;
      expect(tripUnitSubtitle(unit), '3 weeks · 2 countries · Mar 2024');
    });
  });

  group('Journey screen, phase 2', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));
    final trips = [
      journeyTrip('t1', 'GB', DateTime(2019, 4)),
      journeyTrip('t2', 'TH', DateTime(2020, 3, 1)),
      journeyTrip('t3', 'VN', DateTime(2020, 3, 8)),
      journeyTrip('t4', 'FR', DateTime(2021, 6)),
      journeyTrip('t5', 'IT', DateTime(2022, 6)),
    ];

    testWidgets('unit card and year bands; no year jump index', (tester) async {
      await tester.pumpWidget(journeyApp(trips: trips, phase2: true));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(
        find.byKey(const ValueKey('journey_trip_unit_t2')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('journey_year_band_2022')),
        findsOneWidget,
      );
      expect(find.text('2022 · 1 country · 1 continent'), findsOneWidget);
      // The old right-edge year index (4 years) is gone.
      expect(find.text('2019'), findsNothing);
    });

    testWidgets('phase 2 off: no units, the year index stays', (tester) async {
      await tester.pumpWidget(journeyApp(trips: trips));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byKey(const ValueKey('journey_trip_unit_t2')), findsNothing);
      expect(find.text('2019'), findsOneWidget);
    });
  });
}
