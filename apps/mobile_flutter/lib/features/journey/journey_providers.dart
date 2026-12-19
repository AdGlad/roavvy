import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../../core/experiments/experiment_service.dart';
import '../../core/heritage_flags.dart';
import '../../core/providers.dart';
import '../heritage_passport/heritage_wishlist.dart';
import '../xp/xp_event.dart';
import 'data/journey_seen_store.dart';
import 'journey_flags.dart';
import 'model/journey_model.dart';
import 'model/trip_unit_title.dart';
import 'records_providers.dart';

/// Local store of trip / achievement ids already shown on Journey.
final journeySeenStoreProvider = Provider<JourneySeenStore>(
  (_) => JourneySeenStore(),
);

/// Unlock rows with their dates (`AchievementRepository.loadAllRows`).
final journeyUnlockRowsProvider = FutureProvider<List<JourneyUnlock>>((
  ref,
) async {
  final rows = await ref.watch(achievementRepositoryProvider).loadAllRows();
  return [
    for (final r in rows)
      JourneyUnlock(r.achievementId, unlockedAt: r.unlockedAt),
  ];
});

/// Ids already seen on Journey. Seeds everything as seen on first run.
///
/// Read-only here: nothing calls `markViewed` yet (the reveal milestone owns
/// that), so new trips accumulate as "new" until then.
final journeySeenIdsProvider = FutureProvider<Set<String>>((ref) async {
  final trips = await ref.watch(tripListProvider.future);
  final unlocked = await ref.watch(unlockedAchievementIdsProvider.future);
  return ref
      .watch(journeySeenStoreProvider)
      .loadSeen(currentIds: {for (final t in trips) t.id, ...unlocked});
});

/// Ranked next goals for the Journey next node (M326). Empty until the inputs
/// load; every input is optional so a failing one never blocks the path.
final journeyGoalsProvider = Provider<List<NextGoal>>((ref) {
  final visits = ref.watch(effectiveVisitsProvider).valueOrNull;
  final trips = ref.watch(tripListProvider).valueOrNull;
  final unlocked = ref.watch(unlockedAchievementIdsProvider).valueOrNull;
  final heritage = ref.watch(visitedHeritageProvider).valueOrNull;
  if (visits == null || trips == null || unlocked == null) return const [];
  final year = DateTime.now().year;
  final byCategory = <String, int>{};
  for (final s in heritage ?? const <VisitedHeritageSite>[]) {
    byCategory.update(s.category, (n) => n + 1, ifAbsent: () => 1);
  }
  final progress = AchievementProgress.fromCountryCodes(
    visits.map((v) => v.countryCode),
    tripCount: trips.length,
    thisYearCount: visits.where((v) => v.firstSeen?.year == year).length,
    heritageCount: heritage?.length ?? 0,
    heritageByCategory: byCategory,
  );
  final xp = _readXp(ref);
  final ranked = NextGoalEngine.rank(
    // M343 `exp_next_goal_ranking`; reachable-first by default.
    ranking: ref.watch(experimentAssignmentsProvider).nextGoalRanking,
    achievements: kAchievements,
    unlocked: unlocked,
    progress: progress,
    level:
        LevelTable.next(xp.level) != null
            ? LevelGoalInput(
              nextLevel: xp.level + 1,
              nextLevelLabel: LevelTable.next(xp.level)!.name,
              xpToNextLevel: xp.xpToNextLevel,
              progressFraction: xp.progressFraction,
            )
            : null,
  );
  // M375 (heritage_v2): "Visit a site from your wishlist" as an option,
  // after the top goal; the others keep their order.
  if (!ref.watch(heritageV2Provider)) return ranked;
  final wishlist = ref.watch(heritageWishlistProvider).valueOrNull;
  return NextGoalEngine.withWishlist(
    ranked,
    wishlistSites: wishlist?.length ?? 0,
  );
});

/// The Journey path (M325, ADR-197).
///
/// Loading / error follow [tripListProvider] exactly, as the screen did before
/// M325. Every other input is optional: until it loads (or if it fails) the
/// model is built without it, so the path renders exactly as it used to.
final journeyModelProvider = Provider<AsyncValue<JourneyModel>>((ref) {
  final tripsAsync = ref.watch(tripListProvider);
  final unlockedIds = ref.watch(unlockedAchievementIdsProvider).valueOrNull;
  final rows = ref.watch(journeyUnlockRowsProvider).valueOrNull;
  final heritage = ref.watch(visitedHeritageProvider).valueOrNull;
  final seen = ref.watch(journeySeenIdsProvider).valueOrNull;
  final xp = _readXp(ref);
  final phase1 = ref.watch(journeyFlagsProvider).phase1;
  final goals = phase1 ? ref.watch(journeyGoalsProvider) : null;
  // Phase 2 (M334): multi-country trip units with generated titles.
  final phase2 = phase1 && ref.watch(journeyFlagsProvider).phase2;
  final unitGap = phase2 ? ref.watch(journeyTripUnitGapDaysProvider) : null;
  // Phase 2 (M335): records and surprise badges on the path.
  final records =
      phase2 ? ref.watch(personalRecordsProvider).valueOrNull : null;
  final surprises =
      phase2 ? ref.watch(surpriseBadgesProvider).valueOrNull : null;

  return tripsAsync.whenData((trips) {
    // Placement uses the id set (as before); rows only add dates.
    final dates = {
      for (final r in rows ?? const <JourneyUnlock>[])
        r.achievementId: r.unlockedAt,
    };
    final unlocks = [
      for (final id in unlockedIds ?? const <String>{})
        JourneyUnlock(id, unlockedAt: dates[id]),
    ];
    return JourneyModel.build(
      trips: trips,
      unlocks: unlocks,
      xp: xp,
      heritageSiteCount: heritage?.length ?? 0,
      seenIds: seen,
      goals: goals,
      allAchievements: phase1,
      tripUnitGapDays: unitGap,
      unitTitle: phase2 ? TripUnitTitler().call : null,
      records: records,
      surprises: surprises,
      heritageVisits: [
        for (final h in heritage ?? const <VisitedHeritageSite>[])
          JourneyHeritageVisit(firstSeen: h.firstSeen, category: h.category),
      ],
    );
  });
});

JourneyXp _readXp(Ref ref) {
  XpState s;
  try {
    s = ref.watch(xpNotifierProvider);
  } catch (_) {
    // No user database (widget tests, dev entrypoints): the path does not
    // depend on XP yet.
    return JourneyXp.zero;
  }
  return JourneyXp(
    totalXp: s.totalXp,
    level: s.level,
    levelLabel: s.levelLabel,
    progressFraction: s.progressFraction,
    xpToNextLevel: s.xpToNextLevel,
  );
}
