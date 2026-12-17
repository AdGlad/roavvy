import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../remote_config_service.dart';

// Journey experiments (M343, ADR-197).
//
// Firebase A/B Testing assigns each user a variant by setting a Remote Config
// parameter; the app only reads it. Every default is the current behaviour,
// so with no experiment running (or no Remote Config at all) nothing changes.
// No variant touches anything the user has earned: they change how things are
// celebrated, ranked or shown, never what is unlocked.

/// Celebration tiers experiment: which celebrations play after a scan.
const kExpCelebrationTiersKey = 'exp_celebration_tiers';

/// Next-goal ranking experiment: how the Journey next node picks its goal.
const kExpNextGoalRankingKey = 'exp_next_goal_ranking';

/// Quokka guide experiment: whether the guide appears on Journey at all.
const kExpQuokkaKey = 'exp_quokka';

/// Variants of [kExpCelebrationTiersKey].
enum CelebrationTiersVariant {
  /// Only country-count milestones play (one full-screen moment each); no
  /// beats, no continent / level / record / badge moments.
  milestoneOnly('milestone_only'),

  /// The default (M332): beats plus moments under the tier rules.
  beatsAndMoments('beats_and_moments');

  const CelebrationTiersVariant(this.value);

  /// The Remote Config / analytics value.
  final String value;
}

/// Variants of [kExpQuokkaKey].
enum QuokkaVariant {
  /// The default: the guide shows unless the user hid it.
  on('on'),

  /// The guide never shows and its Settings switch is hidden. The user's own
  /// stored choice is left alone, so it returns when the experiment ends.
  off('off');

  const QuokkaVariant(this.value);

  final String value;
}

/// The Remote Config / analytics value of a [NextGoalRanking].
String nextGoalRankingValue(NextGoalRanking r) => switch (r) {
  NextGoalRanking.reachableFirst => 'reachable_first',
  NextGoalRanking.closestFirst => 'closest_first',
};

/// The Remote Config defaults for every experiment key: today's behaviour.
final Map<String, Object> kExperimentRemoteConfigDefaults = {
  kExpCelebrationTiersKey: CelebrationTiersVariant.beatsAndMoments.value,
  kExpNextGoalRankingKey: nextGoalRankingValue(NextGoalRanking.reachableFirst),
  kExpQuokkaKey: QuokkaVariant.on.value,
};

/// One user's experiment variants.
class ExperimentAssignments {
  const ExperimentAssignments({
    this.celebrationTiers = CelebrationTiersVariant.beatsAndMoments,
    this.nextGoalRanking = NextGoalRanking.reachableFirst,
    this.quokka = QuokkaVariant.on,
  });

  /// Parses raw Remote Config strings. Unknown, empty or missing values fall
  /// back to the default for that experiment (case and surrounding spaces are
  /// ignored).
  factory ExperimentAssignments.fromValues({
    String? celebrationTiers,
    String? nextGoalRanking,
    String? quokka,
  }) {
    T pick<T>(List<T> values, String Function(T) valueOf, String? raw, T d) {
      final v = raw?.trim().toLowerCase();
      for (final x in values) {
        if (valueOf(x) == v) return x;
      }
      return d;
    }

    return ExperimentAssignments(
      celebrationTiers: pick(
        CelebrationTiersVariant.values,
        (v) => v.value,
        celebrationTiers,
        CelebrationTiersVariant.beatsAndMoments,
      ),
      nextGoalRanking: pick(
        NextGoalRanking.values,
        nextGoalRankingValue,
        nextGoalRanking,
        NextGoalRanking.reachableFirst,
      ),
      quokka: pick(
        QuokkaVariant.values,
        (v) => v.value,
        quokka,
        QuokkaVariant.on,
      ),
    );
  }

  final CelebrationTiersVariant celebrationTiers;
  final NextGoalRanking nextGoalRanking;
  final QuokkaVariant quokka;

  /// The analytics user properties naming each variant (same names as the
  /// Remote Config keys, so a BigQuery readout can split on them).
  Map<String, String> get userProperties => {
    kExpCelebrationTiersKey: celebrationTiers.value,
    kExpNextGoalRankingKey: nextGoalRankingValue(nextGoalRanking),
    kExpQuokkaKey: quokka.value,
  };

  @override
  bool operator ==(Object other) =>
      other is ExperimentAssignments &&
      other.celebrationTiers == celebrationTiers &&
      other.nextGoalRanking == nextGoalRanking &&
      other.quokka == quokka;

  @override
  int get hashCode => Object.hash(celebrationTiers, nextGoalRanking, quokka);

  @override
  String toString() => 'ExperimentAssignments($userProperties)';
}

/// Reads [ExperimentAssignments] from Remote Config.
class ExperimentService {
  /// [getString] reads one Remote Config string; it defaults to the Firebase
  /// instance. Tests pass a map lookup.
  ExperimentService({String Function(String key)? getString})
    : _getString = getString ?? _firebaseGetString;

  final String Function(String key) _getString;

  static String _firebaseGetString(String key) =>
      FirebaseRemoteConfig.instance.getString(key);

  /// The current assignments; the defaults when Remote Config is unavailable
  /// (tests, dev entrypoints) or a read fails.
  ExperimentAssignments read() {
    try {
      return ExperimentAssignments.fromValues(
        celebrationTiers: _getString(kExpCelebrationTiersKey),
        nextGoalRanking: _getString(kExpNextGoalRankingKey),
        quokka: _getString(kExpQuokkaKey),
      );
    } catch (_) {
      return const ExperimentAssignments();
    }
  }
}

final experimentServiceProvider = Provider<ExperimentService>(
  (_) => ExperimentService(),
);

/// The current variants, re-read whenever fresh Remote Config activates.
final experimentAssignmentsProvider = Provider<ExperimentAssignments>((ref) {
  final sub = RemoteConfigService.onUpdate.stream.listen(
    (_) => ref.invalidateSelf(),
  );
  ref.onDispose(sub.cancel);
  return ref.watch(experimentServiceProvider).read();
});
