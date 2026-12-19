import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../../core/providers.dart';
import '../celebration/celebration_queue.dart';
import '../celebration/rewards_seen_store.dart';
import '../celebration/scan_celebration_events.dart';
import '../journey/journey_reveal.dart';
import '../map/country_visual_state.dart';
import 'milestone_card_sheet.dart';

// M358 (`ux_v3_first_run`): "See it on your Journey" straight from the scan
// result panel. Same M332 path as ScanSummaryScreen._seeOnJourney (queue the
// scan's events with one beat per new country, then post a
// [JourneyRevealRequest] that the shell turns into a switch to Journey), but
// without the summary screen in between.
//
// TODO(M362+): ScanSummaryScreen keeps its own copy of the event building;
// fold it into this once the level ladder work there has landed.

/// What a finished scan hands the Journey reveal.
@immutable
class ScanRevealData {
  const ScanRevealData({
    required this.allCodes,
    this.newCodes = const [],
    this.newTripIds = const [],
    this.newAchievementIds = const [],
    this.isFirstImport = false,
  });

  /// Every visited country after the scan.
  final List<String> allCodes;
  final List<String> newCodes;
  final List<String> newTripIds;
  final List<String> newAchievementIds;
  final bool isFirstImport;
}

/// Queues the scan's celebrations and asks the shell to open Journey, which
/// drops the new nodes in and plays the moments. Uses [container] so it can
/// outlive the scan runner that started it.
Future<void> launchScanJourneyReveal(
  ProviderContainer container,
  ScanRevealData data,
) async {
  if (data.newCodes.isNotEmpty) {
    await container
        .read(recentDiscoveriesProvider.notifier)
        .addAll(data.newCodes);
  }

  // Level-up: the same "shown once" store as the summary's sheet.
  ({int level, String label})? levelUp;
  try {
    final xp = container.read(xpNotifierProvider);
    final levelUpRepo = container.read(levelUpRepositoryProvider);
    if (xp.level > await levelUpRepo.getLastShownLevel()) {
      await levelUpRepo.markShown(xp.level);
      levelUp = (level: xp.level, label: xp.levelLabel);
    }
  } catch (e) {
    debugPrint('[scan-reveal] level-up check failed: $e');
  }

  // The queue owns count milestones; record the legacy card's thresholds as
  // shown so turning the flag off never replays them.
  try {
    final milestoneRepo = container.read(milestoneRepositoryProvider);
    final shown = {...await milestoneRepo.getShownThresholds()};
    for (
      var t = pendingMilestoneThreshold(data.allCodes.length, shown);
      t != null;
      t = pendingMilestoneThreshold(data.allCodes.length, shown)
    ) {
      await milestoneRepo.markShown(t);
      shown.add(t);
    }
  } catch (e) {
    debugPrint('[scan-reveal] milestones unavailable: $e');
  }

  var rewards = const JourneyRewardsDiff();
  try {
    rewards = await container.read(rewardsCollectorProvider).collect();
  } catch (e) {
    debugPrint('[scan-reveal] rewards unavailable: $e');
  }

  final events = buildScanCelebrationEvents(
    previousCodes: data.allCodes,
    newCodes: data.newCodes,
    newTripIds: data.newTripIds,
    newAchievementIds: data.newAchievementIds,
    levelUp: levelUp,
    rewards: rewards,
    perCountryBeats: true,
  );
  container.read(celebrationQueueProvider).add(events);
  container.read(journeyRevealProvider.notifier).state = JourneyRevealRequest(
    tripIds: data.newTripIds,
    achievementIds: data.newAchievementIds,
    newCodes: data.newCodes,
    offerCommerce: data.newCodes.isNotEmpty,
    isFirstImport: data.isFirstImport,
  );
}
