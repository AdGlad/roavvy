// Forgiving Heritage streak (M359, ADR-199 rule 3).
//
// Pure rules, no I/O. Every date is a LOCAL calendar date key `YYYY-MM-DD`
// (the date the device showed when the game was played). Dates are compared
// as calendar days, never as instants, so time zones and DST cannot change a
// result.

/// One finished Daily Challenge game on a local calendar [date]
/// (`YYYY-MM-DD`). [solved] is false for a failed or revealed game.
class HabitPlay {
  const HabitPlay({
    required this.date,
    required this.solved,
    this.practice = false,
  });

  final String date;
  final bool solved;

  /// A past day played from the practice archive (M377). Practice never
  /// changes the streak: [HabitStreak.compute] ignores these plays.
  final bool practice;
}

/// How one day looks in the 7-day streak strip.
enum HabitDayStatus {
  /// Played and solved: counts, with a gold dot.
  solved,

  /// Played but not solved: still counts.
  played,

  /// Not played, covered by an earned freeze (ice chip).
  freeze,

  /// Not played and not covered.
  missed,

  /// Today, not played yet (nothing is lost until the day ends).
  pending,
}

/// One day of the strip, oldest first.
class HabitStripDay {
  const HabitStripDay({required this.date, required this.status});

  /// Local calendar date `YYYY-MM-DD`.
  final String date;
  final HabitDayStatus status;
}

/// The result of [HabitStreak.compute].
class HabitStreakResult {
  const HabitStreakResult({
    required this.current,
    required this.best,
    required this.freezesHeld,
    required this.freezeDays,
    required this.strip,
    required this.currentRunFreezeDays,
    required this.playedToday,
  });

  static const empty = HabitStreakResult(
    current: 0,
    best: 0,
    freezesHeld: 0,
    freezeDays: [],
    strip: [],
    currentRunFreezeDays: [],
    playedToday: false,
  );

  /// Played days in the current run (freeze days do not add a day).
  final int current;

  /// Longest run ever, never lower than [current].
  final int best;

  /// Freezes in hand (0–[HabitStreak.maxFreezes]).
  final int freezesHeld;

  /// Every day a freeze covered, oldest first.
  final List<String> freezeDays;

  /// Freeze days inside the current run, oldest first.
  final List<String> currentRunFreezeDays;

  /// The last 7 days ending today, oldest first.
  final List<HabitStripDay> strip;

  final bool playedToday;

  /// Number of freeze days used, ever.
  int get freezeDaysUsed => freezeDays.length;

  /// True when a freeze inside the current run is visible in the strip:
  /// show "Your freeze kept your streak".
  bool get freezeKeptStreak {
    if (current == 0 || currentRunFreezeDays.isEmpty) return false;
    final shown = {for (final d in strip) d.date};
    return currentRunFreezeDays.any(shown.contains);
  }
}

/// The forgiving streak rules.
///
/// - A day counts when it was played, solved or not.
/// - One freeze is earned for every 7 played days, at most [maxFreezes] held.
///   Freezes are never sold.
/// - A freeze is used automatically for a single missed day between played
///   days (or for yesterday while today is still unplayed). Two or more
///   missed days in a row break the run, and no freeze is spent on them.
/// - Today unplayed never breaks a run: the day is not over.
abstract final class HabitStreak {
  static const int maxFreezes = 2;
  static const int playedDaysPerFreeze = 7;
  static const int stripLength = 7;

  /// The local calendar date key of [localNow] (`YYYY-MM-DD`).
  static String dateKey(DateTime localNow) {
    final m = localNow.month.toString().padLeft(2, '0');
    final d = localNow.day.toString().padLeft(2, '0');
    return '${localNow.year.toString().padLeft(4, '0')}-$m-$d';
  }

