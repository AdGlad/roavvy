import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../../core/providers.dart';
import '../../core/ux_v3_flags.dart';
import '../../data/level_up_repository.dart';
import '../celebration/celebration_event.dart';
import '../celebration/celebration_moment_view.dart';
import '../celebration/celebration_queue.dart';
import 'xp_notifier.dart';

/// Central level-up check (M362, ADR-199 decision 2).
///
/// Runs after every XP award (share, quests, side quests, recap share,
/// manual add), not only after a scan. A level not yet celebrated is marked
/// shown in the same [LevelUpRepository] the scan flow uses, so a level is
/// celebrated exactly once whichever path sees it first.
///
/// Awards made inside the scan flow ([isScanOwned]) are left to the scan
/// summary, which checks the level itself and plays it with the scan's other
/// moments; a level those awards leave uncelebrated is picked up by the next
/// non-scan award.
class LevelUpCelebrator {
  LevelUpCelebrator({
    required LevelUpRepository repo,
    required CelebrationQueue queue,
  }) : _repo = repo,
       _queue = queue;

  final LevelUpRepository _repo;
  final CelebrationQueue _queue;
  Future<void> _last = Future.value();

  /// Awards the scan flow celebrates itself: the scan's XP (`scan…`) and the
  /// records / surprise badges collected on the scan result
  /// (`celebration:…`).
  static bool isScanOwned(String source) =>
      source.startsWith('scan') || source.startsWith('celebration:');

  /// Checks [award] against the shown level. Returns the level-up event that
  /// needs playing now, or null when there is nothing to celebrate, the
  /// scan owns it, or it was added to events already pending in the queue
  /// (a Journey reveal about to play), which then play it with the rest.
  ///
  /// Checks are serialised, so two awards landing together cannot both
  /// claim the same level.
  Future<CelebrationEvent?> check(
    XpAwarded award, {
    required int currentLevel,
  }) {
    final result = _last.then((_) => _check(award, currentLevel));
    _last = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<CelebrationEvent?> _check(XpAwarded award, int currentLevel) async {
    if (isScanOwned(award.source)) return null;
    final shown = await _repo.getLastShownLevel();
    if (currentLevel <= shown) return null;
    await _repo.markShown(currentLevel);
    final def = LevelTable.forLevel(currentLevel);
    final event = CelebrationEvent.levelUp(
      level: def.level,
      levelLabel: def.name,
    );
    if (_queue.pending.isNotEmpty) {
      _queue.add([event]);
      return null;
    }
    return event;
  }
}

final levelUpCelebratorProvider = Provider<LevelUpCelebrator>(
  (ref) => LevelUpCelebrator(
    repo: ref.read(levelUpRepositoryProvider),
    queue: ref.read(celebrationQueueProvider),
  ),
);

/// Invisible widget in the app shell that runs [LevelUpCelebrator] after
/// every XP award and plays the level-up through the [CelebrationQueue]
/// (so Celebrations Full / Calm / Off and the tier rules apply). Does
/// nothing with `ux_v3_progress` off.
class LevelUpCelebrationHost extends ConsumerStatefulWidget {
  const LevelUpCelebrationHost({super.key});

  @override
  ConsumerState<LevelUpCelebrationHost> createState() =>
      _LevelUpCelebrationHostState();
}

class _LevelUpCelebrationHostState
    extends ConsumerState<LevelUpCelebrationHost> {
  StreamSubscription<XpAwarded>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = ref.read(xpNotifierProvider.notifier).awards.listen(_onAward);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _onAward(XpAwarded award) async {
    if (!mounted || !ref.read(uxV3FlagsProvider).progress) return;
    final event = await ref
        .read(levelUpCelebratorProvider)
        .check(award, currentLevel: award.levelAfter);
    if (event == null || !mounted) return;
    final queue = ref.read(celebrationQueueProvider);
    final sequence = queue.plan([event]);
    if (!sequence.hasCelebrations) return;
    await queue.play(sequence, _LevelUpPresenter(context));
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// Plays a level-up outside the scan flow: the full-screen moment, or a
/// short snack bar when the tier rules make it a beat.
class _LevelUpPresenter implements CelebrationPresenter {
  _LevelUpPresenter(this._context);

  final BuildContext _context;

  @override
  Future<void> showBeats(List<CelebrationBeat> beats) async {
    if (!_context.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(_context);
    for (final b in beats) {
      final level = b.event.level;
      if (level == null) continue;
      final def = LevelTable.forLevel(level);
      messenger?.showSnackBar(
        SnackBar(
          key: const Key('level_up_beat'),
          content: Text('${def.emoji}  Level ${def.level} · ${def.name}'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Future<MomentOutcome> showMoment(
    CelebrationMoment moment, {
    bool still = false,
  }) async {
    if (!_context.mounted) return MomentOutcome.skipAll;
    return showCelebrationMoment(_context, moment, still: still);
  }

  @override
  Future<MomentOutcome> showSummary(List<CelebrationMoment> moments) async {
    if (!_context.mounted) return MomentOutcome.skipAll;
    return showCelebrationSummary(_context, moments);
  }

  @override
  Future<void> showCommerce() async {}
}
