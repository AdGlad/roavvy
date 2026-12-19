import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/experiments/experiment_service.dart';
import '../../core/remote_config_service.dart';

// Remote Config keys for the celebration tier rules (M332, ADR-197). M343
// tunes them; the defaults below are also registered in
// `RemoteConfigService.initialise`.

/// Comma-separated country counts that are moments ("5,10,25,50,100,150").
const kCelebrationCountryThresholdsKey = 'celebration_country_thresholds';

/// Most moments one scan plays before the rest roll into the summary.
const kCelebrationMaxMomentsKey = 'celebration_max_moments';

/// Whether a first visit to a continent is a moment (else a beat).
const kCelebrationContinentMomentKey = 'celebration_continent_moment';

/// Whether a level-up is a moment (else a beat).
const kCelebrationLevelUpMomentKey = 'celebration_level_up_moment';

/// Whether a new personal record is a moment (else a beat).
const kCelebrationRecordMomentKey = 'celebration_record_moment';

/// Whether a surprise badge is a moment (else a beat). Off by default: the
/// plan lists badges as beats.
const kCelebrationSurpriseMomentKey = 'celebration_surprise_moment';

const kDefaultCelebrationCountryThresholds = '5,10,25,50,100,150';
const kDefaultCelebrationMaxMoments = 3;

/// The Remote Config defaults for every celebration key.
const Map<String, Object> kCelebrationRemoteConfigDefaults = {
  kCelebrationCountryThresholdsKey: kDefaultCelebrationCountryThresholds,
  kCelebrationMaxMomentsKey: kDefaultCelebrationMaxMoments,
  kCelebrationContinentMomentKey: true,
  kCelebrationLevelUpMomentKey: true,
  kCelebrationRecordMomentKey: true,
  kCelebrationSurpriseMomentKey: false,
};

/// Which events are moments, and how many play per scan.
class CelebrationTierRules {
  const CelebrationTierRules({
    this.countryThresholds = const [5, 10, 25, 50, 100, 150],
    this.maxMoments = kDefaultCelebrationMaxMoments,
    this.continentIsMoment = true,
    this.levelUpIsMoment = true,
    this.recordIsMoment = true,
    this.surpriseIsMoment = false,
    this.milestoneOnly = false,
  });

  /// Built from raw Remote Config values; anything malformed falls back to
  /// the default for that field.
  factory CelebrationTierRules.fromValues({
    String? thresholds,
    int? maxMoments,
    bool? continentIsMoment,
    bool? levelUpIsMoment,
    bool? recordIsMoment,
    bool? surpriseIsMoment,
    bool milestoneOnly = false,
  }) {
    const d = CelebrationTierRules();
    return CelebrationTierRules(
      countryThresholds: parseThresholds(thresholds) ?? d.countryThresholds,
      maxMoments:
          (maxMoments == null || maxMoments < 0) ? d.maxMoments : maxMoments,
      continentIsMoment: continentIsMoment ?? d.continentIsMoment,
      levelUpIsMoment: levelUpIsMoment ?? d.levelUpIsMoment,
      recordIsMoment: recordIsMoment ?? d.recordIsMoment,
      surpriseIsMoment: surpriseIsMoment ?? d.surpriseIsMoment,
      milestoneOnly: milestoneOnly,
    );
  }

  final List<int> countryThresholds;
  final int maxMoments;
  final bool continentIsMoment;
  final bool levelUpIsMoment;
  final bool recordIsMoment;
  final bool surpriseIsMoment;

  /// M343 `exp_celebration_tiers = milestone_only`: only country-count
  /// milestones play; no beats and no other moments. Off by default.
  final bool milestoneOnly;

  /// The highest threshold crossed going from [before] to [after] countries,
  /// or null. Crossing several in one scan (a first import) celebrates only
  /// the highest.
  int? crossedThreshold(int before, int after) {
    int? best;
    for (final t in countryThresholds) {
      if (before < t && after >= t && (best == null || t > best)) best = t;
    }
    return best;
  }

  /// Parses "5,10,25"; null when empty or malformed.
  static List<int>? parseThresholds(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final out = <int>[];
    for (final part in raw.split(',')) {
      final n = int.tryParse(part.trim());
      if (n == null || n <= 0) return null;
      out.add(n);
    }
    return (out.toSet().toList()..sort());
  }
}

/// The tier rules from Remote Config, re-read when fresh values activate.
/// Falls back to the defaults when Remote Config is unavailable. The M343
/// celebration-tiers experiment sets [CelebrationTierRules.milestoneOnly].
final celebrationTierRulesProvider = Provider<CelebrationTierRules>((ref) {
  final milestoneOnly =
      ref.watch(experimentAssignmentsProvider).celebrationTiers ==
      CelebrationTiersVariant.milestoneOnly;
  final sub = RemoteConfigService.onUpdate.stream.listen(
    (_) => ref.invalidateSelf(),
  );
  ref.onDispose(sub.cancel);
  try {
    final rc = FirebaseRemoteConfig.instance;
    return CelebrationTierRules.fromValues(
      thresholds: rc.getString(kCelebrationCountryThresholdsKey),
      maxMoments: rc.getInt(kCelebrationMaxMomentsKey),
      continentIsMoment: rc.getBool(kCelebrationContinentMomentKey),
      levelUpIsMoment: rc.getBool(kCelebrationLevelUpMomentKey),
      recordIsMoment: rc.getBool(kCelebrationRecordMomentKey),
      surpriseIsMoment: rc.getBool(kCelebrationSurpriseMomentKey),
      milestoneOnly: milestoneOnly,
    );
  } catch (_) {
    return CelebrationTierRules(milestoneOnly: milestoneOnly);
  }
});
