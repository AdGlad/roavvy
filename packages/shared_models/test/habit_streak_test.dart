import 'dart:math';

import 'package:shared_models/shared_models.dart';
import 'package:test/test.dart';

HabitPlay _p(String d, {bool solved = true}) =>
    HabitPlay(date: d, solved: solved);

/// Consecutive played days from [start] for [n] days.
List<HabitPlay> _run(String start, int n, {bool solved = true}) {
  final s = DateTime.parse(start);
  return [
    for (var i = 0; i < n; i++)
      _p(
        HabitStreak.dateKey(DateTime.utc(s.year, s.month, s.day + i)),
        solved: solved,
      ),
  ];
}

/// The pre-M359 rule (solved days only, today or yesterday), as a reference
/// for the migration property.
int _legacyCurrent(List<HabitPlay> plays, String today) {
  final byDate = <String, bool>{for (final p in plays) p.date: p.solved};
  final t = DateTime.parse(today);
  var day = DateTime.utc(t.year, t.month, t.day);
  if (!byDate.containsKey(HabitStreak.dateKey(day))) {
    day = DateTime.utc(day.year, day.month, day.day - 1);
  }
  var n = 0;
  while (byDate[HabitStreak.dateKey(day)] == true) {
    n++;
    day = DateTime.utc(day.year, day.month, day.day - 1);
  }
  return n;
}

