import 'heritage_score.dart';

/// One finished Heritage Daily day, as stats read it (M374).
typedef HeritageDayRow = ({
  String date,
  String siteId,
  bool solved,
  int cluesUsed,
});

/// Heritage Daily stats v2 (M374, ADR-200, flag `heritage_v2`). Pure.
abstract final class HeritageStats {
  /// Stars for a history row (0 for a miss).
  static int starsOf(HeritageDayRow r) =>
      HeritageScore.fromHistory(solved: r.solved, cluesUsed: r.cluesUsed);

  /// Days by stars: index 0 (missed) to 3.
  static HeritageStarDistribution distribution(Iterable<HeritageDayRow> rows) =>
      HeritageStarDistribution.fromHistory([
        for (final r in rows) (solved: r.solved, cluesUsed: r.cluesUsed),
      ]);

  /// The UNESCO region where the player earned the most stars; ties go to
  /// the region with more solved days, then alphabetical. Null when no star
  /// was earned or no row's site has a known region.
  static String? bestRegion(
    Iterable<HeritageDayRow> rows,
    String? Function(String siteId) regionOf,
  ) {
    final stars = <String, int>{};
    final solved = <String, int>{};
    for (final r in rows) {
      final s = starsOf(r);
      if (s == 0) continue;
      final region = regionOf(r.siteId);
      if (region == null || region.isEmpty) continue;
      stars[region] = (stars[region] ?? 0) + s;
      solved[region] = (solved[region] ?? 0) + 1;
    }
    if (stars.isEmpty) return null;
    final regions = stars.keys.toList()
      ..sort((a, b) {
        final byStars = stars[b]!.compareTo(stars[a]!);
        if (byStars != 0) return byStars;
        final bySolved = solved[b]!.compareTo(solved[a]!);
        if (bySolved != 0) return bySolved;
        return a.compareTo(b);
      });
    return regions.first;
  }

  /// Average clue the player solved on (solved days only); null when none.
  static double? averageClueSolved(Iterable<HeritageDayRow> rows) {
    var n = 0;
    var sum = 0;
    for (final r in rows) {
      if (!r.solved) continue;
      n++;
      sum += r.cluesUsed.clamp(1, HeritageScore.maxClues);
    }
    return n == 0 ? null : sum / n;
  }

  /// What VoiceOver reads for one chart bar: "3 stars: 4 days".
  static String barSemanticsLabel(int stars, int days) =>
      '${stars == 0 ? 'Missed' : '$stars star${stars == 1 ? '' : 's'}'}: '
      '$days day${days == 1 ? '' : 's'}';
}
