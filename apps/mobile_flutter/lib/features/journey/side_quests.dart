import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/providers.dart';
import '../xp/xp_event.dart';
import '../xp/xp_notifier.dart';

/// Local store for the side quests beside the Journey next node (M336):
/// the World Leap best score and which runs were already rewarded.
class SideQuestStore {
  SideQuestStore({Future<SharedPreferences> Function()? prefs})
    : _prefs = prefs ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _prefs;

  static const kWorldLeapBestKey = 'world_leap_best_score_v1';
  static const kRewardedRunsKey = 'world_leap_rewarded_runs_v1';

  /// This week's best as `"<monday YYYY-MM-DD>|<score>"` (M360 Play hub).
  static const kWorldLeapWeekBestKey = 'world_leap_week_best_v1';

  /// Most recent rewarded run ids kept (a day has at most a handful).
  static const _keepRuns = 20;

  Future<int?> worldLeapBest() async =>
      (await _prefs()).getInt(kWorldLeapBestKey);

  /// Local Monday of [now]'s week, `YYYY-MM-DD`.
  static String weekOf(DateTime now) {
    final d = DateTime(now.year, now.month, now.day - (now.weekday - 1));
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  /// The best score of runs finished this local week (Monday start), or
  /// null before the first run this week (M360).
  Future<int?> worldLeapWeekBest({DateTime? now}) async {
    final raw = (await _prefs()).getString(kWorldLeapWeekBestKey);
    if (raw == null) return null;
    final parts = raw.split('|');
    if (parts.length != 2 || parts[0] != weekOf(now ?? DateTime.now())) {
      return null;
    }
    return int.tryParse(parts[1]);
  }

  /// Records a finished run: keeps the best score and returns true the first
  /// time [runId] is seen (so a cached run reopened later earns nothing).
  Future<bool> recordWorldLeapRun({
    required String runId,
    required int score,
    DateTime? now,
  }) async {
    final p = await _prefs();
    final best = p.getInt(kWorldLeapBestKey);
    if (best == null || score > best) await p.setInt(kWorldLeapBestKey, score);
    final weekBest = await worldLeapWeekBest(now: now);
    if (weekBest == null || score > weekBest) {
      await p.setString(
        kWorldLeapWeekBestKey,
        '${weekOf(now ?? DateTime.now())}|$score',
      );
    }
    final runs = p.getStringList(kRewardedRunsKey) ?? const <String>[];
    if (runs.contains(runId)) return false;
    final next = [...runs, runId];
    await p.setStringList(
      kRewardedRunsKey,
      next.length > _keepRuns ? next.sublist(next.length - _keepRuns) : next,
    );
    return true;
  }
}

final sideQuestStoreProvider = Provider<SideQuestStore>(
  (_) => SideQuestStore(),
);

/// The World Leap best score, or null before the first finished run.
final worldLeapBestProvider = FutureProvider<int?>(
  (ref) => ref.watch(sideQuestStoreProvider).worldLeapBest(),
);

/// The best World Leap score this week, or null (M360 Play hub).
final worldLeapWeekBestProvider = FutureProvider.autoDispose<int?>(
  (ref) => ref.watch(sideQuestStoreProvider).worldLeapWeekBest(),
);

/// A World Leap run ended (M336): keep the best score, and the first time a
/// run is seen award [XpReason.sideQuest] (+10) within its daily cap of 30.
/// Returns the XP awarded. Never throws.
Future<int> rewardWorldLeapRun(
  ProviderContainer container, {
  required String runId,
  required int score,
}) async {
  try {
    final store = container.read(sideQuestStoreProvider);
    final first = await store.recordWorldLeapRun(runId: runId, score: score);
    container.invalidate(worldLeapBestProvider);
    container.invalidate(worldLeapWeekBestProvider);
    if (!first) return 0;
    return await container
        .read(xpNotifierProvider.notifier)
        .awardCapped(reason: XpReason.sideQuest, source: 'world_leap');
  } catch (_) {
    return 0;
  }
}
