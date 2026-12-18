// M364: adding a country by hand plays a beat through the celebration queue
// and awards new-country XP once per country.
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/core/ux_v3_flags.dart';
import 'package:mobile_flutter/data/db/roavvy_database.dart';
import 'package:mobile_flutter/data/visit_repository.dart';
import 'package:mobile_flutter/data/xp_repository.dart';
import 'package:mobile_flutter/features/celebration/celebration_mode.dart';
import 'package:mobile_flutter/features/celebration/celebration_moment_view.dart';
import 'package:mobile_flutter/features/celebration/celebration_queue.dart';
import 'package:mobile_flutter/features/celebration/celebration_rules.dart';
import 'package:mobile_flutter/features/xp/manual_add_reward.dart';
import 'package:mobile_flutter/features/xp/xp_event.dart';
import 'package:mobile_flutter/features/xp/xp_notifier.dart';

const _europe = ['FR', 'DE', 'ES', 'PT', 'NL'];

void main() {
  late RoavvyDatabase db;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = RoavvyDatabase(NativeDatabase.memory());
  });
  tearDown(() => db.close());

  group('ManualAddReward', () {
    test(
      'awards new-country XP once per country, even after re-adding',
      () async {
        final xp = XpNotifier(XpRepository(db));
        final visits = VisitRepository(db);
        final reward = ManualAddReward(visits: visits, xp: xp);
        expect(await reward.award('JP'), xpAmountFor(XpReason.newCountry));
        // Removed and added again: no second award.
        await visits.saveRemoved(
          UserRemovedCountry(countryCode: 'JP', removedAt: DateTime.now()),
        );
        expect(await reward.award('JP'), 0);
        expect(await XpRepository(db).totalXp(), 50);
        expect(await reward.award('KR'), 50);
        xp.dispose();
      },
    );

    test(
      'a country a scan already found (and paid for) awards nothing',
      () async {
        final xp = XpNotifier(XpRepository(db));
        final visits = VisitRepository(db);
        await visits.saveInferred(
          InferredCountryVisit(
            countryCode: 'JP',
            inferredAt: DateTime.utc(2024),
            photoCount: 3,
          ),
        );
        final reward = ManualAddReward(visits: visits, xp: xp);
        expect(await reward.award('JP'), 0);
        xp.dispose();
      },
    );
  });

  group('celebrateManualAdd', () {
    Future<ProviderContainer> pump(WidgetTester tester) async {
      final c = ProviderContainer(
        overrides: [
          uxV3FlagsProvider.overrideWithValue(const UxV3Flags(progress: true)),
          xpRepositoryProvider.overrideWithValue(XpRepository(db)),
          visitRepositoryProvider.overrideWithValue(VisitRepository(db)),
          celebrationQueueProvider.overrideWithValue(
            CelebrationQueue(
              rules: () => const CelebrationTierRules(),
              mode: () => CelebrationMode.full,
            ),
          ),
        ],
      );
      addTearDown(c.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder:
                    (context, ref, _) => TextButton(
                      onPressed:
                          () => celebrateManualAdd(
                            context,
                            ref,
                            'IT',
                            visitedBefore: _europe,
                          ),
                      child: const Text('add'),
                    ),
              ),
            ),
          ),
        ),
      );
      return c;
    }

    Future<void> add(WidgetTester tester) async {
      await tester.runAsync(() async {
        await tester.tap(find.text('add'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('plays a beat with the XP, and only pays once', (tester) async {
      await pump(tester);
      await add(tester);
      expect(find.byKey(const Key('manual_add_beat')), findsOneWidget);
      expect(find.textContaining('Italy is on your map'), findsOneWidget);
      expect(find.textContaining('+50 XP'), findsOneWidget);
      expect(find.byType(CelebrationMomentView), findsNothing);

      // Let the snack bar go, then add again: a beat, no XP.
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      await add(tester);
      expect(find.byKey(const Key('manual_add_beat')), findsOneWidget);
      expect(find.textContaining('+50 XP'), findsNothing);
      final total = await tester.runAsync(() => XpRepository(db).totalXp());
      expect(total, 50);
    });

    testWidgets('XP that crosses a level plays the level-up after the beat', (
      tester,
    ) async {
      final c = await pump(tester);
      await tester.runAsync(
        () => c
            .read(xpNotifierProvider.notifier)
            .awardOnce(
              key: 'share:trip:t1',
              reason: XpReason.share,
              amount: 60,
              source: 'scan:test', // scan-owned: no level-up check here
            ),
      );
      await add(tester);
      expect(find.byKey(const Key('manual_add_beat')), findsOneWidget);
      expect(find.byType(CelebrationMomentView), findsOneWidget);
      expect(find.text('LEVEL 2'), findsOneWidget);
    });
  });
}
