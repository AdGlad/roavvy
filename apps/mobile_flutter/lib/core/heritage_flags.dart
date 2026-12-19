import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'env/app_env.dart';
import 'remote_config_service.dart';

// Heritage Daily v2 rollout flag (M372–M377, ADR-200). Dev default on, prod
// default off. With the flag off the Heritage Daily behaves exactly as M371.

/// Remote Config key for Heritage Daily v2.
const kHeritageV2Key = 'heritage_v2';

/// Default when Remote Config has no value: off in prod, on in dev.
bool heritageV2Default(AppEnv env) => !env.isProd;

/// Remote Config defaults for the Heritage Daily v2 flag.
Map<String, Object> heritageV2RemoteConfigDefaults(AppEnv env) => {
  kHeritageV2Key: heritageV2Default(env),
};

/// Whether Heritage Daily v2 is on. Re-reads when fresh Remote Config values
/// activate; falls back to the environment default when Remote Config is
/// unavailable (tests, dev entrypoints). Tests pin it with
/// `heritageV2Provider.overrideWithValue(...)`.
final heritageV2Provider = Provider<bool>((ref) {
  final sub = RemoteConfigService.onUpdate.stream.listen(
    (_) => ref.invalidateSelf(),
  );
  ref.onDispose(sub.cancel);
  try {
    return FirebaseRemoteConfig.instance.getBool(kHeritageV2Key);
  } catch (_) {
    return heritageV2Default(AppEnv.current);
  }
});
