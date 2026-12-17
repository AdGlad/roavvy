import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/env/app_env.dart';
import '../../core/remote_config_service.dart';

/// Remote Config key for Journey v2 phase 1 (M325, ADR-197).
const kJourneyV2Phase1Key = 'journey_v2_phase1';

/// Default for [kJourneyV2Phase1Key] when Remote Config has no value: off in
/// prod, on in dev.
bool journeyV2Phase1Default(AppEnv env) => !env.isProd;

/// Remote Config key for Journey v2 phase 2 (M333 trip memory sheet onward,
/// ADR-197).
const kJourneyV2Phase2Key = 'journey_v2_phase2';

/// Default for [kJourneyV2Phase2Key] when Remote Config has no value: off in
/// prod, on in dev.
bool journeyV2Phase2Default(AppEnv env) => !env.isProd;

/// The Journey v2 rollout flags. [phase2] gates the trip memory sheet
/// (M333); a later phase adds `phase3`.
class JourneyFlags {
  const JourneyFlags({required this.phase1, this.phase2 = false});

  final bool phase1;
  final bool phase2;
}

/// Reads [JourneyFlags] from Remote Config and re-reads them whenever fresh
/// values activate. Falls back to the environment default when Remote Config
/// is unavailable (tests, dev entrypoints).
final journeyFlagsProvider = Provider<JourneyFlags>((ref) {
  final sub = RemoteConfigService.onUpdate.stream.listen(
    (_) => ref.invalidateSelf(),
  );
  ref.onDispose(sub.cancel);
  try {
    final rc = FirebaseRemoteConfig.instance;
    return JourneyFlags(
      phase1: rc.getBool(kJourneyV2Phase1Key),
      phase2: rc.getBool(kJourneyV2Phase2Key),
    );
  } catch (_) {
    return JourneyFlags(
      phase1: journeyV2Phase1Default(AppEnv.current),
      phase2: journeyV2Phase2Default(AppEnv.current),
    );
  }
});

/// Remote Config key for the trip-unit gap (M334): trips at most this many
/// days apart join one multi-country unit.
const kJourneyTripUnitGapDaysKey = 'journey_trip_unit_gap_days';

/// The trip-unit gap in days: 3 by default; Remote Config may tune it
/// (1–14; anything else falls back to 3).
final journeyTripUnitGapDaysProvider = Provider<int>((ref) {
  final sub = RemoteConfigService.onUpdate.stream.listen(
    (_) => ref.invalidateSelf(),
  );
  ref.onDispose(sub.cancel);
  try {
    final v = FirebaseRemoteConfig.instance.getInt(kJourneyTripUnitGapDaysKey);
    return v <= 0 || v > 14 ? 3 : v;
  } catch (_) {
    return 3;
  }
});
