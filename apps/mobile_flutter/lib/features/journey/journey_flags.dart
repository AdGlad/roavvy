import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/env/app_env.dart';
import '../../core/remote_config_service.dart';

/// Remote Config key for Journey v2 phase 1 (M325, ADR-197).
const kJourneyV2Phase1Key = 'journey_v2_phase1';

/// Default for [kJourneyV2Phase1Key] when Remote Config has no value: off in
/// prod, on in dev.
bool journeyV2Phase1Default(AppEnv env) => !env.isProd;

/// The Journey v2 rollout flags. Nothing is gated on them yet (M325 only
/// exposes them); later phases add `phase2` / `phase3`.
class JourneyFlags {
  const JourneyFlags({required this.phase1});

  final bool phase1;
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
    return JourneyFlags(
      phase1: FirebaseRemoteConfig.instance.getBool(kJourneyV2Phase1Key),
    );
  } catch (_) {
    return JourneyFlags(phase1: journeyV2Phase1Default(AppEnv.current));
  }
});