void main() {
  group('played days count', () {
    test('a failed day counts like a solved day', () {
      final r = HabitStreak.compute([
        _p('2026-12-16'),
        _p('2026-12-17', solved: false),
        _p('2026-12-18', solved: false),
      ], today: '2026-12-18');
      expect(r.current, 3);
      expect(r.best, 3);
      expect(r.playedToday, isTrue);
    });

    test('today unplayed does not break the run', () {
      final r = HabitStreak.compute(
        _run('2026-12-15', 3),
        today: '2026-12-18',
      );
      expect(r.current, 3);
      expect(r.playedToday, isFalse);
      expect(r.strip.last.status, HabitDayStatus.pending);
    });

    test('no plays: empty result with a 7-day strip', () {
      final r = HabitStreak.compute(const [], today: '2026-12-18');
      expect(r.current, 0);
      expect(r.best, 0);
      expect(r.strip, hasLength(7));
      expect(r.strip.first.date, '2026-12-12');
      expect(r.strip.last.date, '2026-12-18');
    });

    test('duplicate dates count once; future dates are ignored', () {
      final r = HabitStreak.compute([
        _p('2026-12-17', solved: false),
        _p('2026-12-17'),
        _p('2026-12-18'),
        _p('2026-12-25'),
      ], today: '2026-12-18');
      expect(r.current, 2);
      expect(r.strip[5].status, HabitDayStatus.solved);
    });
  });

  group('freezes', () {
    test('one freeze earned per 7 played days, max 2 held', () {
      expect(
        HabitStreak.compute(_run('2026-11-01', 6), today: '2026-11-06')
            .freezesHeld,
        0,
      );
      expect(
        HabitStreak.compute(_run('2026-11-01', 7), today: '2026-11-07')
            .freezesHeld,
        1,
      );
      expect(
        HabitStreak.compute(_run('2026-11-01', 14), today: '2026-11-14')
            .freezesHeld,
        2,
      );
      expect(
        HabitStreak.compute(_run('2026-11-01', 28), today: '2026-11-28')
            .freezesHeld,
        2,
      );
    });

    test('a single missed day is covered automatically', () {
      final r = HabitStreak.compute([
        ..._run('2026-12-01', 7),
        ..._run('2026-12-09', 2),
      ], today: '2026-12-10');
      expect(r.current, 9); // freeze day does not add a day
      expect(r.freezesHeld, 0);
      expect(r.freezeDays, ['2026-12-08']);
      expect(r.freezeDaysUsed, 1);
      expect(r.freezeKeptStreak, isTrue);
      expect(
        r.strip.map((d) => d.status).toList(),
        [
          HabitDayStatus.solved, // 4
          HabitDayStatus.solved,
          HabitDayStatus.solved,
          HabitDayStatus.solved, // 7
          HabitDayStatus.freeze, // 8
          HabitDayStatus.solved,
          HabitDayStatus.solved, // 10
        ],
      );
    });

    test('yesterday missed with a freeze: run alive while today is open', () {
      final r = HabitStreak.compute(
        _run('2026-12-01', 7),
        today: '2026-12-09',
      );
      expect(r.current, 7);
      expect(r.freezeDays, ['2026-12-08']);
      expect(r.strip[5].status, HabitDayStatus.freeze);
      expect(r.strip[6].status, HabitDayStatus.pending);
    });

    test('a missed day without a freeze breaks the run', () {
      final r = HabitStreak.compute([
        ..._run('2026-12-01', 3),
        _p('2026-12-05'),
      ], today: '2026-12-05');
      expect(r.current, 1);
      expect(r.best, 3);
      expect(r.strip[5].status, HabitDayStatus.missed);
    });

    test('a gap of 2 breaks the run and spends no freeze', () {
      final r = HabitStreak.compute([
        ..._run('2026-12-01', 7),
        _p('2026-12-10'),
      ], today: '2026-12-10');
      expect(r.current, 1);
      expect(r.best, 7);
      expect(r.freezesHeld, 1);
      expect(r.freezeDays, isEmpty);
      expect(r.freezeKeptStreak, isFalse);
    });

    test('trailing gap of 2 (today open) breaks the run', () {
      final r = HabitStreak.compute(
        _run('2026-12-01', 7),
        today: '2026-12-10',
      );
      expect(r.current, 0);
      expect(r.freezesHeld, 1);
    });

    test('two held freezes cover two separate single misses', () {
      final r = HabitStreak.compute([
        ..._run('2026-11-01', 14),
        _p('2026-11-16'),
        _p('2026-11-18'),
      ], today: '2026-11-18');
      expect(r.current, 16);
      expect(r.freezeDays, ['2026-11-15', '2026-11-17']);
      expect(r.freezesHeld, 0);
    });

    test('a freeze outside the strip is not announced', () {
      final r = HabitStreak.compute([
        ..._run('2026-11-01', 7),
        ..._run('2026-11-09', 10),
      ], today: '2026-11-18');
      expect(r.freezeDays, ['2026-11-08']);
      expect(r.freezeKeptStreak, isFalse);
    });
  });

  group('local dates, time zones and DST', () {
    test('dateKey uses the wall-clock date, not UTC', () {
      // 23:30 local on 17 Dec stays 17 Dec whatever the offset.
      expect(HabitStreak.dateKey(DateTime(2026, 12, 17, 23, 30)), '2026-12-17');
      expect(HabitStreak.dateKey(DateTime(2026, 12, 18, 0, 10)), '2026-12-18');
    });

    test('runs across DST changes are unbroken (EU and US)', () {
      for (final start in ['2026-03-27', '2026-10-23', '2026-03-06']) {
        final r = HabitStreak.compute(
          _run(start, 5),
          today: HabitStreak.dateKey(
            DateTime.utc(
              DateTime.parse(start).year,
              DateTime.parse(start).month,
              DateTime.parse(start).day + 4,
            ),
          ),
        );
        expect(r.current, 5, reason: start);
      }
    });

    test('ahead of UTC: today local with rows on local dates keeps the run',
        () {
      // Local is already 19 Dec (e.g. NZ) while UTC is 18 Dec.
      final r = HabitStreak.compute(
        _run('2026-12-17', 3),
        today: '2026-12-19',
      );
      expect(r.current, 3);
      expect(r.playedToday, isTrue);
    });

    test('across a month and year boundary', () {
      final r = HabitStreak.compute(
        _run('2026-12-29', 5),
        today: '2027-01-02',
      );
      expect(r.current, 5);
      expect(r.strip.last.date, '2027-01-02');
    });
  });

  group('migration never lowers a streak', () {
    test('legacy values are a floor', () {
      final r = HabitStreak.compute(
        [_p('2026-12-18')],
        today: '2026-12-18',
        legacyCurrent: 4,
        legacyBest: 9,
      );
      expect(r.current, 4);
      expect(r.best, 9);
    });

    test('random histories: new current >= old solved-day current', () {
      final rnd = Random(359);
      for (var trial = 0; trial < 500; trial++) {
        final plays = <HabitPlay>[];
        for (var d = 0; d < 40; d++) {
          if (rnd.nextDouble() < 0.75) {
            plays.add(
              _p(
                HabitStreak.dateKey(DateTime.utc(2026, 11, 10 + d)),
                solved: rnd.nextDouble() < 0.7,
              ),
            );
          }
        }
        const today = '2026-12-19';
        final legacy = _legacyCurrent(plays, today);
        final r = HabitStreak.compute(plays, today: today);
        expect(r.current, greaterThanOrEqualTo(legacy), reason: '$trial');
        expect(r.best, greaterThanOrEqualTo(r.current));
      }
    });
  });
}
