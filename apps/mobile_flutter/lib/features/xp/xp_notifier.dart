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

  /// Every successful award with its source and the level before and after
  /// (M362). The level-up check ([LevelUpCelebrator]) listens here, so a
  /// level reached from any award (share, quest, side quest) is noticed.
  final _awardsController = StreamController<XpAwarded>.broadcast(sync: true);
  Stream<XpAwarded> get awards => _awardsController.stream;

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
    // Daily-capped reasons (side quests, M336) always go through the cap.
    if (kXpDailyCaps.containsKey(event.reason)) {
      await awardCapped(
        reason: event.reason,
        source: source,
        at: event.awardedAt.toLocal(),
      );
      return;
    }
    if (event.amount <= 0) {
      _log(event.reason, 0, source, note: 'skipped (nothing to award)');
      return;
    }
    try {
      await _repo.award(event);
      _log(event.reason, event.amount, source);
      await _publish(event.amount, source);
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
      await _publish(xp, source);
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

  Future<void> _publish(int amount, String source) async {
    final total = await _repo.totalXp();
    if (mounted) {
      final before = state.level;
      state = xpStateFromTotal(total);
      _xpEarnedController.add(amount);
      _awardsController.add(
        XpAwarded(
          amount: amount,
          source: source,
          levelBefore: before,
          levelAfter: state.level,
        ),
      );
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
    _awardsController.close();
    super.dispose();
  }
}

/// One successful XP award (M362).
class XpAwarded {
  const XpAwarded({
    required this.amount,
    required this.source,
    required this.levelBefore,
    required this.levelAfter,
  });

  final int amount;

  /// The caller's source tag, e.g. `journey:shareCard` or `scan:JP`.
  final String source;
  final int levelBefore;
  final int levelAfter;

  bool get leveledUp => levelAfter > levelBefore;
}

/// Daily-capped awards (M336). An extension, so test doubles implementing
/// [XpNotifier] get it for free through their [XpNotifier.awardOnce].
extension XpDailyCap on XpNotifier {
  /// Awards [reason] within its per-day cap ([kXpDailyCaps], M336): the day
  /// has `cap ~/ amount` slots, each an [awardOnce] key, so the XP table
  /// itself enforces the cap (restarts and double taps cannot exceed it).
  /// Uncapped reasons are awarded once per call. Returns the XP awarded
  /// (0 once today's cap is reached). Never throws.
  Future<int> awardCapped({
    required XpReason reason,
    required String source,
    DateTime? at,
  }) async {
    final amount = xpAmountFor(reason);
    if (amount <= 0) return 0;
    final when = at ?? DateTime.now();
    final cap = kXpDailyCaps[reason];
    if (cap == null) {
      return awardOnce(
        key: '${reason.name}:${when.microsecondsSinceEpoch}',
        reason: reason,
        source: source,
        at: when,
      );
    }
    final slots = cap ~/ amount;
    for (var i = 0; i < slots; i++) {
      final got = await awardOnce(
        key: XpAwardKeys.dailySlot(reason, when, i),
        reason: reason,
        source: source,
        at: when,
      );
      if (got > 0) return got;
    }
    debugPrint('[xp] +0 ${reason.name} source=$source daily cap reached');
    return 0;
  }
}
