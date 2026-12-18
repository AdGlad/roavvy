// M359: forgiving Heritage streak in the app (ux_v3_habit).
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/notification_service.dart';
import 'package:mobile_flutter/data/db/roavvy_database.dart';
import 'package:mobile_flutter/data/xp_repository.dart';
import 'package:mobile_flutter/features/challenge/daily_challenge_stats.dart';
import 'package:mobile_flutter/features/challenge/habit_streak_strip.dart';
import 'package:mobile_flutter/features/challenge/habit_streak_xp.dart';
import 'package:mobile_flutter/features/challenge/streak_reminder.dart';
import 'package:mobile_flutter/features/notifications/notification_kind.dart';
import 'package:mobile_flutter/features/notifications/notification_policy.dart';
import 'package:mobile_flutter/features/notifications/notification_prefs.dart';
import 'package:mobile_flutter/features/xp/level_up_celebrator.dart';
import 'package:mobile_flutter/features/xp/xp_event.dart';
import 'package:mobile_flutter/features/xp/xp_notifier.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _now = DateTime(2026, 12, 18, 9);

void main() {
  group('ChallengeStatsService.loadAggregate(habit:)', () {
    late RoavvyDatabase db;
    late ChallengeStatsService stats;

    setUp(() {
      db = RoavvyDatabase(NativeDatabase.memory());
      stats = ChallengeStatsService(db, clock: () => _now);
    });
    tearDown(() => db.close());

    Future<void> rec(String d, bool solved) => stats.record(
      date: d,
      siteId: d,
      solved: solved,
      guessesUsed: 1,
      cluesUsed: 1,
    );

    test('flag off: solved-day streak, no habit result', () async {
      await rec('2026-12-16', true);
      await rec('2026-12-17', false);
      await rec('2026-12-18', true);
      final agg = await stats.loadAggregate();
      expect(agg.currentStreak, 1);
      expect(agg.habit, isNull);
    });

    test('flag on: played days count (failed day keeps the run)', () async {
      await rec('2026-12-16', true);
      await rec('2026-12-17', false);
      await rec('2026-12-18', true);
      final agg = await stats.loadAggregate(habit: true);
      expect(agg.currentStreak, 3);
      expect(agg.bestStreak, 3);
      expect(agg.habit!.strip.last.status, HabitDayStatus.solved);
      expect(agg.habit!.strip[5].status, HabitDayStatus.played);
    });

    test('switching the flag on never lowers a streak', () async {
      for (var d = 10; d <= 17; d++) {
        await rec('2026-12-$d', d.isEven);
      }
      final off = await stats.loadAggregate();
      final on = await stats.loadAggregate(habit: true);
      expect(on.currentStreak, greaterThanOrEqualTo(off.currentStreak));
      expect(on.bestStreak, greaterThanOrEqualTo(off.bestStreak));
    });

    test('flag on with no rows: an empty strip of 7 days', () async {
      final agg = await stats.loadAggregate(habit: true);
      expect(agg.habit!.strip, hasLength(7));
      expect(agg.habit!.strip.last.status, HabitDayStatus.pending);
    });
  });

  group('played-day XP (+10 sideQuest, once a day, inside the cap)', () {
    late RoavvyDatabase db;
    late XpNotifier xp;
    late HeritagePlayXpStore store;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      db = RoavvyDatabase(NativeDatabase.memory());
      xp = XpNotifier(XpRepository(db));
      store = HeritagePlayXpStore();
      await Future<void>.delayed(Duration.zero);
    });
    tearDown(() async {
      xp.dispose();
      await db.close();
    });

    test('awards +10 once per day', () async {
      final at = DateTime(2026, 12, 18, 10);
      expect(
        await rewardHeritagePlayDay(
          store: store,
          xp: xp,
          date: '2026-12-18',
          at: at,
        ),
        10,
      );
      expect(
        await rewardHeritagePlayDay(
          store: store,
          xp: xp,
          date: '2026-12-18',
          at: at,
        ),
        0,
      );
      expect(xp.state.totalXp, 10);
      expect(
        await rewardHeritagePlayDay(
          store: store,
          xp: xp,
          date: '2026-12-19',
          at: DateTime(2026, 12, 19, 10),
        ),
        10,
      );
    });

    test('the award reaches the level-up check (M362)', () async {
      final seen = <XpAwarded>[];
      final sub = xp.awards.listen(seen.add);
      addTearDown(sub.cancel);
      await rewardHeritagePlayDay(
        store: store,
        xp: xp,
        date: '2026-12-18',
        at: DateTime(2026, 12, 18, 10),
      );
      expect(seen, hasLength(1));
      expect(seen.single.source, 'heritage_challenge');
      expect(LevelUpCelebrator.isScanOwned(seen.single.source), isFalse);
    });

    test('shares the 30/day side-quest cap with World Leap', () async {
      final at = DateTime(2026, 12, 18, 10);
      for (var i = 0; i < 3; i++) {
        await xp.awardCapped(reason: XpReason.sideQuest, source: 'wl', at: at);
      }
      expect(
        await rewardHeritagePlayDay(
          store: store,
          xp: xp,
          date: '2026-12-18',
          at: at,
        ),
        0,
      );
      expect(xp.state.totalXp, 30);
    });
  });

  group('HabitStreakPanel', () {
    Future<void> pump(WidgetTester tester, HabitStreakResult r) =>
        tester.pumpWidget(
          MaterialApp(home: Scaffold(body: HabitStreakPanel(streak: r))),
        );

    List<HabitPlay> run(int fromDay, int n, {bool solved = true}) => [
      for (var d = fromDay; d < fromDay + n; d++)
        HabitPlay(
          date: '2026-12-${d.toString().padLeft(2, '0')}',
          solved: solved,
        ),
    ];

    testWidgets('flame counts days played; gold dot only on solved days', (
      tester,
    ) async {
      final r = HabitStreak.compute([
        ...run(15, 2),
        ...run(17, 2, solved: false),
      ], today: '2026-12-18');
      await pump(tester, r);
      expect(find.text('4'), findsOneWidget);
      expect(find.text('days played'), findsOneWidget);
      expect(find.byKey(const Key('habit-gold-2026-12-15')), findsOneWidget);
      expect(find.byKey(const Key('habit-gold-2026-12-17')), findsNothing);
      expect(
        find.byKey(const Key('habit-day-2026-12-17-played')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('habit-day-2026-12-14-missed')),
        findsOneWidget,
      );
      expect(find.text(kFreezeKeptStreakCopy), findsNothing);
    });

    testWidgets('freeze day shows an ice chip and the kept-streak message', (
      tester,
    ) async {
      final r = HabitStreak.compute([
        ...run(1, 7),
        ...run(9, 2),
      ], today: '2026-12-11');
      await pump(tester, r);
      expect(
        find.byKey(const Key('habit-day-2026-12-08-freeze')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('habit-day-2026-12-11-pending')),
        findsOneWidget,
      );
      expect(find.text(kFreezeKeptStreakCopy), findsOneWidget);
    });
  });

  group('HeritageReminderOptIn', () {
    late RoavvyDatabase db;
    late List<String> log;

    setUp(() {
      db = RoavvyDatabase(NativeDatabase.memory());
      log = [];
    });
    tearDown(() => db.close());

    Widget app({Future<bool> Function()? permission}) => ProviderScope(
      overrides: [
        streakReminderProvider.overrideWith(
          (ref) => StreakReminder(
            ChallengeStatsService(db, clock: () => _now),
            notifications: _Fake(log),
            clock: () => _now,
            habit: () => true,
            prefs: ref.watch(heritageReminderPrefsProvider),
          ),
        ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: HeritageReminderOptIn(
            requestPermission: permission ?? () async => true,
          ),
        ),
      ),
    );

    testWidgets('asked once; "Remind me" opts in and schedules', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(find.text('Want a gentle reminder?'), findsOneWidget);
      await tester.tap(find.text('Remind me'));
      await tester.pumpAndSettle();
      expect(await HeritageReminderPrefs().optIn(), isTrue);
      // M366: the policy's challenge type is switched on too.
      const store = NotificationPrefsStore();
      expect(await store.challengeOptInAsked(), isTrue);
      expect((await store.load()).challenge, isTrue);
      expect(log.last, 'heritage:2026-12-18T19:00:00.000');
      expect(find.text('Want a gentle reminder?'), findsNothing);
    });

    testWidgets('"Not now" is remembered and nothing is scheduled', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(await HeritageReminderPrefs().optIn(), isFalse);
      expect((await const NotificationPrefsStore().load()).challenge, isFalse);
      expect(log, ['cancel']);
    });

    testWidgets('permission denied: stays opted out', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(app(permission: () async => false));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remind me'));
      await tester.pumpAndSettle();
      expect(await HeritageReminderPrefs().optIn(), isFalse);
      expect(log.where((l) => l.startsWith('heritage')), isEmpty);
    });

    testWidgets('answered in Settings (M366): not shown again', (tester) async {
      SharedPreferences.setMockInitialValues({
        NotificationPrefsStore.challengeAskedKey: true,
      });
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(find.text('Want a gentle reminder?'), findsNothing);
    });

    testWidgets('already answered: not shown again', (tester) async {
      SharedPreferences.setMockInitialValues({
        HeritageReminderPrefs.kOptInKey: false,
      });
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(find.text('Want a gentle reminder?'), findsNothing);
    });
  });

  group('with the M366 policy (ux_v3_structure)', () {
    test('the policy switch decides the opt-in', () async {
      SharedPreferences.setMockInitialValues({});
      final db = RoavvyDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final log = <String>[];
      var challengeOn = true;
      final reminder = StreakReminder(
        ChallengeStatsService(db, clock: () => _now),
        notifications: _Fake(log),
        clock: () => _now,
        habit: () => true,
        optedIn: () async => challengeOn,
      );
      await reminder.sync();
      expect(log, ['cancel', 'heritage:2026-12-18T19:00:00.000']);
      log.clear();
      challengeOn = false;
      await reminder.sync();
      expect(log, ['cancel']);
    });

    test(
      'the 19:00 challenge request passes the policy when opted in',
      () async {
        SharedPreferences.setMockInitialValues({});
        Future<Map<int, DateTime>> plan(NotificationPrefs prefs) async {
          final sink = _Sink();
          final policy = NotificationPolicy(
            sink: sink,
            loadPrefs: () async => prefs,
            isForeground: () => false,
            clock: () => _now,
          );
          await policy.schedule(
            NotificationRequest(
              id: 5,
              kind: NotificationKind.challenge,
              title: 'Daily Challenge',
              body: kHeritageReminderBody,
              at: DateTime(2026, 12, 18, 19),
              target: const ChallengeTarget(),
            ),
          );
          return sink.scheduled;
        }

        expect(await plan(const NotificationPrefs(challenge: true)), {
          5: DateTime(2026, 12, 18, 19),
        });
        SharedPreferences.setMockInitialValues({});
        expect(await plan(const NotificationPrefs()), isEmpty);
      },
    );
  });
}

class _Sink implements NotificationSink {
  final scheduled = <int, DateTime>{};

  @override
  Future<void> show(NotificationRequest r) async {}

  @override
  Future<void> schedule(NotificationRequest r, DateTime at) async =>
      scheduled[r.id] = at;

  @override
  Future<void> cancel(int id) async => scheduled.remove(id);
}

class _Fake implements StreakReminderNotifications {
  _Fake(this.log);
  final List<String> log;

  @override
  Future<void> scheduleStreakReminder({required int currentStreak}) async =>
      log.add('schedule:$currentStreak');

  @override
  Future<void> cancelStreakReminder() async => log.add('cancel');

  @override
  Future<void> scheduleHeritageReminder({required DateTime at}) async =>
      log.add('heritage:${at.toIso8601String()}');
}
