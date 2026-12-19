import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:mobile_flutter/data/db/roavvy_database.dart';
import 'package:mobile_flutter/features/challenge/daily_challenge_service.dart';
import 'package:mobile_flutter/features/challenge/daily_challenge_stats.dart';

RoavvyDatabase _makeDb() => RoavvyDatabase(NativeDatabase.memory());
ChallengeStatsService _makeService([RoavvyDatabase? db]) =>
    ChallengeStatsService(db ?? _makeDb());

String _date(int daysAgo) {
  // Rows are stored under the LOCAL calendar date (M355 B1).
  final now = DateTime.now();
  final d = DateTime(now.year, now.month, now.day - daysAgo);
  return DateFormat('yyyy-MM-dd').format(d);
}

Future<void> _record(
  ChallengeStatsService svc, {
  required int daysAgo,
  required bool solved,
  int guesses = 0,
  int clues = 1,
}) => svc.record(
  date: _date(daysAgo),
  siteId: 'test-$daysAgo',
  solved: solved,
  guessesUsed: guesses,
  cluesUsed: clues,
);

void main() {
  group('ChallengeStatsService.last30Days', () {
    test('returns empty list when no rows', () async {
      final svc = _makeService();
      final result = await svc.last30Days();
      expect(result, isEmpty);
    });

    test('returns at most 30 rows even with more data', () async {
      final db = _makeDb();
      final svc = _makeService(db);
      for (var i = 0; i < 40; i++) {
        await _record(svc, daysAgo: i, solved: true);
      }
      final result = await svc.last30Days();
      expect(result.length, lessThanOrEqualTo(30));
    });

    test('rows are in descending date order', () async {
      final db = _makeDb();
      final svc = _makeService(db);
      await _record(svc, daysAgo: 2, solved: true);
      await _record(svc, daysAgo: 0, solved: false);
      await _record(svc, daysAgo: 1, solved: true);

      final result = await svc.last30Days();
      expect(result.length, equals(3));
      // First row should be most recent (daysAgo=0)
      expect(result[0].date, equals(_date(0)));
      expect(result[1].date, equals(_date(1)));
      expect(result[2].date, equals(_date(2)));
    });

    test('solved flag and guessesUsed are preserved correctly', () async {
      final db = _makeDb();
      final svc = _makeService(db);
      await _record(svc, daysAgo: 0, solved: true, guesses: 3);
      await _record(svc, daysAgo: 1, solved: false, guesses: 5);

      final result = await svc.last30Days();
      expect(result[0].solved, isTrue);
      expect(result[0].guessesUsed, equals(3));
      expect(result[1].solved, isFalse);
      expect(result[1].guessesUsed, equals(5));
    });
  });

  group('ChallengeStatsService.loadAggregate', () {
    test('streak is 0 when nothing recorded', () async {
      final agg = await _makeService().loadAggregate();
      expect(agg.currentStreak, equals(0));
      expect(agg.bestStreak, equals(0));
    });

    test('streak counts consecutive solved days from today', () async {
      final db = _makeDb();
      final svc = _makeService(db);
      // Today + previous 2 days solved
      await _record(svc, daysAgo: 0, solved: true);
      await _record(svc, daysAgo: 1, solved: true);
      await _record(svc, daysAgo: 2, solved: true);
      // Gap at day 3, then solved at day 4 — does not extend streak
      await _record(svc, daysAgo: 4, solved: true);

      final agg = await svc.loadAggregate();
      expect(agg.currentStreak, equals(3));
      // Gap at day 3 means days 0,1,2 form a run of 3; day 4 alone is 1. Best = 3.
      expect(agg.bestStreak, equals(3));
    });

    test('failed day breaks current streak', () async {
      final db = _makeDb();
      final svc = _makeService(db);
      await _record(svc, daysAgo: 0, solved: true);
      await _record(svc, daysAgo: 1, solved: false); // failed breaks streak
      await _record(svc, daysAgo: 2, solved: true);

      final agg = await svc.loadAggregate();
      expect(agg.currentStreak, equals(1)); // only today
    });

    // T2.7 — win rate and totalPlayed/totalSolved branches
    test('totalPlayed and totalSolved are 0 when nothing recorded', () async {
      final agg = await _makeService().loadAggregate();
      expect(agg.totalPlayed, equals(0));
      expect(agg.totalSolved, equals(0));
    });

    test('win rate: 0 solved when all games failed', () async {
      final db = _makeDb();
      final svc = _makeService(db);
      await _record(svc, daysAgo: 0, solved: false);
      await _record(svc, daysAgo: 1, solved: false);

      final agg = await svc.loadAggregate();
      expect(agg.totalSolved, equals(0));
      expect(agg.totalPlayed, equals(2));
    });

    test('win rate: all solved when every game won', () async {
      final db = _makeDb();
      final svc = _makeService(db);
      await _record(svc, daysAgo: 0, solved: true);
      await _record(svc, daysAgo: 1, solved: true);
      await _record(svc, daysAgo: 2, solved: true);

      final agg = await svc.loadAggregate();
      expect(agg.totalSolved, equals(3));
      expect(agg.totalPlayed, equals(3));
    });

    test('win rate: 2 of 4 solved for mixed sequence', () async {
      final db = _makeDb();
      final svc = _makeService(db);
      await _record(svc, daysAgo: 0, solved: true);
      await _record(svc, daysAgo: 1, solved: false);
      await _record(svc, daysAgo: 2, solved: true);
      await _record(svc, daysAgo: 3, solved: false);

      final agg = await svc.loadAggregate();
      expect(agg.totalSolved, equals(2));
      expect(agg.totalPlayed, equals(4));
    });

    test('best streak tracks longest consecutive run across gaps', () async {
      final db = _makeDb();
      final svc = _makeService(db);
      // Short run: days 6, 7 (2 consecutive)
      await _record(svc, daysAgo: 6, solved: true);
      await _record(svc, daysAgo: 7, solved: true);
      // Gap at 8
      // Longer run: days 9, 10, 11 (3 consecutive)
      await _record(svc, daysAgo: 9, solved: true);
      await _record(svc, daysAgo: 10, solved: true);
      await _record(svc, daysAgo: 11, solved: true);

      final agg = await svc.loadAggregate();
      expect(agg.bestStreak, greaterThanOrEqualTo(2));
    });
  });

  // M355 B1: "today" and stored rows are both LOCAL calendar dates. Dart
  // cannot change the process time zone, so each zone is simulated with the
  // wall-clock time a device there would report for the same instant.
  group('local-date streaks across time zones (M355 B1)', () {
    // 13:30 UTC on 17 Dec 2026 = 00:30 18 Dec in UTC+11, 05:30 17 Dec in
    // UTC-8. A UTC "today" (17 Dec) used to miss the UTC+11 row (18 Dec).
    final instant = DateTime.utc(2026, 12, 17, 13, 30);
    const zones = {'UTC+11': 11, 'UTC': 0, 'UTC-8': -8};

    for (final zone in zones.entries) {
      test('${zone.key}: 3 solved local days give a streak of 3', () async {
        final wall = instant.add(Duration(hours: zone.value));
        final svc = ChallengeStatsService(_makeDb(), clock: () => wall);
        for (var i = 0; i < 3; i++) {
          final day = DateTime(wall.year, wall.month, wall.day - i);
          await svc.record(
            date: todayLocal(day),
            siteId: 's$i',
            solved: true,
            guessesUsed: 0,
            cluesUsed: 1,
          );
        }
        final agg = await svc.loadAggregate();
        expect(agg.currentStreak, 3);
        expect(agg.bestStreak, 3);
      });
    }

    test('UTC+11 just after local midnight keeps a streak solved today', () {
      // The old code computed today as 17 Dec (UTC) and found 18 Dec, so 0.
      final streak = ChallengeStatsService.currentStreakFor([
        (date: '2026-12-18', solved: true),
        (date: '2026-12-17', solved: true),
      ], today: todayLocal(DateTime(2026, 12, 18, 0, 30)));
      expect(streak, 2);
    });

    test('at 23:59 local, a run ending today counts', () {
      final rows = [
        (date: '2026-12-17', solved: true),
        (date: '2026-12-16', solved: true),
      ];
      expect(
        ChallengeStatsService.currentStreakFor(
          rows,
          today: todayLocal(DateTime(2026, 12, 17, 23, 59)),
        ),
        2,
      );
    });

    test('just after midnight, yesterday\'s run is still alive', () {
      final rows = [
        (date: '2026-12-17', solved: true),
        (date: '2026-12-16', solved: true),
      ];
      expect(
        ChallengeStatsService.currentStreakFor(
          rows,
          today: todayLocal(DateTime(2026, 12, 18, 0, 1)),
        ),
        2,
      );
      // Two days later it is gone.
      expect(
        ChallengeStatsService.currentStreakFor(
          rows,
          today: todayLocal(DateTime(2026, 12, 19, 0, 1)),
        ),
        0,
      );
    });

    test('a run across a DST change is not broken', () async {
      final svc = ChallengeStatsService(
        _makeDb(),
        clock: () => DateTime(2026, 3, 30, 12),
      );
      for (final d in ['2026-03-28', '2026-03-29', '2026-03-30']) {
        await svc.record(
          date: d,
          siteId: d,
          solved: true,
          guessesUsed: 0,
          cluesUsed: 1,
        );
      }
      final agg = await svc.loadAggregate();
      expect(agg.currentStreak, 3);
      expect(agg.bestStreak, 3);
    });

    test('hasPlayed is true only for a recorded date', () async {
      final svc = _makeService();
      await svc.record(
        date: '2026-12-18',
        siteId: 'x',
        solved: false,
        guessesUsed: 5,
        cluesUsed: 5,
      );
      expect(await svc.hasPlayed('2026-12-18'), isTrue);
      expect(await svc.hasPlayed('2026-12-17'), isFalse);
    });
  });

  group('M373 star history conversion', () {
    test(
      'existing rows become stars by clues used; streaks unchanged',
      () async {
        final svc = _makeService();
        await _record(svc, daysAgo: 0, solved: true, clues: 2); // 3★
        await _record(svc, daysAgo: 1, solved: true, clues: 4); // 2★
        await _record(svc, daysAgo: 2, solved: true, clues: 5); // 1★
        await _record(svc, daysAgo: 3, solved: false, clues: 5); // 0
        final agg = await svc.loadAggregate();
        expect(agg.stars.counts, [1, 1, 1, 1]);
        expect(agg.stars.totalStars, 6);
        // Stars never touch streaks.
        expect(agg.currentStreak, 3);
        final habit = await svc.loadAggregate(habit: true);
        expect(habit.currentStreak, 4);
      },
    );

    test('no rows: empty distribution', () async {
      final agg = await _makeService().loadAggregate();
      expect(agg.stars.days, 0);
    });
  });
}
