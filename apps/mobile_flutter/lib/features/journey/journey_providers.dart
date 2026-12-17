import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../xp/xp_event.dart';
import 'data/journey_seen_store.dart';
import 'model/journey_model.dart';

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
