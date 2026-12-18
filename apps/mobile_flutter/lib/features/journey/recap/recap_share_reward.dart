// Share to unlock (M350, ADR-198 rule 7, ADR-197 rule 5): the first share of
// a year's recap unlocks the hidden "{year} in Travel" badge and +30 XP.
//
// The XP table is the record: the award's id is the deterministic key
// `recap:shared:{year}`, so sharing twice, restarting mid-share or replaying
// an offline share awards once. The badge is read back from the same rows,
// so badge and XP can never disagree.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../../../core/providers.dart'
    show xpNotifierProvider, xpRepositoryProvider;
import '../../xp/xp_event.dart';

/// What a recap share unlocked: the year's badge and the XP it earned.
class RecapShareUnlock {
  const RecapShareUnlock({required this.badge, required this.xp});

  final Achievement badge;
  final int xp;
}

/// Claims the share reward for a recap year.
class RecapShareReward {
  RecapShareReward(this._ref);

  final Ref _ref;

  /// Awards [XpReason.recapShared] for [year] once. Returns the unlock the
  /// first time, null on every later share (or when the write failed).
  /// Never throws.
  Future<RecapShareUnlock?> claim(int year, {DateTime? at}) async {
    try {
      final xp = await _ref
          .read(xpNotifierProvider.notifier)
          .awardOnce(
            key: XpAwardKeys.recapShared(year),
            reason: XpReason.recapShared,
            source: 'recap_share',
            at: at,
          );
      _ref.invalidate(recapSharedYearsProvider);
      if (xp <= 0) return null;
      return RecapShareUnlock(badge: yearInTravelBadge(year), xp: xp);
    } catch (_) {
      // No XP store (tests, dev entrypoints): nothing to unlock.
      return null;
    }
  }
}

final recapShareRewardProvider = Provider<RecapShareReward>(
  RecapShareReward.new,
);

/// Recap years already shared → when first shared, from the XP table.
final recapSharedYearsProvider = FutureProvider<Map<int, DateTime>>((
  ref,
) async {
  final events = await ref.watch(xpRepositoryProvider).loadAll();
  final out = <int, DateTime>{};
  for (final e in events) {
    if (e.reason != XpReason.recapShared) continue;
    final year = XpAwardKeys.yearOfRecapShared(e.id);
    if (year != null) out.putIfAbsent(year, () => e.awardedAt);
  }
  return out;
});

/// The "{year} in Travel" badges earned so far, keyed by badge id.
final recapShareBadgesProvider = FutureProvider<Map<String, SurpriseUnlock>>((
  ref,
) async {
  final years = await ref.watch(recapSharedYearsProvider.future);
  return SurpriseBadgeEngine.recapShareUnlocks(years);
});
