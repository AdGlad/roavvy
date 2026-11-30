import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show appFlavor;

import '../../firebase/firebase_options_dev.dart' as dev_options;
import '../../firebase/firebase_options_prod.dart' as prod_options;

/// Which backend a build talks to (ADR-187).
///
/// * [dev]  — the **Roavvy Dev** app (`com.roavvy.dev`) on Firebase project
///   `roavvy-dev`. Day-to-day development and internal TestFlight.
/// * [prod] — the live **Roavvy** app (`com.roavvy.prod`) on `roavvy-prod`.
enum AppEnv {
  dev('roavvy-dev'),
  prod('roavvy-prod');

  const AppEnv(this.projectId);

  /// The Firebase project this environment talks to.
  final String projectId;

  bool get isProd => this == AppEnv.prod;

  /// Custom URL scheme the app registers (Shopify "Return to shopping" etc.).
  /// Dev and prod differ so both apps can be installed side by side.
  String get urlScheme => isProd ? 'roavvy' : 'roavvy-dev';

  /// Facebook login is only configured on roavvy-prod (M227 left it off on
  /// roavvy-dev), so Roavvy Dev hides the button.
  bool get supportsFacebookLogin => isProd;

  /// Firebase options for this environment.
  FirebaseOptions get firebaseOptions => switch (this) {
    AppEnv.dev => dev_options.DefaultFirebaseOptions.currentPlatform,
    AppEnv.prod => prod_options.DefaultFirebaseOptions.currentPlatform,
  };

  static AppEnv? _parse(String? value) => switch (value?.trim().toLowerCase()) {
    'dev' => AppEnv.dev,
    'prod' => AppEnv.prod,
    _ => null,
  };

  /// The environment of this build, resolved once.
  ///
  /// Inputs: `--dart-define=ROAVVY_ENV=dev|prod` and the build flavor
  /// (`--flavor dev|prod`; on iOS also the `FLAVOR` build setting of the
  /// Xcode configuration, so the plain `Runner` scheme reports `prod`).
  static final AppEnv current = resolve(
    define: const String.fromEnvironment('ROAVVY_ENV'),
    flavor: appFlavor,
    isRelease: kReleaseMode,
  );

  /// Pure resolution rule, separated for tests.
  ///
  /// 1. `ROAVVY_ENV` and the flavor must agree when both are given — a build
  ///    that says "prod" but packages the dev app (or the reverse) is refused.
  /// 2. Otherwise whichever is given wins.
  /// 3. Neither given: debug/profile builds default to [dev]; a **release**
  ///    build is refused, so a store build can never pick its backend by
  ///    accident.
  static AppEnv resolve({
    required String define,
    required String? flavor,
    required bool isRelease,
  }) {
    final fromDefine = _parse(define);
    final fromFlavor = _parse(flavor);
    if (define.isNotEmpty && fromDefine == null) {
      throw StateError('ROAVVY_ENV="$define" is not "dev" or "prod".');
    }
    if (flavor != null && flavor.isNotEmpty && fromFlavor == null) {
      throw StateError(
        'Unknown build flavor "$flavor" (expected dev or prod).',
      );
    }
    if (fromDefine != null && fromFlavor != null && fromDefine != fromFlavor) {
      throw StateError(
        'Environment mismatch: --dart-define=ROAVVY_ENV=${fromDefine.name} '
        'but the app was built with flavor "${fromFlavor.name}". '
        'Use the matching pair, e.g. '
        '`flutter run --flavor dev --dart-define=ROAVVY_ENV=dev`.',
      );
    }
    final env = fromDefine ?? fromFlavor;
    if (env != null) return env;
    if (isRelease) {
      throw StateError(
        'Release build without an environment. Build with '
        '`--flavor prod --dart-define=ROAVVY_ENV=prod` (or dev).',
      );
    }
    return AppEnv.dev;
  }
}
