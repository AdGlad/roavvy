import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/env/app_env.dart';
import '../../core/remote_config_service.dart';

/// Remote Config key for the one Year in Travel recap (M345, ADR-198). With
/// it on, the Map banner, the Stats year card, the Journey node and the
/// 1 January notification all open Year in Travel through `openYearRecap`,
/// and Year in Review is no longer opened.
const kYearRecapV2Key = 'year_recap_v2';

/// Default for [kYearRecapV2Key] when Remote Config has no value: off in
/// prod, on in dev.
bool yearRecapV2Default(AppEnv env) => !env.isProd;

/// Whether `year_recap_v2` is on. Re-reads whenever fresh Remote Config
/// values activate; falls back to the environment default when Remote Config
/// is unavailable (tests, dev entrypoints).
final yearRecapV2Provider = Provider<bool>((ref) {
  final sub = RemoteConfigService.onUpdate.stream.listen(
    (_) => ref.invalidateSelf(),
  );
  ref.onDispose(sub.cancel);
  try {
    return FirebaseRemoteConfig.instance.getBool(kYearRecapV2Key);
  } catch (_) {
    return yearRecapV2Default(AppEnv.current);
  }
});
