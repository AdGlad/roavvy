import 'package:drift/drift.dart' show Value, OrderingTerm;
import 'package:intl/intl.dart';
import 'package:shared_models/shared_models.dart'
    show
        HabitPlay,
        HabitStreak,
        HabitStreakResult,
        HeritageDayRow,
        HeritageStarDistribution;

import '../../data/db/roavvy_database.dart';

// ── Aggregate model ───────────────────────────────────────────────────────────

/// Aggregated challenge statistics computed from the local [ChallengeStatsTable].
class ChallengeAggregate {
  const ChallengeAggregate({
    required this.totalPlayed,
    required this.totalSolved,
    required this.currentStreak,
    required this.bestStreak,
    required this.avgGuesses,
    required this.avgClues,
    this.habit,
    this.stars = HeritageStarDistribution.empty,
    this.practicePlayed = 0,
    this.practiceSolved = 0,
    this.practiceStars = 0,
  });

  /// Practice archive days (M377), counted apart: every other field here
  /// (played, solved, win rate, streaks, averages, stars) is daily games only.
  final int practicePlayed;

  final int practiceSolved;

  /// Stars earned in practice.
  final int practiceStars;

  final int totalPlayed;

  /// Days by stars (M373), converted from history: solved rows earn stars by
  /// clues used, misses 0. For stats only; streaks never read it.
  final HeritageStarDistribution stars;
  final int totalSolved;

  /// Consecutive days the user solved the challenge ending today (or yesterday).
  final int currentStreak;

  final int bestStreak;

  /// Average wrong guesses on solved days.
  final double avgGuesses;

  /// Average clues used on solved days.
  final double avgClues;

  /// The forgiving played-day streak (M359), set only with `ux_v3_habit` on.
  /// Then [currentStreak] / [bestStreak] are its values: days played, never
  /// lower than the old solved-day streak.
  final HabitStreakResult? habit;
}

// ── Service ───────────────────────────────────────────────────────────────────

/// Reads and writes per-day challenge stats from [ChallengeStatsTable].
///
/// Stats are recorded once per game session when the game ends (solve or fail).
/// Never synced to Firestore — private per-device data (ADR-002).
class ChallengeStatsService {
  /// [clock] returns the device's local wall-clock time; injectable for tests.
  const ChallengeStatsService(
    this._db, {
    DateTime Function() clock = DateTime.now,
  }) : _clock = clock;

  final RoavvyDatabase _db;
  final DateTime Function() _clock;

  // ── Writes ────────────────────────────────────────────────────────────────

  /// Records the result of one completed game session.
  ///
  /// Upserts — replaying a day overwrites the previous row. [practice]
  /// marks a past day finished in the practice archive (M377).
  Future<void> record({
    required String date,
    required String siteId,
    required bool solved,
    required int guessesUsed,
    required int cluesUsed,
    int durationSecs = 0,
    bool practice = false,
  }) async {
    await _db
        .into(_db.challengeStatsTable)
        .insertOnConflictUpdate(
          ChallengeStatsTableCompanion.insert(
            date: date,
            siteId: siteId,
            solved: Value(solved ? 1 : 0),
            guessesUsed: Value(guessesUsed),
            cluesUsed: Value(cluesUsed),
            durationSecs: Value(durationSecs),
            practice: Value(practice ? 1 : 0),
          ),
        );
  }

  /// True when a game for [date] (`YYYY-MM-DD`, local) has ended, solved or
  /// failed. Used by the streak reminder (M355 B2). Practice rows (M377)
  /// are not the day's daily game, so they do not count.
  Future<bool> hasPlayed(String date) async {
    final row =
        await (_db.select(_db.challengeStatsTable)
              ..where((t) => t.date.equals(date))
              ..where((t) => t.practice.equals(0)))
            .getSingleOrNull();
    return row != null;
  }

  // ── Dev helpers ───────────────────────────────────────────────────────────

  /// Deletes the stats row for [date]. Used only in debug builds for testing.
  Future<void> deleteForDate(String date) async {
    await (_db.delete(_db.challengeStatsTable)
      ..where((t) => t.date.equals(date))).go();
  }

  // ── Reads ─────────────────────────────────────────────────────────────────

