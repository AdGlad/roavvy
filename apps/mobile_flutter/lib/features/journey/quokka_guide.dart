import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/experiments/experiment_service.dart';

// Quokka guide state (M337, ADR-197): the store, providers, the small mood
// state machine and the hint copy. The widget is `JourneyQuokkaGuide`.

/// What the guide is doing.
enum QuokkaGuideMood { idle, wave, point, celebrate }

/// The guide's mood, in priority order: celebrate during a moment, wave on
/// the first open of the day, point when the next goal is close (75 % or
/// more), otherwise idle. [settled] is true once the current one-shot pose
/// has played, which returns the guide to idle (celebrate keeps going while
/// [celebrating]).
QuokkaGuideMood quokkaMood({
  required bool celebrating,
  required bool firstOpenToday,
  required double? goalProgress,
  bool settled = false,
}) {
  if (celebrating) return QuokkaGuideMood.celebrate;
  if (settled) return QuokkaGuideMood.idle;
  if (firstOpenToday) return QuokkaGuideMood.wave;
  if (goalProgress != null && goalProgress >= 0.75 && goalProgress < 1) {
    return QuokkaGuideMood.point;
  }
  return QuokkaGuideMood.idle;
}

/// One short, warm line for the speech bubble. Never guilt or urgency: no
/// streaks, nothing lost or missed (ADR-197 principle 4; a copy test checks).
String quokkaHint(NextGoal? goal, {QuokkaGuideMood? mood}) {
  if (mood == QuokkaGuideMood.celebrate) return 'Look at that!';
  if (goal == null) return 'Every trip adds to the map.';
  final n = goal.remaining;
  if (goal.kind == NextGoalKind.level) {
    return n <= 50 ? 'Nearly ${goal.title}!' : 'Next stop: ${goal.title}.';
  }
  if (n <= 0) return 'Next stop: ${goal.title}.';
  if (n <= 3) return '$n more for ${goal.title}!';
  if (mood == QuokkaGuideMood.wave) return 'Good to see you!';
  return 'Next stop: ${goal.title}.';
}

/// Local-only store: whether the guide is hidden, and the last day it waved.
class QuokkaGuideStore {
  QuokkaGuideStore({Future<SharedPreferences> Function()? prefs})
    : _prefs = prefs ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _prefs;

  static const kHiddenKey = 'journey_quokka_hidden_v1';
  static const kLastWaveKey = 'journey_quokka_last_wave_v1';

  Future<bool> isHidden() async =>
      (await _prefs()).getBool(kHiddenKey) ?? false;

  Future<void> setHidden(bool hidden) async =>
      (await _prefs()).setBool(kHiddenKey, hidden);

  /// True the first time it is asked on [today]'s local day (then false
  /// until tomorrow): the guide waves once a day.
  Future<bool> claimWave(DateTime today) async {
    final p = await _prefs();
    final key =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-'
        '${today.day.toString().padLeft(2, '0')}';
    if (p.getString(kLastWaveKey) == key) return false;
    await p.setString(kLastWaveKey, key);
    return true;
  }
}

final quokkaGuideStoreProvider = Provider<QuokkaGuideStore>(
  (_) => QuokkaGuideStore(),
);

/// Whether the guide is hidden: null until the stored choice loads (the
/// guide stays off screen until then, so a hidden guide never flashes).
final quokkaGuideHiddenProvider =
    StateNotifierProvider<QuokkaGuideHiddenNotifier, bool?>(
      (ref) => QuokkaGuideHiddenNotifier(ref.watch(quokkaGuideStoreProvider)),
    );

class QuokkaGuideHiddenNotifier extends StateNotifier<bool?> {
  QuokkaGuideHiddenNotifier(this._store) : super(null) {
    _load();
  }

  final QuokkaGuideStore _store;
  bool _userSet = false;

  Future<void> _load() async {
    try {
      final hidden = await _store.isHidden();
      if (mounted && !_userSet) state = hidden;
    } catch (_) {
      if (mounted && !_userSet) state = false;
    }
  }

  Future<void> set(bool hidden) async {
    _userSet = true;
    state = hidden;
    try {
      await _store.setHidden(hidden);
    } catch (_) {}
  }
}

/// M343 `exp_quokka`: false in the `off` variant, which hides the guide and
/// its Settings switch without touching the user's stored choice.
final quokkaExperimentOnProvider = Provider<bool>(
  (ref) => ref.watch(experimentAssignmentsProvider).quokka == QuokkaVariant.on,
);

/// True while a celebration moment plays over Journey (the guide
/// celebrates with it).
final quokkaCelebratingProvider = StateProvider<bool>((_) => false);
