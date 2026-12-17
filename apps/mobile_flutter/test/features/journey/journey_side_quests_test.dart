import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/data/db/roavvy_database.dart';
import 'package:mobile_flutter/data/xp_repository.dart';
import 'package:mobile_flutter/features/challenge/daily_challenge_stats.dart';
import 'package:mobile_flutter/features/journey/side_quests.dart';
import 'package:mobile_flutter/features/travel_timeline/travel_timeline_screen.dart';
import 'package:mobile_flutter/features/xp/xp_event.dart';
import 'package:mobile_flutter/features/xp/xp_notifier.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'journey_test_harness.dart';

void main() {
  group('side-quest XP daily cap (M336)', () {
    late RoavvyDatabase db;
    late XpNotifier notifier;

    setUp(() async {
      db = RoavvyDatabase(NativeDatabase.memory());
      notifier = XpNotifier(XpRepository(db));
      await Future<void>.delayed(Duration.zero);
    });

    tearDown(() async {
      notifier.dispose();
      await db.close();
    });

    test('+10 per run, at most 30 a day, fresh the next day', () async {
      final day = DateTime(2026, 12, 17, 9);
      final got = [
        for (var i = 0; i < 4; i++)
          await notifier.awardCapped(
            reason: XpReason.sideQuest,
            source: 'test',
            at: day.add(Duration(minutes: i)),
          ),
      ];
      expect(got, [10, 10, 10, 0]);
      expect(notifier.state.totalXp, 30);

      final next = await notifier.awardCapped(
        reason: XpReason.sideQuest,
        source: 'test',
        at: DateTime(2026, 12, 18, 9),
      );
      expect(next, 10);
      expect(notifier.state.totalXp, 40);
    });

    test('award() cannot bypass the cap', () async {
      final at = DateTime(2026, 12, 17, 12);
      for (var i = 0; i < 5; i++) {
        await notifier.award(
          XpEvent(
            id: 'sq-$i',
            reason: XpReason.sideQuest,
            amount: 10,
            awardedAt: at,
          ),
        );
      }
      expect(notifier.state.totalXp, 30);
    });
  });

  group('SideQuestStore', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('keeps the best score and rewards each run once', () async {
      final store = SideQuestStore();
      expect(await store.worldLeapBest(), isNull);
      expect(await store.recordWorldLeapRun(runId: 'r1', score: 800), isTrue);
      expect(await store.recordWorldLeapRun(runId: 'r2', score: 500), isTrue);
      expect(await store.recordWorldLeapRun(runId: 'r1', score: 800), isFalse);
      expect(await store.worldLeapBest(), 800);
    });

    test('rewardWorldLeapRun awards XP once per run', () async {
      final db = RoavvyDatabase(NativeDatabase.memory());
      final container = ProviderContainer(
        overrides: [
          xpNotifierProvider.overrideWith((_) => XpNotifier(XpRepository(db))),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await db.close();
      });
      expect(await rewardWorldLeapRun(container, runId: 'a', score: 100), 10);
      expect(await rewardWorldLeapRun(container, runId: 'a', score: 100), 0);
      expect(await container.read(worldLeapBestProvider.future), 100);
    });
  });

  group('bubbles beside the next node', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));
    final trips = [
      journeyTrip('t1', 'FR', DateTime(2019, 4)),
      journeyTrip('t2', 'IT', DateTime(2020, 6)),
    ];

    List<Override> quests({int streak = 0, int? best}) => [
      challengeAggregateProvider.overrideWith(
        (ref) async => ChallengeAggregate(
          totalPlayed: 3,
          totalSolved: 3,
          currentStreak: streak,
          bestStreak: streak,
          avgGuesses: 1,
          avgClues: 1,
        ),
      ),
      dailyChallengeProgressProvider.overrideWith((ref) async => null),
      worldLeapBestProvider.overrideWith((ref) async => best),
    ];

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('show the streak and best score', (tester) async {
      await tester.pumpWidget(
        journeyApp(
          trips: trips,
          phase2: true,
          extra: quests(streak: 5, best: 1240),
        ),
      );
      await settle(tester);
      expect(
        find.byKey(const Key('journey_sidequest_heritage')),
        findsOneWidget,
      );
      expect(find.text('🔥 5'), findsOneWidget);
      expect(find.text('Best 1,240'), findsOneWidget);
    });

    testWidgets('update after play', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        journeyApp(trips: trips, phase2: true, extra: [...quests().take(2)]),
      );
      await settle(tester);
      expect(find.text('Play'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(TravelTimelineScreen)),
      );
      await tester.runAsync(
        () => container
            .read(sideQuestStoreProvider)
            .recordWorldLeapRun(runId: 'r', score: 640),
      );
      container.invalidate(worldLeapBestProvider);
      await settle(tester);
      expect(find.text('Best 640'), findsOneWidget);
    });

    testWidgets('not shown with phase 2 off', (tester) async {
      await tester.pumpWidget(journeyApp(trips: trips, extra: quests()));
      await settle(tester);
      expect(find.byKey(const Key('journey_sidequest_heritage')), findsNothing);
    });
  });
}