  /// Computes aggregate statistics from all stored rows.
  ///
  /// With [habit] (flag `ux_v3_habit`, M359) the streaks follow the forgiving
  /// played-day rule ([HabitStreak]); without it, today's solved-day rule.
  ///
  /// Practice rows (M377) never reach the daily figures or the streak; they
  /// are counted in [ChallengeAggregate.practicePlayed] and friends.
  Future<ChallengeAggregate> loadAggregate({bool habit = false}) async {
    final all =
        await (_db.select(_db.challengeStatsTable)
          ..orderBy([(t) => OrderingTerm.desc(t.date)])).get();
    final rows = [
      for (final r in all)
        if (r.practice == 0) r,
    ];
    final practiceRows = [
      for (final r in all)
        if (r.practice != 0) r,
    ];
    final practiceStars =
        HeritageStarDistribution.fromHistory([
          for (final r in practiceRows)
            (solved: r.solved == 1, cluesUsed: r.cluesUsed),
        ]).totalStars;
    final practicePlayed = practiceRows.length;
    final practiceSolved = practiceRows.where((r) => r.solved == 1).length;

    if (rows.isEmpty) {
      return ChallengeAggregate(
        totalPlayed: 0,
        totalSolved: 0,
        currentStreak: 0,
        bestStreak: 0,
        avgGuesses: 0,
        avgClues: 0,
        habit:
            habit
                ? HabitStreak.compute(
                  const [],
                  today: DateFormat('yyyy-MM-dd').format(_clock()),
                )
                : null,
        practicePlayed: practicePlayed,
        practiceSolved: practiceSolved,
        practiceStars: practiceStars,
      );
    }

    final totalPlayed = rows.length;
    final solvedRows = rows.where((r) => r.solved == 1).toList();
    final totalSolved = solvedRows.length;

    final avgGuesses =
        totalSolved > 0
            ? solvedRows.map((r) => r.guessesUsed).reduce((a, b) => a + b) /
                totalSolved
            : 0.0;
    final avgClues =
        totalSolved > 0
            ? solvedRows.map((r) => r.cluesUsed).reduce((a, b) => a + b) /
                totalSolved
            : 0.0;

    final stars = HeritageStarDistribution.fromHistory([
      for (final r in rows) (solved: r.solved == 1, cluesUsed: r.cluesUsed),
    ]);

    final currentStreak = _currentStreak(rows);
    final bestStreak = _bestStreak(rows);

    // M359: recompute under the played-day rule; the old solved-day values
    // are a floor, so switching the flag on never lowers a streak.
    final habitResult =
        habit
            ? HabitStreak.compute(
              // M377: practice plays are passed flagged; HabitStreak skips them.
              [
                for (final r in all)
                  HabitPlay(
                    date: r.date,
                    solved: r.solved == 1,
                    practice: r.practice != 0,
                  ),
              ],
              today: DateFormat('yyyy-MM-dd').format(_clock()),
              legacyCurrent: currentStreak,
              legacyBest: bestStreak,
            )
            : null;

    return ChallengeAggregate(
      totalPlayed: totalPlayed,
      totalSolved: totalSolved,
      currentStreak: habitResult?.current ?? currentStreak,
      bestStreak: habitResult?.best ?? bestStreak,
      avgGuesses: avgGuesses,
      avgClues: avgClues,
      habit: habitResult,
      stars: stars,
      practicePlayed: practicePlayed,
      practiceSolved: practiceSolved,
      practiceStars: practiceStars,
    );
  }

  /// Returns the most-recent 30 days of challenge history in descending order.
  Future<List<({String date, bool solved, int guessesUsed})>>
  last30Days() async {
    final rows =
        await (_db.select(_db.challengeStatsTable)
              ..where((t) => t.practice.equals(0))
              ..orderBy([(t) => OrderingTerm.desc(t.date)])
              ..limit(30))
            .get();
    return rows
        .map(
          (r) => (
            date: r.date,
            solved: r.solved == 1,
            guessesUsed: r.guessesUsed,
          ),
        )
        .toList();
  }

  /// Every finished day, newest first, for Heritage Daily stats v2 (M374):
  /// stars, best region and the 30-day star grid. Daily games only: practice
  /// days (M377) are shown apart.
  Future<List<HeritageDayRow>> heritageDayRows() async {
    final rows =
        await (_db.select(_db.challengeStatsTable)
              ..where((t) => t.practice.equals(0))
              ..orderBy([(t) => OrderingTerm.desc(t.date)]))
            .get();
    return [
      for (final r in rows)
        (
          date: r.date,
          siteId: r.siteId,
          solved: r.solved == 1,
          cluesUsed: r.cluesUsed,
        ),
    ];
  }

  // ── Streak helpers ────────────────────────────────────────────────────────

  /// Current streak: consecutive days solved counting back from today/yesterday.
  ///
  /// Rows are stored under the device's LOCAL calendar date ([todayLocal]),
  /// so "today" is the local date too (M355 B1). Comparing a UTC "today"
  /// with local rows reset the streak for users ahead of UTC.
  int _currentStreak(List<ChallengeStatsRow> rows) => currentStreakFor([
    for (final r in rows) (date: r.date, solved: r.solved == 1),
  ], today: DateFormat('yyyy-MM-dd').format(_clock()));

  /// Pure streak count over [rowsDesc] (newest first) for the local calendar
  /// date [today] (`YYYY-MM-DD`). Dates are compared as calendar days, never
  /// as instants, so DST changes and time zones cannot break a run.
  static int currentStreakFor(
    List<({String date, bool solved})> rowsDesc, {
    required String today,
  }) {
    final todayDay = _day(today);
    int streak = 0;
    DateTime? expected;

    for (final row in rowsDesc) {
      if (!row.solved) break;
      final rowDay = _day(row.date);

      if (expected == null) {
        // First row: accept today or yesterday.
        final yesterday = DateTime.utc(
          todayDay.year,
          todayDay.month,
          todayDay.day - 1,
        );
        if (rowDay == todayDay || rowDay == yesterday) {
          streak++;
          expected = DateTime.utc(rowDay.year, rowDay.month, rowDay.day - 1);
        } else {
          break;
        }
      } else {
        if (rowDay == expected) {
          streak++;
          expected = DateTime.utc(rowDay.year, rowDay.month, rowDay.day - 1);
        } else {
          break;
        }
      }
    }
    return streak;
  }

  /// A `YYYY-MM-DD` key as a UTC calendar day (no time-zone or DST shift).
  static DateTime _day(String date) {
    final d = DateTime.parse(date);
    return DateTime.utc(d.year, d.month, d.day);
  }

  /// Best streak ever: longest consecutive solved run in the history.
  int _bestStreak(List<ChallengeStatsRow> rows) {
    // rows ordered DESC; reverse to ascending for scanning.
    final asc = rows.reversed.toList();
    int best = 0;
    int current = 0;
    DateTime? prev;

    for (final row in asc) {
      final rowDate = _day(row.date);
      if (row.solved == 1) {
        if (prev == null || rowDate.difference(prev).inDays == 1) {
          current++;
        } else {
          current = 1;
        }
        if (current > best) best = current;
        prev = rowDate;
      } else {
        current = 0;
        prev = null;
      }
    }
    return best;
  }
}
