import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/experiments/experiment_service.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/features/journey/journey_providers.dart';
import 'package:mobile_flutter/features/journey/quokka_guide.dart';
import 'package:mobile_flutter/features/settings/journey_settings_tiles.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'journey_test_harness.dart';

// M343 wiring: `exp_next_goal_ranking` and `exp_quokka`.

final _trips = [
  journeyTrip('t1', 'FR', DateTime(2019, 4)),
  journeyTrip('t2', 'IT', DateTime(2020, 6)),
  journeyTrip('t3', 'ES', DateTime(2021, 6)),
  journeyTrip('t4', 'PT', DateTime(2022, 6)),
];

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<List<NextGoal>> _loadedGoals(ExperimentAssignments a) async {
  final c = ProviderContainer(
    overrides: [
      experimentAssignmentsProvider.overrideWithValue(a),
      tripListProvider.overrideWith((ref) async => _trips),
      unlockedAchievementIdsProvider.overrideWith(
        (ref) async => {'countries_1', 'countries_3', 'trips_1', 'trips_3'},
      ),
      effectiveVisitsProvider.overrideWith(
        (ref) async => [
          for (final t in _trips)
            EffectiveVisitedCountry(
              countryCode: t.countryCode,
              hasPhotoEvidence: true,
              firstSeen: DateTime(2019),
            ),
        ],
      ),
      visitedHeritageProvider.overrideWith((ref) async => const []),
    ],
  );
  addTearDown(c.dispose);
  // The inputs are futures: let them load before reading the goals.
  await c.read(tripListProvider.future);
  await c.read(unlockedAchievementIdsProvider.future);
  await c.read(effectiveVisitsProvider.future);
  await c.read(visitedHeritageProvider.future);
  return c.read(journeyGoalsProvider);
}

void main() {
  group('exp_next_goal_ranking', () {
    test(
      'reachable_first (default) weighs goals that need a trip less',
      () async {
        final goals = await _loadedGoals(const ExperimentAssignments());
        expect(goals, isNotEmpty);
        // countries_5 / trips_5 at 4/5 need a trip: 0.8 × 0.6.
        expect(goals.first.score, closeTo(0.48, 1e-9));
      },
    );

    test('closest_first ranks by progress alone', () async {
      final goals = await _loadedGoals(
        const ExperimentAssignments(
          nextGoalRanking: NextGoalRanking.closestFirst,
        ),
      );
      expect(goals.first.score, closeTo(0.8, 1e-9));
      expect(goals.first.remaining, 1);
      for (final g in goals) {
        expect(g.score, closeTo(g.progress, 1e-9));
      }
    });
  });

  group('exp_quokka', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    testWidgets('on (default): the guide shows', (tester) async {
      await tester.pumpWidget(journeyApp(trips: _trips, phase2: true));
      await _settle(tester);
      expect(find.byKey(const Key('journey_quokka')), findsOneWidget);
    });

    testWidgets('off: no guide, and the stored choice is untouched', (
      tester,
    ) async {
      await tester.pumpWidget(
        journeyApp(
          trips: _trips,
          phase2: true,
          extra: [
            experimentAssignmentsProvider.overrideWithValue(
              const ExperimentAssignments(quokka: QuokkaVariant.off),
            ),
          ],
        ),
      );
      await _settle(tester);
      expect(find.byKey(const Key('journey_quokka')), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(QuokkaGuideStore.kHiddenKey), isNull);
    });

    Widget settings(QuokkaVariant v) => ProviderScope(
      overrides: [
        experimentAssignmentsProvider.overrideWithValue(
          ExperimentAssignments(quokka: v),
        ),
      ],
      child: const MaterialApp(
        home: Scaffold(body: Column(children: [QuokkaGuideSwitch()])),
      ),
    );

    testWidgets('Settings switch shows only in the on arm', (tester) async {
      await tester.pumpWidget(settings(QuokkaVariant.on));
      await tester.pump();
      expect(find.byKey(const Key('settings-quokka-guide')), findsOneWidget);
      await tester.pumpWidget(settings(QuokkaVariant.off));
      await tester.pump();
      expect(find.byKey(const Key('settings-quokka-guide')), findsNothing);
    });
  });
}
