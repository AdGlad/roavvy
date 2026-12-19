import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../xp/xp_event.dart';
import '../xp/xp_notifier.dart';

/// Remembers which local days already earned the played-day XP (M359), so
/// replaying or re-recording a day never awards twice.
class HeritagePlayXpStore {
  HeritagePlayXpStore({
    Future<SharedPreferences> Function()? prefs,
    this.key = kRewardedDaysKey,
    this.keepDays = 14,
  }) : _prefs = prefs ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _prefs;

  static const kRewardedDaysKey = 'heritage_played_xp_days_v1';

  /// M377: practice days rewarded (a separate list, so practice never pushes
  /// today's daily out of [kRewardedDaysKey]).
  static const kPracticeRewardedDaysKey = 'heritage_practice_xp_days_v1';

  /// The preferences key holding the rewarded days.
  final String key;

  /// Most recent rewarded days kept (for the daily only today matters).
  final int keepDays;

  /// Marks [date] (`YYYY-MM-DD`, local) and returns true the first time.
  Future<bool> markRewarded(String date) async {
    final p = await _prefs();
    final days = p.getStringList(key) ?? const <String>[];
    if (days.contains(date)) return false;
    final next = [...days, date];
    await p.setStringList(
      key,
      next.length > keepDays ? next.sublist(next.length - keepDays) : next,
    );
    return true;
  }
}

final heritagePlayXpStoreProvider = Provider<HeritagePlayXpStore>(
  (_) => HeritagePlayXpStore(),
);

/// M377: remembers which practice days already earned XP.
final heritagePracticeXpStoreProvider = Provider<HeritagePlayXpStore>(
  (_) => HeritagePlayXpStore(
    key: HeritagePlayXpStore.kPracticeRewardedDaysKey,
    keepDays: 400,
  ),
);

/// A Daily Challenge day was played, solved or not (M359, ADR-199 rule 3):
/// +10 XP as [XpReason.sideQuest], inside the shared 30/day side-quest cap,
/// at most once per local [date]. Returns the XP awarded. Never throws.
Future<int> rewardHeritagePlayDay({
  required HeritagePlayXpStore store,
  required XpNotifier xp,
  required String date,
  DateTime? at,
  String source = 'heritage_challenge',
}) async {
  try {
    if (!await store.markRewarded(date)) return 0;
    return await xp.awardCapped(
      reason: XpReason.sideQuest,
      source: source,
      at: at,
    );
  } catch (_) {
    return 0;
  }
}
