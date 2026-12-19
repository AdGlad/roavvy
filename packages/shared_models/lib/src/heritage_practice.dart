// Heritage Daily practice archive (M377, ADR-200). Pure, offline.
//
// Past Heritage Daily puzzles the user did not play can be played later as
// "practice": stars and a passport stamp, but never the streak (ADR-199) and
// XP only inside the existing side-quest cap. A day already played as the
// daily is never offered again.

/// A past puzzle that exists on the server (`daily_challenge/{date}`). Only
/// the date and difficulty are known to the list, so it never spoils the site.
class PracticeCandidate {
  const PracticeCandidate({
    required this.date,
    required this.difficulty,
    this.difficultyLevel,
  });

  /// Local date key `YYYY-MM-DD`.
  final String date;

  /// Tier: `easy`, `medium` or `hard`.
  final String difficulty;

  /// 1–5 when the server set it (M376), else null.
  final int? difficultyLevel;
}

/// Where a missed day stands in the practice archive.
enum PracticeStatus {
  /// Not started.
  open,

  /// Started (as practice, or as a daily that was left unfinished).
  inProgress,

  /// Finished as practice: shows its stars, cannot be played again.
  practised,
}

/// One row of the practice list.
class PracticeDay {
  const PracticeDay({
    required this.date,
    required this.difficulty,
    this.difficultyLevel,
    this.status = PracticeStatus.open,
    this.stars,
  });

  final String date;
  final String difficulty;
  final int? difficultyLevel;
  final PracticeStatus status;

  /// Stars earned in practice (0–3); null until [PracticeStatus.practised].
  final int? stars;

  bool get playable => status != PracticeStatus.practised;

  @override
  bool operator ==(Object other) =>
      other is PracticeDay &&
      other.date == date &&
      other.difficulty == difficulty &&
      other.difficultyLevel == difficultyLevel &&
      other.status == status &&
      other.stars == stars;

  @override
  int get hashCode =>
      Object.hash(date, difficulty, difficultyLevel, status, stars);

  @override
  String toString() => 'PracticeDay($date, $difficulty, ${status.name})';
}

abstract final class HeritagePractice {
  /// Days per page: the last 30 first, then older pages of 30.
  static const int pageDays = 30;

  /// The date keys of [page] (0 = the [pageDays] days before [today]),
  /// newest first. Today is never included: it is the daily, not practice.
  static List<String> pageDates(String today, int page) {
    final t = _day(today);
    final start = page * pageDays + 1;
    return [
      for (var i = start; i < start + pageDays; i++)
        _key(DateTime.utc(t.year, t.month, t.day - i)),
    ];
  }

  /// The range of [page] as `from` (inclusive) .. `toExclusive`, for a
  /// document-id range query.
  static ({String from, String toExclusive}) pageRange(String today, int page) {
    final dates = pageDates(today, page);
    final newest = _day(dates.first);
    return (
      from: dates.last,
      toExclusive:
          _key(DateTime.utc(newest.year, newest.month, newest.day + 1)),
    );
  }

  /// True when [date] may be played as practice: a past day (before
  /// [today]) that was not already played as the daily.
  static bool canPractise({
    required String date,
    required String today,
    required Set<String> dailyPlayed,
  }) =>
      date.compareTo(today) < 0 && !dailyPlayed.contains(date);

  /// The practice list: [candidates] the user missed, newest first.
  ///
  /// Days in [dailyPlayed] (finished as the daily) and today or later are
  /// left out. [practisedStars] marks days finished as practice (with their
  /// stars); [inProgress] marks days started but not finished.
  static List<PracticeDay> missedDays({
    required Iterable<PracticeCandidate> candidates,
    required String today,
    required Set<String> dailyPlayed,
    Map<String, int> practisedStars = const {},
    Set<String> inProgress = const {},
  }) {
    final seen = <String>{};
    final out = <PracticeDay>[];
    for (final c in candidates) {
      if (!seen.add(c.date)) continue;
      if (!canPractise(date: c.date, today: today, dailyPlayed: dailyPlayed)) {
        continue;
      }
      final stars = practisedStars[c.date];
      out.add(
        PracticeDay(
          date: c.date,
          difficulty: c.difficulty,
          difficultyLevel: c.difficultyLevel,
          status: stars != null
              ? PracticeStatus.practised
              : inProgress.contains(c.date)
                  ? PracticeStatus.inProgress
                  : PracticeStatus.open,
          stars: stars,
        ),
      );
    }
    out.sort((a, b) => b.date.compareTo(a.date));
    return out;
  }

  static DateTime _day(String date) {
    final d = DateTime.parse(date);
    return DateTime.utc(d.year, d.month, d.day);
  }

  static String _key(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}
