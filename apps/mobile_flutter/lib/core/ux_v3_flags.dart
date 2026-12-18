import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'env/app_env.dart';
import 'remote_config_service.dart';

// UX v3 rollout flags (M355–M370, ADR-199). One flag per phase; dev default
// on, prod default off. With a flag off the app behaves exactly as before.

/// Phase 1, first run (M356–M358): Welcome + anonymous start, Save your map,
/// onboarding v3, scan v3.
const kUxV3FirstRunKey = 'ux_v3_first_run';

/// Phase 2, habit (M359–M361).
const kUxV3HabitKey = 'ux_v3_habit';

/// Phase 3, progress (M362–M364).
const kUxV3ProgressKey = 'ux_v3_progress';

/// Phase 4, structure (M365–M367).
const kUxV3StructureKey = 'ux_v3_structure';

/// Default for every UX v3 flag when Remote Config has no value: off in prod,
/// on in dev.
bool uxV3Default(AppEnv env) => !env.isProd;

/// Remote Config defaults for the four UX v3 flags.
Map<String, Object> uxV3RemoteConfigDefaults(AppEnv env) => {
  kUxV3FirstRunKey: uxV3Default(env),
  kUxV3HabitKey: uxV3Default(env),
  kUxV3ProgressKey: uxV3Default(env),
  kUxV3StructureKey: uxV3Default(env),
};

/// The UX v3 phase flags.
class UxV3Flags {
  const UxV3Flags({
    this.firstRun = false,
    this.habit = false,
    this.progress = false,
    this.structure = false,
  });

  /// Every phase off: today's behaviour. Tests pin this.
  static const off = UxV3Flags();

  /// Every phase on.
  static const allOn = UxV3Flags(
    firstRun: true,
    habit: true,
    progress: true,
    structure: true,
  );

  final bool firstRun;
  final bool habit;
  final bool progress;
  final bool structure;
}

/// Reads [UxV3Flags] from Remote Config and re-reads them whenever fresh
/// values activate. Falls back to the environment default when Remote Config
/// is unavailable (tests, dev entrypoints).
final uxV3FlagsProvider = Provider<UxV3Flags>((ref) {
  final sub = RemoteConfigService.onUpdate.stream.listen(
    (_) => ref.invalidateSelf(),
  );
  ref.onDispose(sub.cancel);
  try {
    final rc = FirebaseRemoteConfig.instance;
    return UxV3Flags(
      firstRun: rc.getBool(kUxV3FirstRunKey),
      habit: rc.getBool(kUxV3HabitKey),
      progress: rc.getBool(kUxV3ProgressKey),
      structure: rc.getBool(kUxV3StructureKey),
    );
  } catch (_) {
    final on = uxV3Default(AppEnv.current);
    return UxV3Flags(
      firstRun: on,
      habit: on,
      progress: on,
      structure: on,
    );
  }
});
