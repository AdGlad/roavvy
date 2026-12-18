// M355 B2: the streak reminder is owned by the challenge, cancelled once
// today's game is played, and opens the Daily Challenge when tapped.
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/notification_service.dart';
import 'package:mobile_flutter/data/daily_challenge_repository.dart';
import 'package:mobile_flutter/data/db/roavvy_database.dart';
import 'package:mobile_flutter/features/challenge/daily_challenge_notifier.dart';
import 'package:mobile_flutter/features/challenge/daily_challenge_stats.dart';
import 'package:mobile_flutter/features/challenge/streak_reminder.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeNotifications implements StreakReminderNotifications {
  final log = <String>[];

  @override
  Future<void> scheduleStreakReminder({required int currentStreak}) async =>
      log.add('schedule:$currentStreak');

  @override
  Future<void> cancelStreakReminder() async => log.add('cancel');

  @override
  Future<void> scheduleHeritageReminder({required DateTime at}) async =>
      log.add('heritage:${at.toIso8601String()}');
}

final _now = DateTime(2026, 12, 18, 9);

Future<void> _solve(ChallengeStatsService s, String date) => s.record(
  date: date,
  siteId: date,
  solved: true,
  guessesUsed: 0,
  cluesUsed: 1,
);

void main() {
  late ChallengeStatsService stats;
  late _FakeNotifications fake;
  late StreakReminder reminder;

  setUp(() {
    stats = ChallengeStatsService(
      RoavvyDatabase(NativeDatabase.memory()),
      clock: () => _now,
    );
    fake = _FakeNotifications();
    reminder = StreakReminder(stats, notifications: fake, clock: () => _now);
  });

  test('streak alive and today not played: schedules the reminder', () async {
    await _solve(stats, '2026-12-16');
    await _solve(stats, '2026-12-17');
    await reminder.sync();
    expect(fake.log, ['schedule:2']);
  });

  test('today already solved: cancels the reminder', () async {
    await _solve(stats, '2026-12-17');
    await _solve(stats, '2026-12-18');
    await reminder.sync();
    expect(fake.log, ['cancel']);
  });

  test('today played and failed: cancels the reminder', () async {
    await _solve(stats, '2026-12-17');
    await stats.record(
      date: '2026-12-18',
      siteId: 'x',
      solved: false,
      guessesUsed: 5,
      cluesUsed: 5,
    );
    await reminder.sync();
    expect(fake.log, ['cancel']);
  });

  test('no streak: nothing to remind, cancels', () async {
    await reminder.sync();
    expect(fake.log, ['cancel']);
  });

  test('ending a game calls onGameEnded after recording', () async {
    var ended = 0;
    final db = RoavvyDatabase(NativeDatabase.memory());
    const site = WorldHeritageSite(
      siteId: '86',
      name: 'Petra',
      latitude: 30.3285,
      longitude: 35.4444,
      countryCode: 'JO',
      inscriptionYear: 1985,
      category: 'Cultural',
      region: 'Arab States',
    );
    final gameStats = ChallengeStatsService(db, clock: () => _now);
    final notifier = DailyChallengeNotifier(
      initial: const AsyncValue.data(
        DailyChallengeState(
          challenge: DailyChallenge(
            siteId: '86',
            clues: [ChallengeClue(type: 'geography', text: 'c1')],
          ),
          progress: DailyChallengeProgress(
            date: '2026-12-18',
            siteId: '86',
            cluesRevealed: 1,
            guesses: [],
            solved: false,
          ),
          site: site,
        ),
      ),
      repo: DailyChallengeRepository(db),
      allSites: const [site],
      statsService: gameStats,
      onGameEnded: () async {
        // The row is written before the hook runs.
        expect(await gameStats.hasPlayed('2026-12-18'), isTrue);
        ended++;
      },
    );
    expect(await notifier.submitGuess('Petra'), isTrue);
    expect(ended, 1);
  });

  test('tapping the reminder asks to open the Daily Challenge', () {
    final service = NotificationService.instance;
    addTearDown(() => service.pendingDailyChallenge.value = false);
    expect(service.pendingDailyChallenge.value, isFalse);
    service.handlePayload(kDailyChallengePayload);
    expect(service.pendingDailyChallenge.value, isTrue);
    // It no longer opens the Stats tab.
    expect(service.pendingTab.value, isNull);
  });

  group('ux_v3_habit on (M359)', () {
    late StreakReminder habitReminder;
    late HeritageReminderPrefs prefs;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      prefs = HeritageReminderPrefs();
      habitReminder = StreakReminder(
        stats,
        notifications: fake,
        clock: () => _now, // 09:00 on 18 Dec
        habit: () => true,
        prefs: prefs,
      );
    });

    test('not opted in (never asked): nothing scheduled', () async {
      await _solve(stats, '2026-12-17');
      await habitReminder.sync();
      expect(fake.log, ['cancel']);
    });

    test('opted out: nothing scheduled', () async {
      await prefs.setOptIn(false);
      await _solve(stats, '2026-12-17');
      await habitReminder.sync();
      expect(fake.log, ['cancel']);
    });

    test(
      'opted in, today unplayed: 19:00 today, even with no streak',
      () async {
        await prefs.setOptIn(true);
        await stats.record(
          date: '2026-12-10',
          siteId: 'x',
          solved: false,
          guessesUsed: 5,
          cluesUsed: 5,
        );
        await habitReminder.sync();
        expect(fake.log, ['cancel', 'heritage:2026-12-18T19:00:00.000']);
      },
    );

    test(
      'played today (failed counts): today cancelled, moved to tomorrow',
      () async {
        await prefs.setOptIn(true);
        await stats.record(
          date: '2026-12-18',
          siteId: 'x',
          solved: false,
          guessesUsed: 5,
          cluesUsed: 5,
        );
        await habitReminder.sync();
        expect(fake.log, ['cancel', 'heritage:2026-12-19T19:00:00.000']);
      },
    );

    test('next reminder time is always 19:00 local on an unplayed day', () {
      DateTime at(DateTime now, bool played) =>
          StreakReminder.nextHeritageReminderAt(now: now, playedToday: played);
      expect(
        at(DateTime(2026, 12, 18, 18, 59), false),
        DateTime(2026, 12, 18, 19),
      );
      expect(
        at(DateTime(2026, 12, 18, 19, 30), false),
        DateTime(2026, 12, 19, 19),
      );
      expect(at(DateTime(2026, 12, 31, 8), true), DateTime(2027, 1, 1, 19));
      // DST start (EU, 29 Mar 2026): still 19:00 wall clock.
      expect(at(DateTime(2026, 3, 28, 20), false), DateTime(2026, 3, 29, 19));
    });

    test('reminder copy is kind, never loss copy', () {
      expect(
        kHeritageReminderBody,
        "Today's site is waiting: 5 clues, 2 minutes",
      );
      expect(kHeritageReminderBody.toLowerCase(), isNot(contains('alive')));
    });
  });
}
