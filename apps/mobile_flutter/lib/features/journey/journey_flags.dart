import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/env/app_env.dart';
import '../../core/experiments/experiment_service.dart'
    show RecapGuessVariant, experimentAssignmentsProvider;
import '../../core/remote_config_service.dart';
import 'recap/recap_script.dart' show RecapTiming;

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

/// Remote Config key for Journey v2 phase 3 (M339 Year in Travel onward,
/// ADR-197).
const kJourneyV2Phase3Key = 'journey_v2_phase3';

/// Default for [kJourneyV2Phase3Key] when Remote Config has no value: off in
/// prod, on in dev.
bool journeyV2Phase3Default(AppEnv env) => !env.isProd;

/// The Journey v2 rollout flags. [phase2] gates the trip memory sheet
/// (M333); [phase3] gates the Year in Travel recap (M339).
class JourneyFlags {
  const JourneyFlags({
    required this.phase1,
    this.phase2 = false,
    this.phase3 = false,
  });

  final bool phase1;
  final bool phase2;
  final bool phase3;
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
      phase3: rc.getBool(kJourneyV2Phase3Key),
    );
  } catch (_) {
    return JourneyFlags(
      phase1: journeyV2Phase1Default(AppEnv.current),
      phase2: journeyV2Phase2Default(AppEnv.current),
      phase3: journeyV2Phase3Default(AppEnv.current),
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

/// Remote Config key for how long each recap slide plays, in milliseconds
/// (M347, ADR-198). The map slide gets 2 s more.
const kRecapSlideMsKey = 'recap_slide_ms';

/// Recap slide timing: 5000 ms by default (map 7000); Remote Config may tune
/// it (1500–20000; anything else falls back to the default). A user assigned
/// to the M352 `exp_recap_slide_ms` experiment gets its 4 s or 6 s instead.
final recapTimingProvider = Provider<RecapTiming>((ref) {
  final variantMs =
      ref.watch(experimentAssignmentsProvider).recapSlideMs.slideMs;
  if (variantMs != null) return RecapTiming(slideMs: variantMs);
  final sub = RemoteConfigService.onUpdate.stream.listen(
    (_) => ref.invalidateSelf(),
  );
  ref.onDispose(sub.cancel);
  try {
    return RecapTiming.fromRemote(
      FirebaseRemoteConfig.instance.getInt(kRecapSlideMsKey),
    );
  } catch (_) {
    return const RecapTiming();
  }
});

/// Whether the recap asks "guess how many countries" (M349): the M352
/// `exp_recap_guess` experiment, on unless the user is assigned `off`.
final recapGuessEnabledProvider = Provider<bool>(
  (ref) =>
      ref.watch(experimentAssignmentsProvider).recapGuess ==
      RecapGuessVariant.on,
);
