import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/providers.dart';
import '../../core/ux_v3_flags.dart';
import '../celebration/rewards_seen_store.dart';
import '../heritage_passport/passport_providers.dart'
    show heritageRegionBadgesProvider;
import '../journey/recap/recap_share_reward.dart';
import '../journey/records_providers.dart';
import '../play/daily_quests.dart' show questMonthBadgesProvider;
import '../scan/scan_session.dart';
import 'badges_model.dart';
import 'badges_screen.dart';

/// Opens the Badges screen (M363, ADR-199), optionally with [focusId]'s
/// detail sheet open on top. The one entry point for You (M365), Journey
/// milestone and record taps, celebration moments, achievement notification
/// deep links and the Stats gallery "See all".
Future<void> openBadges(BuildContext context, {String? focusId}) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        settings: const RouteSettings(name: BadgesScreen.routeName),
        builder: (_) => BadgesScreen(focusId: focusId),
      ),
    );

/// Everything on the Badges screen, from local data.
final badgesModelProvider = FutureProvider<BadgesModel>((ref) async {
  // Watching the id set refreshes the screen whenever a scan or an edit
  // invalidates it; the rows add the unlock dates.
  await ref.watch(unlockedAchievementIdsProvider.future);
  final rows = await ref.read(achievementRepositoryProvider).loadAllRows();
  final visits = await ref.watch(effectiveVisitsProvider.future);
  final trips = await ref.watch(tripListProvider.future);
  final heritage = await ref.watch(visitedHeritageProvider.future);
  final records = await _orEmpty(ref.watch(personalRecordsProvider.future));
  final surprises = {
    ...await _orEmpty(ref.watch(surpriseBadgesProvider.future)),
    ...await _orEmpty(ref.watch(recapShareBadgesProvider.future)),
    // M360: monthly quest badges (10 quest days in a month).
    ...await _orEmpty(ref.watch(questMonthBadgesProvider.future)),
    // M375 (heritage_v2): Heritage Passport region badges.
    ...await _orEmpty(ref.watch(heritageRegionBadgesProvider.future)),
  };
  final year = DateTime.now().year;
  final byCategory = <String, int>{};
  for (final s in heritage) {
    byCategory.update(s.category, (n) => n + 1, ifAbsent: () => 1);
  }
  return BadgesModel.build(
    unlockedAt: {for (final r in rows) r.achievementId: r.unlockedAt},
    progress: AchievementProgress.fromCountryCodes(
      visits.map((v) => v.countryCode),
      tripCount: trips.length,
      thisYearCount: visits.where((v) => v.firstSeen?.year == year).length,
      heritageCount: heritage.length,
      heritageByCategory: byCategory,
    ),
    records: records,
    surprises: surprises,
  );
});

Future<Map<String, V>> _orEmpty<V>(Future<Map<String, V>> f) async {
  try {
    return await f;
  } catch (_) {
    return const {};
  }
}

// ── New-badge dot ─────────────────────────────────────────────────────────────

/// Badges already seen on the Badges screen, by [BadgeEntry.seenKey].
///
/// **First load seeds everything as seen**, so existing users do not get a
/// shelf full of dots. Local only (opaque ids).
class BadgeSeenStore {
  BadgeSeenStore({Future<SharedPreferences> Function()? prefs})
    : _prefs = prefs ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _prefs;

  static const kSeenKey = 'badges_seen_v1';
  static const kSeededKey = 'badges_seen_seeded_v1';

  /// The seen keys. On first run, saves [currentKeys] as seen and returns
  /// them.
  Future<Set<String>> loadSeen({required Set<String> currentKeys}) async {
    final p = await _prefs();
    if (p.getBool(kSeededKey) != true) {
      await p.setStringList(kSeenKey, currentKeys.toList()..sort());
      await p.setBool(kSeededKey, true);
      return {...currentKeys};
    }
    return {...?p.getStringList(kSeenKey)};
  }

  Future<void> markSeen(Iterable<String> keys) async {
    final p = await _prefs();
    final all = {...?p.getStringList(kSeenKey), ...keys}.toList()..sort();
    await p.setStringList(kSeenKey, all);
    await p.setBool(kSeededKey, true);
  }
}

final badgeSeenStoreProvider = Provider<BadgeSeenStore>(
  (_) => BadgeSeenStore(),
);

/// Earned badges not yet seen on the Badges screen.
final unseenBadgeKeysProvider = FutureProvider<Set<String>>((ref) async {
  final model = await ref.watch(badgesModelProvider.future);
  final keys = model.earnedSeenKeys;
  final seen = await ref
      .read(badgeSeenStoreProvider)
      .loadSeen(currentKeys: keys);
  return keys.difference(seen);
});

/// True while an earned badge has not been seen: the You tab dot (M365).
/// Always false with `ux_v3_progress` off.
final hasUnseenBadgesProvider = Provider<bool>((ref) {
  if (!ref.watch(uxV3FlagsProvider).progress) return false;
  return ref.watch(unseenBadgeKeysProvider).valueOrNull?.isNotEmpty ?? false;
});

/// Marks [keys] seen and refreshes the dot.
Future<void> markBadgesSeen(WidgetRef ref, Iterable<String> keys) async {
  await ref.read(badgeSeenStoreProvider).markSeen(keys);
  ref.invalidate(unseenBadgeKeysProvider);
}

// ── Record / surprise XP outside a scan ──────────────────────────────────────

/// Awards record (+40) and surprise badge (+60) XP for ones earned outside a
/// scan (a manual add, a trip edit, a recap share), once each (M363, M335
/// rules). The scan flow keeps awarding its own through the celebration
/// queue; both use the same XP keys ([recordXpKey], [surpriseXpKey]), so
/// nothing is awarded twice.
///
/// Runs only with `ux_v3_progress` on, never while a scan is running (that
/// scan celebrates them), and never before a scan has seeded the rewards
/// store (the first scan's history stays silent). The awards use the
/// `badges` source, so [LevelUpCelebrator] plays any level-up they cause.
class BadgeRewardsSync {
  BadgeRewardsSync(this._ref);

  final Ref _ref;
  Future<JourneyRewardsDiff>? _running;

  Future<JourneyRewardsDiff> run() =>
      _running ??= _run().whenComplete(() => _running = null);

  Future<JourneyRewardsDiff> _run() async {
    if (!_ref.read(uxV3FlagsProvider).progress) {
      return const JourneyRewardsDiff();
    }
    if (_ref.read(scanSessionProvider).active) {
      return const JourneyRewardsDiff();
    }
    try {
      return await _ref
          .read(rewardsCollectorProvider)
          .collect(source: 'badges', seed: false);
    } catch (e) {
      debugPrint('[badges] rewards sync failed: $e');
      return const JourneyRewardsDiff();
    }
  }
}

final badgeRewardsSyncProvider = Provider<BadgeRewardsSync>(
  BadgeRewardsSync.new,
);
