// M377: Heritage Daily practice archive (pure rules).
import 'package:shared_models/shared_models.dart';
import 'package:test/test.dart';

PracticeCandidate _c(String date, [String tier = 'easy', int? level]) =>
    PracticeCandidate(date: date, difficulty: tier, difficultyLevel: level);

void main() {
  group('HeritagePractice pages', () {
    test('page 0 is the 30 days before today, newest first', () {
      final dates = HeritagePractice.pageDates('2026-12-19', 0);
      expect(dates, hasLength(30));
      expect(dates.first, '2026-12-18');
      expect(dates.last, '2026-11-19');
      expect(dates, isNot(contains('2026-12-19')));
    });

    test('page 1 continues where page 0 ended', () {
      final dates = HeritagePractice.pageDates('2026-12-19', 1);
      expect(dates.first, '2026-11-18');
      expect(dates.last, '2026-10-20');
    });

    test('range covers the page for a document-id query', () {
      final r = HeritagePractice.pageRange('2026-12-19', 0);
      expect(r.from, '2026-11-19');
      expect(r.toExclusive, '2026-12-19');
      final r1 = HeritagePractice.pageRange('2026-03-01', 0);
      expect(r1.toExclusive, '2026-03-01');
      expect(r1.from, '2026-01-30');
    });
  });

  group('HeritagePractice.missedDays', () {
    test('lists missed past days newest first with date and difficulty', () {
      final days = HeritagePractice.missedDays(
        candidates: [_c('2026-12-10', 'hard', 5), _c('2026-12-17')],
        today: '2026-12-19',
        dailyPlayed: const {},
      );
      expect(days.map((d) => d.date), ['2026-12-17', '2026-12-10']);
      expect(days.last.difficulty, 'hard');
      expect(days.last.difficultyLevel, 5);
      expect(days.every((d) => d.status == PracticeStatus.open), isTrue);
    });

    test('days already played as the daily are never offered', () {
      final days = HeritagePractice.missedDays(
        candidates: [_c('2026-12-17'), _c('2026-12-18')],
        today: '2026-12-19',
        dailyPlayed: {'2026-12-18'},
      );
      expect(days.map((d) => d.date), ['2026-12-17']);
    });

    test('today and future puzzles are not practice', () {
      final days = HeritagePractice.missedDays(
        candidates: [_c('2026-12-19'), _c('2026-12-20'), _c('2026-12-01')],
        today: '2026-12-19',
        dailyPlayed: const {},
      );
      expect(days.map((d) => d.date), ['2026-12-01']);
    });

    test('practised and in-progress days carry their status', () {
      final days = HeritagePractice.missedDays(
        candidates: [_c('2026-12-15'), _c('2026-12-16'), _c('2026-12-16')],
        today: '2026-12-19',
        dailyPlayed: const {},
        practisedStars: {'2026-12-15': 2},
        inProgress: {'2026-12-16'},
      );
      expect(days, hasLength(2));
      expect(days[0].status, PracticeStatus.inProgress);
      expect(days[0].playable, isTrue);
      expect(days[1].status, PracticeStatus.practised);
      expect(days[1].stars, 2);
      expect(days[1].playable, isFalse);
    });

    test('canPractise', () {
      expect(
        HeritagePractice.canPractise(
          date: '2026-12-18',
          today: '2026-12-19',
          dailyPlayed: const {},
        ),
        isTrue,
      );
      expect(
        HeritagePractice.canPractise(
          date: '2026-12-18',
          today: '2026-12-19',
          dailyPlayed: {'2026-12-18'},
        ),
        isFalse,
      );
      expect(
        HeritagePractice.canPractise(
          date: '2026-12-19',
          today: '2026-12-19',
          dailyPlayed: const {},
        ),
        isFalse,
      );
    });
  });

  group('practice never touches the streak', () {
    test('HabitStreak ignores practice plays', () {
      final daily = [
        const HabitPlay(date: '2026-12-18', solved: true),
        const HabitPlay(date: '2026-12-19', solved: true),
      ];
      final base = HabitStreak.compute(daily, today: '2026-12-19');
      final withPractice = HabitStreak.compute([
        ...daily,
        // Practice fills the gap days before the run: must not extend it.
        const HabitPlay(date: '2026-12-17', solved: true, practice: true),
        const HabitPlay(date: '2026-12-16', solved: true, practice: true),
        const HabitPlay(date: '2026-12-15', solved: false, practice: true),
      ], today: '2026-12-19');
      expect(withPractice.current, base.current);
      expect(withPractice.best, base.best);
      expect(withPractice.current, 2);
    });

    test('practice alone gives no streak', () {
      final r = HabitStreak.compute([
        const HabitPlay(date: '2026-12-18', solved: true, practice: true),
      ], today: '2026-12-19');
      expect(r.current, 0);
    });
  });

  test('a practice day is still a passport stamp, marked practice', () {
    final stamps = HeritagePassport.stamps(history: [
      const PassportDayRow(
        date: '2026-12-10',
        siteId: '208',
        solved: true,
        finished: true,
        cluesUsed: 2,
        practice: true,
      ),
    ]);
    expect(stamps, hasLength(1));
    expect(stamps.single.practice, isTrue);
    expect(stamps.single.stars, 3);
    expect(stamps.single.copyWith(beenHere: true).practice, isTrue);
  });
}
