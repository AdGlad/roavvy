import 'achievement.dart';
import 'achievement_progress.dart';

/// What kind of thing a [NextGoal] points at.
enum NextGoalKind {
  achievement,
  level,

  /// "Visit a site from your wishlist" (M375, `heritage_v2`).
  wishlist,
}

/// How [NextGoalEngine.rank] weighs goals (M343 experiment
/// `exp_next_goal_ranking`).
enum NextGoalRanking {
  /// The default: goals reachable without a new trip weigh more
  /// ([NextGoalEngine.kNoTravelWeight] vs [NextGoalEngine.kTravelWeight]).
  reachableFirst,

  /// Every goal weighs the same, so the closest goal (highest progress)
  /// ranks first whether or not it needs a new trip.
  closestFirst,
}

/// The level-up candidate passed to [NextGoalEngine.rank].
///
/// Kept independent of the app's XP types so this package stays pure.
class LevelGoalInput {
  const LevelGoalInput({
    required this.nextLevel,
    required this.nextLevelLabel,
    required this.xpToNextLevel,
    required this.progressFraction,
  });

  /// 1-indexed level the user is working towards.
  final int nextLevel;
  final String nextLevelLabel;

  /// XP still needed; 0 or less means there is no next level.
  final int xpToNextLevel;

  /// Progress within the current level, 0.0–1.0.
  final double progressFraction;
}

/// One ranked goal for the Journey "next node" (M326, ADR-197).
class NextGoal {
  const NextGoal({
    required this.id,
    required this.kind,
    required this.title,
    required this.current,
    required this.target,
    required this.progress,
    required this.needsTravel,
    required this.score,
    this.achievement,
  });

  /// Achievement id, or `level_<n>` for the level-up goal.
  final String id;
  final NextGoalKind kind;

  /// Achievement title or level name.
  final String title;

  /// Current value and target, in the goal's own unit (countries, trips, XP…).
  final int current;
  final int target;

  /// 0.0–1.0.
  final double progress;

  /// True when reaching the goal needs a new trip.
  final bool needsTravel;

  /// progress × reachability weight; higher ranks first.
  final double score;

  /// The achievement, for [NextGoalKind.achievement].
  final Achievement? achievement;

  int get remaining => target - current < 0 ? 0 : target - current;

  @override
  String toString() => 'NextGoal($id, ${(score * 100).round()})';
}

/// Ranks what the user could unlock next (M326, ADR-197).
///
/// Pure and offline, like [AchievementEngine] (ADR-034).
///
/// * score = progress fraction × reachability weight;
/// * goals reachable without a new trip weigh [kNoTravelWeight], goals that
///   need one weigh [kTravelWeight] (with [NextGoalRanking.closestFirst]
///   every goal weighs [kNoTravelWeight]);
/// * ties break on the smallest remaining amount, then on catalogue order;
/// * the level-up goal is always a candidate (unless at the top level);
/// * already-unlocked and impossible goals are left out.
class NextGoalEngine {
  const NextGoalEngine._();

  static const kNoTravelWeight = 1.0;
  static const kTravelWeight = 0.6;

  /// Whether [a] needs a new trip to progress.
  ///
  /// Levels and UNESCO sites count as reachable without a new trip: XP comes
  /// from scanning, adding dates and sharing, and a heritage site can be one
  /// in a country the user has already been to (plan, design principle 1).
  static bool needsTravel(Achievement a) =>
      a.category != AchievementCategory.heritageSites;

  static List<NextGoal> rank({
    required List<Achievement> achievements,
    required Set<String> unlocked,
    required AchievementProgress progress,
    LevelGoalInput? level,
    NextGoalRanking ranking = NextGoalRanking.reachableFirst,
  }) {
    final travelWeight = ranking == NextGoalRanking.closestFirst
        ? kNoTravelWeight
        : kTravelWeight;
    final goals = <(NextGoal, int)>[];
    for (final (i, a) in achievements.indexed) {
      if (unlocked.contains(a.id)) continue;
      final ceiling = AchievementProgress.ceiling(a);
      if (ceiling != null && a.progressTarget > ceiling) continue;
      final remaining = progress.remaining(a);
      if (remaining <= 0) continue; // met but not yet recorded
      final travel = needsTravel(a);
      final fraction = progress.fraction(a);
      goals.add((
        NextGoal(
          id: a.id,
          kind: NextGoalKind.achievement,
          title: a.title,
          current: progress.current(a),
          target: a.progressTarget,
          progress: fraction,
          needsTravel: travel,
          score: fraction * (travel ? travelWeight : kNoTravelWeight),
          achievement: a,
        ),
        i,
      ));
    }
    if (level != null && level.xpToNextLevel > 0) {
      final f = level.progressFraction.clamp(0.0, 1.0).toDouble();
      // Express the level goal in XP: target is the XP span of the level.
      final span = f >= 1 ? level.xpToNextLevel : level.xpToNextLevel / (1 - f);
      final target = span.round();
      goals.add((
        NextGoal(
          id: 'level_${level.nextLevel}',
          kind: NextGoalKind.level,
          title: level.nextLevelLabel,
          current: target - level.xpToNextLevel,
          target: target,
          progress: f,
          needsTravel: false,
          score: f * kNoTravelWeight,
        ),
        -1,
      ));
    }
    goals.sort((a, b) {
      final byScore = b.$1.score.compareTo(a.$1.score);
      if (byScore != 0) return byScore;
      final byRemaining = _comparableRemaining(
        a.$1,
      ).compareTo(_comparableRemaining(b.$1));
      if (byRemaining != 0) return byRemaining;
      return a.$2.compareTo(b.$2);
    });
    return [for (final g in goals) g.$1];
  }

  /// Id of the wishlist goal.
  static const wishlistGoalId = 'heritage_wishlist';

  /// Title of the wishlist goal.
  static const wishlistGoalTitle = 'Visit a site from your wishlist';

  /// Adds the optional Heritage wishlist goal (M375) to an already [ranked]
  /// list without changing the order of the others: it goes right after the
  /// top goal (the first alternative), or first when [ranked] is empty.
  /// [wishlistSites] is how many sites are on the wishlist; none, no goal.
  static List<NextGoal> withWishlist(
    List<NextGoal> ranked, {
    required int wishlistSites,
  }) {
    if (wishlistSites <= 0) return ranked;
    const goal = NextGoal(
      id: wishlistGoalId,
      kind: NextGoalKind.wishlist,
      title: wishlistGoalTitle,
      current: 0,
      target: 1,
      progress: 0,
      needsTravel: true,
      score: 0,
    );
    final at = ranked.isEmpty ? 0 : 1;
    return [...ranked.take(at), goal, ...ranked.skip(at)];
  }

  // XP and badge units differ; compare the level goal by its remaining
  // fraction scaled to badge-sized steps so a tie does not always favour it.
  static double _comparableRemaining(NextGoal g) => g.kind == NextGoalKind.level
      ? (1 - g.progress) * 10
      : g.remaining.toDouble();
}
