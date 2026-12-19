import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/ux_v3_flags.dart';
import 'package:mobile_flutter/features/badges/badges_model.dart';
import 'package:mobile_flutter/features/badges/badges_providers.dart';
import 'package:mobile_flutter/features/badges/badges_screen.dart';
import 'package:mobile_flutter/features/journey/model/journey_model.dart';
import 'package:mobile_flutter/features/journey/records_providers.dart';
import 'package:mobile_flutter/features/journey/widgets/journey_record_node.dart';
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

void main() {
  final trips = [
    _t('a', 'FR', DateTime(2020, 5, 1), 3),
    _t('b', 'IT', DateTime(2021, 5, 1), 12),
    _t('c', 'ES', DateTime(2022, 5, 1), 4),
  ];

  test('a record sits just above (after) its holder trip', () {
    final model = JourneyModel.build(
      trips: trips,
      unlocks: const [],
      records: {
        PersonalRecordIds.longestTrip: PersonalRecord(
          id: PersonalRecordIds.longestTrip,
          value: 12,
          setAt: DateTime(2021, 5, 13),
          tripIds: const ['b'],
        ),
      },
    );
    final items = model.items;
    final r = items.indexWhere((i) => i is JourneyRecord);
    expect(r, greaterThanOrEqualTo(0));
    final next = items[r + 1];
    expect(next, isA<JourneyTrip>());
    expect((next as JourneyTrip).trip.id, 'b');
    final header2021 = items.whereType<JourneySectionHeader>().firstWhere(
      (h) => h.year == 2021,
    );
    expect(header2021.recordCount, 1);
  });

  test(
    'a year record sits at that year\'s latest trip; unknown trips skip',
    () {
      final model = JourneyModel.build(
        trips: trips,
        unlocks: const [],
        records: {
          PersonalRecordIds.mostCountriesInYear: PersonalRecord(
            id: PersonalRecordIds.mostCountriesInYear,
            value: 2,
            setAt: DateTime(2022, 5, 1),
            tripIds: const ['a', 'c'],
            year: 2022,
          ),
          PersonalRecordIds.mostPhotosOnTrip: PersonalRecord(
            id: PersonalRecordIds.mostPhotosOnTrip,
            value: 9,
            setAt: DateTime(2019),
            tripIds: const ['gone'],
          ),
        },
      );
      final records = model.items.whereType<JourneyRecord>().toList();
      expect(records.map((r) => r.recordId), [
        PersonalRecordIds.mostCountriesInYear,
      ]);
      final i = model.items.indexOf(records.single);
      expect((model.items[i + 1] as JourneyTrip).trip.id, 'c');
    },
  );

  test('surprise badges become milestone nodes once unlocked', () {
    final model = JourneyModel.build(
      trips: trips,
      unlocks: const [],
      surprises: {
        SurpriseBadgeIds.newYearAbroad: SurpriseUnlock(
          badgeId: SurpriseBadgeIds.newYearAbroad,
          unlockedAt: DateTime(2021, 1, 1),
          tripIds: const ['b'],
        ),
      },
    );
    final m = model.items.whereType<JourneyMilestone>().single;
    expect(m.achievement.id, SurpriseBadgeIds.newYearAbroad);
    expect(m.achievement.hidden, isTrue);
  });

  test('record value labels', () {
    PersonalRecord r(String id, num v, {int? year}) =>
        PersonalRecord(id: id, value: v, setAt: DateTime(2020), year: year);
    expect(recordValueLabel(r(PersonalRecordIds.longestTrip, 21)), '21 nights');
    expect(
      recordValueLabel(r(PersonalRecordIds.mostCountriesInYear, 8, year: 2024)),
      '8 countries in 2024',
    );
    expect(
      recordValueLabel(r(PersonalRecordIds.furthestSouth, -33.87)),
      '33.9°S',
    );
    expect(
      recordValueLabel(r(PersonalRecordIds.furthestEast, 151.2)),
      '151.2°E',
    );
  });

  testWidgets('record node on the path opens the record sheet', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final record = PersonalRecord(
      id: PersonalRecordIds.longestTrip,
      value: 12,
      setAt: DateTime(2021, 5, 13),
      tripIds: const ['b'],
    );
    await tester.pumpWidget(
      journeyApp(
        trips: trips,
        phase2: true,
        extra: [
          personalRecordsProvider.overrideWith(
            (ref) async => {record.id: record},
          ),
          surpriseBadgesProvider.overrideWith((ref) async => const {}),
          // M363 opens the Badges screen instead; flag-off behaviour here.
          uxV3FlagsProvider.overrideWithValue(UxV3Flags.off),
        ],
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final node = find.byKey(
      const ValueKey('journey_record_${PersonalRecordIds.longestTrip}'),
    );
    expect(node, findsOneWidget);
    await tester.ensureVisible(node);
    await tester.tap(node);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const Key('journey_record_sheet')), findsOneWidget);
    expect(find.text('12 nights'), findsWidgets);
    expect(find.text('Italy'), findsWidgets);
  });

  testWidgets('M363: with ux_v3_progress a record tap opens Badges on it', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final record = PersonalRecord(
      id: PersonalRecordIds.longestTrip,
      value: 12,
      setAt: DateTime(2021, 5, 13),
      tripIds: const ['b'],
    );
    await tester.pumpWidget(
      journeyApp(
        trips: trips,
        phase2: true,
        extra: [
          personalRecordsProvider.overrideWith(
            (ref) async => {record.id: record},
          ),
          surpriseBadgesProvider.overrideWith((ref) async => const {}),
          uxV3FlagsProvider.overrideWithValue(UxV3Flags.allOn),
          badgesModelProvider.overrideWith(
            (ref) async => BadgesModel.build(
              unlockedAt: const {},
              progress: AchievementProgress.empty,
              records: {record.id: record},
            ),
          ),
        ],
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final node = find.byKey(
      const ValueKey('journey_record_${PersonalRecordIds.longestTrip}'),
    );
    await tester.ensureVisible(node);
    await tester.tap(node);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(BadgesScreen), findsOneWidget);
    expect(find.byKey(const Key('badge-detail-sheet')), findsOneWidget);
  });

  testWidgets('phase 2 off: no record nodes', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(journeyApp(trips: trips));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(JourneyRecordNode), findsNothing);
  });
}
