import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../../core/country_names.dart';
import '../../core/providers.dart';
import '../../data/visit_repository.dart';
import '../celebration/celebration_event.dart';
import '../celebration/celebration_moment_view.dart';
import '../celebration/celebration_queue.dart';
import 'level_up_celebrator.dart';
import 'xp_event.dart';
import 'xp_notifier.dart';

/// New-country XP for a country added by hand (M364, R13), following the
/// M330 fair-XP rules:
///
/// - Once per country: the award key is [XpAwardKeys.newCountry], so
///   removing and re-adding a country never pays twice.
/// - A country a scan already found (it has a photo-inferred visit) was
///   paid by that scan, so adding it back by hand pays nothing.
/// - A later scan never pays for it again: the scan only pays for countries
///   that were not on the map before it, and a hand-added country is.
class ManualAddReward {
  ManualAddReward({required VisitRepository visits, required XpNotifier xp})
    : _visits = visits,
      _xp = xp;

  final VisitRepository _visits;
  final XpNotifier _xp;

  /// Source tag for the award log and [LevelUpCelebrator].
  static String sourceFor(String code) => 'manualAdd:$code';

  /// Awards new-country XP for [code] if it is due. Returns the XP awarded
  /// (0 when already paid). Never throws.
  Future<int> award(String code) async {
    try {
      final inferred = await _visits.loadInferred();
      if (inferred.any((v) => v.countryCode == code)) return 0;
    } catch (_) {
      return 0;
    }
    return _xp.awardOnce(
      key: XpAwardKeys.newCountry(code),
      reason: XpReason.newCountry,
      source: sourceFor(code),
    );
  }
}

final manualAddRewardProvider = Provider<ManualAddReward>(
  (ref) => ManualAddReward(
    visits: ref.read(visitRepositoryProvider),
    xp: ref.read(xpNotifierProvider.notifier),
  ),
);

/// After the user adds [code] by hand (`ux_v3_progress`): queues a
/// new-country beat, awards the XP once ([ManualAddReward]), lets
/// [LevelUpCelebrator] add a level-up if the XP crossed one, and plays the
/// lot through the [CelebrationQueue] (Celebrations Full / Calm / Off apply).
///
/// [visitedBefore] are the country codes on the map before the add.
Future<void> celebrateManualAdd(
  BuildContext context,
  WidgetRef ref,
  String code, {
  required Iterable<String> visitedBefore,
}) async {
  final before = visitedBefore.toSet()..remove(code);
  final continent = kCountryContinent[code];
  final knownContinents = before.map((c) => kCountryContinent[c]).toSet();
  final queue = ref.read(celebrationQueueProvider);
  // Queued first, so a level-up found by the award joins this sequence
  // instead of playing on its own.
  queue.add([
    CelebrationEvent.newCountries(
      codes: [code],
      countBefore: before.length,
      countAfter: before.length + 1,
      newContinents: [
        if (continent != null && !knownContinents.contains(continent))
          continent,
      ],
    ),
  ]);

  final levelBefore = ref.read(xpNotifierProvider).level;
  final xp = await ref.read(manualAddRewardProvider).award(code);
  if (xp > 0) {
    final levelAfter = ref.read(xpNotifierProvider).level;
    // Serialised with the shell's check, so the level is claimed once and
    // (with this beat pending) added to the queue.
    final event = await ref
        .read(levelUpCelebratorProvider)
        .check(
          XpAwarded(
            amount: xp,
            source: ManualAddReward.sourceFor(code),
            levelBefore: levelBefore,
            levelAfter: levelAfter,
          ),
          currentLevel: levelAfter,
        );
    if (event != null) queue.add([event]);
  }

  final sequence = queue.drain();
  if (!sequence.hasCelebrations || !context.mounted) return;
  await queue.play(sequence, _ManualAddPresenter(context, xp: xp));
}

/// Beats as a short snack bar; moments full screen.
class _ManualAddPresenter implements CelebrationPresenter {
  _ManualAddPresenter(this._context, {required this.xp});

  final BuildContext _context;
  final int xp;

  @override
  Future<void> showBeats(List<CelebrationBeat> beats) async {
    if (!_context.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(_context);
    for (final b in beats) {
      final e = b.event;
      final String text;
      final Key key;
      if (e.type == CelebrationEventType.newCountries && e.codes.isNotEmpty) {
        final name = kCountryNames[e.codes.first] ?? e.codes.first;
        text = '🎉  $name is on your map${xp > 0 ? '  ·  +$xp XP' : ''}';
        key = const Key('manual_add_beat');
      } else if (e.type == CelebrationEventType.levelUp && e.level != null) {
        final def = LevelTable.forLevel(e.level!);
        text = '${def.emoji}  Level ${def.level} · ${def.name}';
        key = const Key('level_up_beat');
      } else {
        continue;
      }
      messenger?.showSnackBar(
        SnackBar(
          key: key,
          content: Text(text),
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
