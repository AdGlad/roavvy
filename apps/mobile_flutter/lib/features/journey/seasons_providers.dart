import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../../core/providers.dart';
import 'data/season_goal_store.dart';

/// Region visits used for "first-time region" seasons (M340). A separate
/// provider so tests and lightweight entrypoints can override it; any load
/// failure falls back to countries only.
final seasonRegionVisitsProvider = FutureProvider<List<RegionVisit>>((
  ref,
) async {
  try {
    return await ref.watch(regionRepositoryProvider).loadAll();
  } catch (_) {
    return const <RegionVisit>[];
  }
});

/// Travel seasons (M340, ADR-197): per year whether a new country or region
/// was visited, "N of the last 5 years", current and best run. Computed by
/// the pure [TravelSeasonsEngine] from [tripListProvider].
///
/// Read by the Journey year bands (M340 UI); the profile is still to come.
final travelSeasonsProvider = FutureProvider<TravelSeasons>((ref) async {
  final trips = await ref.watch(tripListProvider.future);
  final regions = await ref.watch(seasonRegionVisitsProvider.future);
  return TravelSeasonsEngine.compute(trips, regionVisits: regions);
});

final seasonGoalStoreProvider = Provider<SeasonGoalStore>(
  (_) => SeasonGoalStore(),
);

/// The user's optional seasonal goal, or null. Invalidate after
/// [SeasonGoalStore.setGoal] / [SeasonGoalStore.clearGoal].
final seasonGoalProvider = FutureProvider<SeasonGoal?>(
  (ref) => ref.watch(seasonGoalStoreProvider).loadGoal(),
);

/// Progress towards [seasonGoalProvider], or null when no goal is set.
final seasonGoalProgressProvider = FutureProvider<SeasonGoalProgress?>((
  ref,
) async {
  final goal = await ref.watch(seasonGoalProvider.future);
  if (goal == null) return null;
  final seasons = await ref.watch(travelSeasonsProvider.future);
  return SeasonGoalProgress.of(goal, seasons);
});

/// True when the user has hidden travel seasons. Invalidate after
/// [SeasonGoalStore.setSeasonsHidden].
final seasonsHiddenProvider = FutureProvider<bool>(
  (ref) => ref.watch(seasonGoalStoreProvider).seasonsHidden(),
);

/// Whether the seasonal goal's arc shows on the Journey next node (M340).
/// Invalidate after [SeasonGoalStore.setShowGoalArc].
final seasonGoalArcProvider = FutureProvider<bool>(
  (ref) => ref.watch(seasonGoalStoreProvider).showGoalArc(),
);
