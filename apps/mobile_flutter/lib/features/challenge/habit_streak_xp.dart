import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../xp/xp_event.dart';
import '../xp/xp_notifier.dart';

/// Remembers which local days already earned the played-day XP (M359), so
/// replaying or re-recording a day never awards twice.
class HeritagePlayXpStore {
  HeritagePlayXpStore({Future<SharedPreferences> Function()? prefs})
    : _prefs = prefs ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _prefs;

  static const kRewardedDaysKey = 'heritage_played_xp_days_v1';

  /// Most recent rewarded days kept (only today matters).
  static const _keepDays = 14;

  /// Marks [date] (`YYYY-MM-DD`, local) and returns true the first time.
  Future<bool> markRewarded(String date) async {
    final p = await _prefs();
    final days = p.getStringList(kRewardedDaysKey) ?? const <String>[];
    if (days.contains(date)) return false;
    final next = [...days, date];
    await p.setStringList(
      kRewardedDaysKey,
      next.length > _keepDays ? next.sublist(next.length - _keepDays) : next,
    );
    return true;
  }
}

final heritagePlayXpStoreProvider = Provider<HeritagePlayXpStore>(
  (_) => HeritagePlayXpStore(),
);

/// A Daily Challenge day was played, solved or not (M359, ADR-199 rule 3):
/// +10 XP as [XpReason.sideQuest], inside the shared 30/day side-quest cap,
/// at most once per local [date]. Returns the XP awarded. Never throws.
Future<int> rewardHeritagePlayDay({
  required HeritagePlayXpStore store,
  required XpNotifier xp,
  required String date,
  DateTime? at,
}) async {
  try {
    if (!await store.markRewarded(date)) return 0;
    return await xp.awardCapped(
      reason: XpReason.sideQuest,
      source: 'heritage_challenge',
      at: at,
    );
  } catch (_) {
    return 0;
  }
}
