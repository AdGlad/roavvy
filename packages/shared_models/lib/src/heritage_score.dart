import 'daily_challenge.dart';

/// The star score of a Heritage Daily day (M373, ADR-200 §4). Pure.
///
/// Stars come from whether the day was solved and how many clues were seen:
///
/// | Result                      | Stars |
/// |-----------------------------|-------|
/// | Solved, ≤ 2 clues seen      | 3     |
/// | Solved, 3–4 clues seen      | 2     |
/// | Solved, 5 clues seen        | 1     |
/// | Not solved                  | 0     |
///
/// "Clues seen" counts clue 1 plus every clue opened by a hand reveal or by a
/// wrong guess, capped at 5 — which is [DailyChallengeProgress.cluesRevealed]
/// (or [DailyChallengeProgress.solvedAtClue] once solved). Stars never touch
/// streaks: a played day counts whatever its stars (ADR-199).
abstract final class HeritageScore {
  /// Most stars a day can earn.
  static const int maxStars = 3;

  /// Clues a day has.
  static const int maxClues = 5;

  /// Stars for a day: [solved] and [cluesSeen] (1–5; clamped).
  static int stars({required bool solved, required int cluesSeen}) {
    if (!solved) return 0;
    final seen = cluesSeen.clamp(1, maxClues);
    if (seen <= 2) return 3;
    if (seen <= 4) return 2;
    return 1;
  }

  /// Clues seen from the actions taken: clue 1, plus one per hand reveal and
  /// per wrong guess, capped at [maxClues].
  static int cluesSeenFrom({required int reveals, required int wrongGuesses}) =>
      (1 + reveals + wrongGuesses).clamp(1, maxClues);

  /// Clues seen for a stored [progress]: the solving clue when solved, else
  /// the clues revealed so far.
  static int cluesSeenOf(DailyChallengeProgress progress) =>
      (progress.solvedAtClue ?? progress.cluesRevealed).clamp(1, maxClues);

  /// Stars for a stored [progress] (0 while unsolved).
  static int ofProgress(DailyChallengeProgress progress) =>
      stars(solved: progress.solved, cluesSeen: cluesSeenOf(progress));

  /// Converts a history row (a finished day stored before stars existed:
  /// solved + clues used) to stars. Used for stats; never for streaks.
  static int fromHistory({required bool solved, required int cluesUsed}) =>
      stars(solved: solved, cluesSeen: cluesUsed);

  /// A star line made of shapes, not colour: `★★☆` for 2 of 3.
  static String starLine(int stars) {
    final n = stars.clamp(0, maxStars);
    return '${'★' * n}${'☆' * (maxStars - n)}';
  }

  /// What VoiceOver reads: "2 of 3 stars".
  static String semanticsLabel(int stars) =>
      '${stars.clamp(0, maxStars)} of $maxStars stars';
}

/// Star totals over a history (M373): how many days earned 0, 1, 2 and 3
/// stars, for stats (M374 draws the chart).
class HeritageStarDistribution {
  const HeritageStarDistribution(this.counts);

  /// Builds the distribution from history rows (solved + clues used).
  factory HeritageStarDistribution.fromHistory(
    Iterable<({bool solved, int cluesUsed})> rows,
  ) {
    final counts = List<int>.filled(HeritageScore.maxStars + 1, 0);
    for (final r in rows) {
      counts[HeritageScore.fromHistory(
        solved: r.solved,
        cluesUsed: r.cluesUsed,
      )]++;
    }
    return HeritageStarDistribution(List.unmodifiable(counts));
  }

  static const empty = HeritageStarDistribution([0, 0, 0, 0]);

  /// Days by stars: index 0 (missed) to 3.
  final List<int> counts;

  int daysWith(int stars) => counts[stars];

  /// All stars earned.
  int get totalStars {
    var t = 0;
    for (var s = 1; s < counts.length; s++) {
      t += s * counts[s];
    }
    return t;
  }

  /// Days played.
  int get days => counts.fold(0, (a, b) => a + b);
}