  /// Computes the streak over [plays] (any order; duplicates of a date count
  /// once, solved if any copy was solved) for the local date [today].
  /// Practice plays ([HabitPlay.practice], M377) are ignored.
  ///
  /// [legacyCurrent] / [legacyBest] are the old solved-day streaks for the
  /// same history: the result is never lower (migration, ADR-199).
  static HabitStreakResult compute(
    Iterable<HabitPlay> plays, {
    required String today,
    int legacyCurrent = 0,
    int legacyBest = 0,
  }) {
    final todayDay = _day(today);
    // Merge duplicates; ignore future dates (clock changes).
    final byDay = <int, bool>{};
    for (final p in plays) {
      // M377: practice days never count for (or against) the streak.
      if (p.practice) continue;
      final n = _dayNumber(_day(p.date));
      if (n > _dayNumber(todayDay)) continue;
      byDay[n] = (byDay[n] ?? false) || p.solved;
    }
    final todayN = _dayNumber(todayDay);
    final freezeDays = <int>{};

    var run = 0;
    var best = 0;
    var freezes = 0;
    var playedCount = 0;
    var runFreezes = <int>[];

    if (byDay.isNotEmpty) {
      final days = byDay.keys.toList()..sort();
      int? last;
      for (final n in days) {
        if (last != null) {
          final gap = n - last - 1;
          if (gap == 1 && freezes > 0 && run > 0) {
            freezes--;
            freezeDays.add(last + 1);
            runFreezes.add(last + 1);
          } else if (gap >= 1) {
            run = 0;
            runFreezes = [];
          }
        }
        run++;
        playedCount++;
        if (playedCount % playedDaysPerFreeze == 0 && freezes < maxFreezes) {
          freezes++;
        }
        if (run > best) best = run;
        last = n;
      }

      // Trailing gap up to yesterday (today unplayed is still open).
      final lastPlayed = last!;
      final missedBeforeToday =
          byDay.containsKey(todayN) ? 0 : todayN - lastPlayed - 1;
      if (missedBeforeToday == 1 && freezes > 0 && run > 0) {
        freezes--;
        freezeDays.add(lastPlayed + 1);
        runFreezes.add(lastPlayed + 1);
      } else if (missedBeforeToday >= 1) {
        run = 0;
        runFreezes = [];
      }
    }

    final current = run > legacyCurrent ? run : legacyCurrent;
    var bestOut = best > legacyBest ? best : legacyBest;
    if (current > bestOut) bestOut = current;

    final strip = <HabitStripDay>[
      for (var i = stripLength - 1; i >= 0; i--)
        _stripDay(todayN - i, todayN, byDay, freezeDays),
    ];

    return HabitStreakResult(
      current: current,
      best: bestOut,
      freezesHeld: freezes,
      freezeDays: [for (final n in freezeDays.toList()..sort()) _key(n)],
      currentRunFreezeDays: [for (final n in runFreezes) _key(n)],
      strip: strip,
      playedToday: byDay.containsKey(todayN),
    );
  }

  static HabitStripDay _stripDay(
    int n,
    int todayN,
    Map<int, bool> byDay,
    Set<int> freezeDays,
  ) {
    final HabitDayStatus status;
    final solved = byDay[n];
    if (solved != null) {
      status = solved ? HabitDayStatus.solved : HabitDayStatus.played;
    } else if (freezeDays.contains(n)) {
      status = HabitDayStatus.freeze;
    } else if (n == todayN) {
      status = HabitDayStatus.pending;
    } else {
      status = HabitDayStatus.missed;
    }
    return HabitStripDay(date: _key(n), status: status);
  }

  /// A `YYYY-MM-DD` key as a UTC calendar day (no zone or DST shift).
  static DateTime _day(String date) {
    final d = DateTime.parse(date);
    return DateTime.utc(d.year, d.month, d.day);
  }

  static int _dayNumber(DateTime utcDay) =>
      utcDay.millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;

  static String _key(int dayNumber) => dateKey(
        DateTime.fromMillisecondsSinceEpoch(
          dayNumber * Duration.millisecondsPerDay,
          isUtc: true,
        ),
      );
}
