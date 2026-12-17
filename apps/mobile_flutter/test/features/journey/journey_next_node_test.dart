import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/journey/model/goal_copy.dart';
import 'package:mobile_flutter/features/journey/model/journey_model.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'journey_test_harness.dart';

final _trips = [
  journeyTrip('t1', 'FR', DateTime(2019, 4)),
  journeyTrip('t2', 'IT', DateTime(2020, 6)),
  journeyTrip('t3', 'ES', DateTime(2021, 8)),
  journeyTrip('t4', 'PT', DateTime(2022, 9)),
];

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('phase 1: next node heads the path and opens the goal sheet', (
    tester,
  ) async {
    final log = RecordingLogger();
    var statsOpened = false;
    await tester.pumpWidget(
      journeyApp(
        trips: _trips,
        unlocked: const {'countries_1', 'countries_3', 'trips_1', 'trips_3'},
        logger: log,
        onStats: () => statsOpened = true,
      ),
    );
    await _settle(tester);

    final node = find.byKey(const Key('journey_next_node'));
    expect(node, findsOneWidget);
    // 4 of 5 countries: the closest goal.
    expect(find.text('1 more country → Frequent Flyer'), findsOneWidget);

    await tester.tap(node);
    await _settle(tester);
    expect(find.text('Your next goal'), findsOneWidget);
    expect(find.text('Also within reach'), findsOneWidget);
    expect(log.events.map((e) => e.$1), contains('journey_next_tap'));
    expect(log.events.firstWhere((e) => e.$1 == 'journey_next_tap').$2, {
      'goal': 'countries_5',
    });

    await tester.tap(find.byKey(const Key('journey_goal_see_all')));
    await _settle(tester);
    expect(statsOpened, isTrue);
  });

  testWidgets('phase 1 off: no next node (prod unchanged)', (tester) async {
    await tester.pumpWidget(journeyApp(trips: _trips, phase1: false));
    await _settle(tester);
    expect(find.byKey(const Key('journey_next_node')), findsNothing);
  });

  testWidgets('phase 1 empty state shows Scan and the privacy note', (
    tester,
  ) async {
    var scanned = false;
    await tester.pumpWidget(
      journeyApp(trips: const [], onScan: () => scanned = true),
    );
    await _settle(tester);
    expect(find.text('Scan your photos to start your journey'), findsOneWidget);
    expect(find.textContaining('Nothing is uploaded'), findsOneWidget);
    await tester.tap(find.byKey(const Key('journey_empty_scan')));
    expect(scanned, isTrue);
  });

  testWidgets('empty state with phase 1 off keeps the old copy', (
    tester,
  ) async {
    await tester.pumpWidget(journeyApp(trips: const [], phase1: false));
    await _settle(tester);
    expect(find.text('Your journey map starts here'), findsOneWidget);
    expect(find.byKey(const Key('journey_empty_scan')), findsNothing);
  });

  group('goal copy', () {
    test('no urgency words on any goal', () {
      final goals = NextGoalEngine.rank(
        achievements: kAchievements,
        unlocked: const {},
        progress: AchievementProgress.fromCountryCodes(
          ['FR', 'IT'],
          tripCount: 2,
          heritageCount: 1,
        ),
        level: const LevelGoalInput(
          nextLevel: 2,
          nextLevelLabel: 'Explorer',
          xpToNextLevel: 40,
          progressFraction: 0.6,
        ),
      );
      final banned = RegExp(
        r"so close|hurry|don't miss|last chance|before it's too late|!",
        caseSensitive: false,
      );
      for (final g in goals) {
        expect(goalLabel(g), isNot(matches(banned)), reason: g.id);
        expect(goalHint(g), isNot(matches(banned)), reason: g.id);
      }
    });

    test('labels', () {
      final level =
          NextGoalEngine.rank(
            achievements: const [],
            unlocked: const {},
            progress: AchievementProgress.empty,
            level: const LevelGoalInput(
              nextLevel: 5,
              nextLevelLabel: 'Pathfinder',
              xpToNextLevel: 120,
              progressFraction: 0.5,
            ),
          ).single;
      expect(goalLabel(level), '120 XP to Pathfinder');
      final europe =
          NextGoalEngine.rank(
            achievements: [
              kAchievements.firstWhere((a) => a.id == 'continent_europe_5'),
            ],
            unlocked: const {},
            progress: AchievementProgress.fromCountryCodes(['FR', 'IT', 'ES']),
          ).single;
      expect(goalLabel(europe), '2 more countries in Europe → Europe Explorer');
    });

    test('JourneyNext only emitted with goals and trips', () {
      final goals = NextGoalEngine.rank(
        achievements: kAchievements,
        unlocked: const {},
        progress: AchievementProgress.empty,
      );
      expect(
        JourneyModel.build(
          trips: const [],
          unlocks: const [],
          goals: goals,
        ).items,
        isEmpty,
      );
      final m = JourneyModel.build(
        trips: _trips,
        unlocks: const [],
        goals: goals,
      );
      expect(m.items.first, isA<JourneyNext>());
      expect((m.items.first as JourneyNext).alternatives, hasLength(3));
      expect(
        JourneyModel.build(trips: _trips, unlocks: const []).items.first,
        isNot(isA<JourneyNext>()),
      );
    });
  });
}
