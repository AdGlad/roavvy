// M362: level-up is detected after any XP award (share, quests), goes
// through the CelebrationQueue once, and never doubles up with the scan path.
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/core/ux_v3_flags.dart';
import 'package:mobile_flutter/data/db/roavvy_database.dart';
import 'package:mobile_flutter/data/level_up_repository.dart';
import 'package:mobile_flutter/data/xp_repository.dart';
import 'package:mobile_flutter/features/celebration/celebration_event.dart';
import 'package:mobile_flutter/features/celebration/celebration_mode.dart';
import 'package:mobile_flutter/features/celebration/celebration_moment_view.dart';
import 'package:mobile_flutter/features/celebration/celebration_queue.dart';
import 'package:mobile_flutter/features/celebration/celebration_rules.dart';
import 'package:mobile_flutter/features/xp/level_up_celebrator.dart';
import 'package:mobile_flutter/features/xp/xp_event.dart';
import 'package:mobile_flutter/features/xp/xp_notifier.dart';

XpAwarded _award(String source, {int before = 1, int after = 2}) => XpAwarded(
  amount: 30,
  source: source,
  levelBefore: before,
  levelAfter: after,
);

CelebrationQueue _queue([CelebrationMode mode = CelebrationMode.full]) =>
    CelebrationQueue(
      rules: () => const CelebrationTierRules(),
      mode: () => mode,
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('LevelUpCelebrator', () {
    test(
      'a share that reaches a new level returns one level-up event',
      () async {
        final repo = LevelUpRepository();
        final c = LevelUpCelebrator(repo: repo, queue: _queue());
        final e = await c.check(_award('journey:shareCard'), currentLevel: 2);
        expect(e, isNotNull);
        expect(e!.type, CelebrationEventType.levelUp);
        expect(e.level, 2);
        expect(e.levelLabel, 'Explorer');
        expect(await repo.getLastShownLevel(), 2);

        // The same level never celebrates twice.
        expect(
          await c.check(_award('map:shareMyMap', before: 2), currentLevel: 2),
          isNull,
        );
      },
    );

    test('scan-owned awards are left to the scan summary', () async {
      final repo = LevelUpRepository();
      final c = LevelUpCelebrator(repo: repo, queue: _queue());
      for (final s in [
        'scan(newTrips=1,newCountries=1)',
        'scan:JP',
        'scan',
        'celebration:record',
      ]) {
        expect(LevelUpCelebrator.isScanOwned(s), isTrue, reason: s);
        expect(await c.check(_award(s), currentLevel: 2), isNull, reason: s);
      }
      expect(await repo.getLastShownLevel(), 1);
      for (final s in [
        'journey:shareCard',
        'world_leap',
        'recap_share',
        'review:manualAdd',
      ]) {
        expect(LevelUpCelebrator.isScanOwned(s), isFalse, reason: s);
      }
    });

    test('a level the scan path already showed is not celebrated', () async {
      final repo = LevelUpRepository();
      await repo.markShown(3); // the scan summary showed level 3
      final c = LevelUpCelebrator(repo: repo, queue: _queue());
      expect(
        await c.check(
          _award('world_leap', before: 3, after: 3),
          currentLevel: 3,
        ),
        isNull,
      );
    });

    test(
      'a level left over by a scan is picked up by the next award',
      () async {
        final repo = LevelUpRepository();
        final c = LevelUpCelebrator(repo: repo, queue: _queue());
        // Record XP on the scan result crossed level 2 after the scan's check.
        expect(
          await c.check(_award('celebration:record'), currentLevel: 2),
          isNull,
        );
        final e = await c.check(
          _award('world_leap', before: 2, after: 2),
          currentLevel: 2,
        );
        expect(e?.level, 2);
      },
    );

    test('two awards at once celebrate once', () async {
      final c = LevelUpCelebrator(repo: LevelUpRepository(), queue: _queue());
      final results = await Future.wait([
        c.check(_award('journey:shareCard'), currentLevel: 2),
        c.check(_award('map:shareMyMap'), currentLevel: 2),
      ]);
      expect(results.whereType<CelebrationEvent>(), hasLength(1));
    });

    test('joins events already pending in the queue', () async {
      final queue =
          _queue()..add([
            CelebrationEvent.newTrips(['t1']),
          ]);
      final c = LevelUpCelebrator(repo: LevelUpRepository(), queue: queue);
      expect(
        await c.check(_award('journey:tripSheet'), currentLevel: 2),
        isNull,
      );
      expect(
        queue.pending.map((e) => e.type),
        contains(CelebrationEventType.levelUp),
      );
    });
  });

  group('LevelUpCelebrationHost', () {
    late RoavvyDatabase db;
    setUp(() => db = RoavvyDatabase(NativeDatabase.memory()));
    tearDown(() => db.close());

    Future<ProviderContainer> pumpHost(
      WidgetTester tester, {
      required UxV3Flags flags,
      CelebrationMode mode = CelebrationMode.calm,
    }) async {
      final container = ProviderContainer(
        overrides: [
          uxV3FlagsProvider.overrideWithValue(flags),
          xpRepositoryProvider.overrideWithValue(XpRepository(db)),
          celebrationQueueProvider.overrideWithValue(_queue(mode)),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: Stack(children: [LevelUpCelebrationHost(), Text('home')]),
            ),
          ),
        ),
      );
      return container;
    }

    Future<void> share(WidgetTester tester, ProviderContainer c) async {
      await tester.runAsync(() async {
        await c
            .read(xpNotifierProvider.notifier)
            .awardOnce(
              key: 'share:trip:t1',
              reason: XpReason.share,
              amount: 120,
              source: 'journey:tripSheet',
            );
        // Let the celebrator read and write the shown level.
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('a level-up from a share celebrates once (flag on)', (
      tester,
    ) async {
      final c = await pumpHost(tester, flags: UxV3Flags.allOn);
      await share(tester, c);
      expect(find.byType(CelebrationMomentView), findsOneWidget);
      expect(find.text('EXPLORER'), findsOneWidget);
      expect(find.text('LEVEL 2'), findsOneWidget);

      // Close it; a second share at the same level does not replay it.
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.byType(CelebrationMomentView), findsNothing);
      await tester.runAsync(() async {
        await c
            .read(xpNotifierProvider.notifier)
            .awardOnce(
              key: 'share:trip:t2',
              reason: XpReason.share,
              source: 'journey:tripSheet',
            );
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(CelebrationMomentView), findsNothing);
    });

    testWidgets('Celebrations Off: no moment, level still marked shown', (
      tester,
    ) async {
      final c = await pumpHost(
        tester,
        flags: UxV3Flags.allOn,
        mode: CelebrationMode.off,
      );
      await share(tester, c);
      expect(find.byType(CelebrationMomentView), findsNothing);
      final shown = await tester.runAsync(
        () => LevelUpRepository().getLastShownLevel(),
      );
      expect(shown, 2);
    });

    testWidgets('flag off: nothing changes (no moment, nothing marked)', (
      tester,
    ) async {
      final c = await pumpHost(tester, flags: UxV3Flags.off);
      await share(tester, c);
      expect(find.byType(CelebrationMomentView), findsNothing);
      final shown = await tester.runAsync(
        () => LevelUpRepository().getLastShownLevel(),
      );
      expect(shown, 1);
    });
  });
}
