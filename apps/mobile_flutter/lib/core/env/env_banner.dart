import 'package:flutter/material.dart';

import 'app_env.dart';

/// Corner ribbon marking a non-production build (ADR-187 / M228): every
/// screen of **Roavvy Dev** carries an orange "DEV" ribbon so it can never be
/// mistaken for the live app. Prod builds render [child] untouched.
class EnvBanner extends StatelessWidget {
  const EnvBanner({super.key, required this.child, this.env});

  final Widget child;

  /// Defaults to [AppEnv.current]; injectable for tests.
  final AppEnv? env;

  /// Marketing captures of the dev build (apps/promo_video) hide the ribbon.
  static const _hide = bool.fromEnvironment('ROAVVY_HIDE_ENV_BANNER');

  @override
  Widget build(BuildContext context) {
    final e = env ?? AppEnv.current;
    if (e.isProd || _hide) return child;
    return Banner(
      message: 'DEV',
      location: BannerLocation.topStart,
      color: const Color(0xFFFF7A00),
      child: child,
    );
  }
}
