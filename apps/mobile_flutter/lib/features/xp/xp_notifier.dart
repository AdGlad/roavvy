import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../../data/xp_repository.dart';
import 'xp_event.dart';

/// Manages XP state, level computation, and award notifications.
///
/// Callers should use `unawaited(ref.read(xpNotifierProvider.notifier).award(event))`
/// to award XP without blocking or risking caller failure (ADR Task 83).
class XpNotifier extends StateNotifier<XpState> {
  XpNotifier(this._repo) : super(XpState.zero) {
    _init();
  }

  final XpRepository _repo;

  /// Emits the amount of XP earned each time [award] is called successfully.
  final _xpEarnedController = StreamController<int>.broadcast(sync: true);
  Stream<int> get xpEarned => _xpEarnedController.stream;

  Future<void> _init() async {
    try {
      final total = await _repo.totalXp();
      if (mounted) state = xpStateFromTotal(total);
    } catch (_) {
      // XP load failure is non-fatal; start at zero.
    }
  }

  /// Awards [event] and updates state. [source] names the caller for the
  /// award log (M330).
  ///
  /// Zero-amount events are not recorded. Safe to call with `unawaited()` —
  /// never throws to the caller.
  Future<void> award(XpEvent event, {String source = 'unknown'}) async {
    if (event.amount <= 0) {
      _log(event.reason, 0, source, note: 'skipped (nothing to award)');
      return;
    }
    try {
      await _repo.award(event);
      _log(event.reason, event.amount, source);
      await _publish(event.amount);
    } catch (e) {
      // XP loss is recoverable; log and swallow.
      _log(event.reason, 0, source, note: 'failed: $e');
    }
  }

  /// Awards [reason] at most once for [key] — the key becomes the event id,
  /// so the XP table itself remembers what was already awarded (M330).
  ///
  /// Returns the XP actually awarded (0 when [key] was already used or the
  /// write failed). Never throws.
  Future<int> awardOnce({
    required String key,
    required XpReason reason,
    required String source,
    int? amount,
    DateTime? at,
  }) async {
    final xp = amount ?? xpAmountFor(reason);
    if (xp <= 0) return 0;
    try {
      final inserted = await _repo.awardIfAbsent(
        XpEvent(
          id: key,
          reason: reason,
          amount: xp,
          awardedAt: (at ?? DateTime.now()).toUtc(),
        ),
      );
      if (!inserted) {
        _log(reason, 0, source, note: 'already awarded ($key)');
        return 0;
      }
      _log(reason, xp, source, note: key);
      await _publish(xp);
      return xp;
    } catch (e) {
      _log(reason, 0, source, note: 'failed: $e');
      return 0;
    }
  }

  /// Awards [XpReason.regionCompleted] (+100) once for each region
  /// achievement (one with a `regionScope`) in [unlockedAchievementIds].
  /// Other achievement ids are ignored. Returns the total XP awarded.
  Future<int> awardRegionBonuses(
    Iterable<String> unlockedAchievementIds, {
    required String source,
  }) async {
    final ids = unlockedAchievementIds.toSet();
    var total = 0;
    for (final a in kAchievements) {
      if (a.regionScope == null || !ids.contains(a.id)) continue;
      total += await awardOnce(
        key: XpAwardKeys.regionCompleted(a.id),
        reason: XpReason.regionCompleted,
        source: '$source:${a.id}',
      );
    }
    return total;
  }

  Future<void> _publish(int amount) async {
    final total = await _repo.totalXp();
    if (mounted) {
      state = xpStateFromTotal(total);
      _xpEarnedController.add(amount);
    }
  }

  void _log(XpReason reason, int amount, String source, {String? note}) {
    debugPrint(
      '[xp] +$amount ${reason.name} source=$source'
      '${note == null ? '' : ' $note'}',
    );
  }

  @override
  void dispose() {
    _xpEarnedController.close();
    super.dispose();
  }
}
