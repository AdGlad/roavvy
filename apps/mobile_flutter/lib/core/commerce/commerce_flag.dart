import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'commerce_access.dart';

/// Whether this binary was built with commerce (t-shirt generation and
/// purchasing) compiled in. ADR-180.
///
/// Off unless the build passes `--dart-define=ROAVVY_COMMERCE=true`. A release
/// build without the define has no commerce, whatever the server says.
const bool kCommerceBuild = bool.fromEnvironment('ROAVVY_COMMERCE');

/// Remote Config key for the commerce kill switch.
const String kCommerceEnabledRemoteKey = 'commerce_enabled';

/// The build capability, as a provider so tests can override it.
final commerceBuildProvider = Provider<bool>((ref) => kCommerceBuild);

/// The Remote Config kill switch. It can only turn commerce OFF: it is ANDed
/// with [commerceBuildProvider] and never read when the build is off.
///
/// When Remote Config is unavailable (dev entrypoints, tests) it falls back to
/// `true`, which keeps the build setting in charge rather than opening
/// anything the build has not.
///
/// M247 (ADR-189): it is also ANDed with the Firestore feature flag
/// `feature_flags/commerce` ([commerceAccessProvider]), which opens tees to
/// everyone or only to listed accounts, and fails closed.
final commerceRemoteSwitchProvider = Provider<bool>((ref) {
  bool remote;
  try {
    remote = FirebaseRemoteConfig.instance.getBool(kCommerceEnabledRemoteKey);
  } catch (_) {
    remote = true;
  }
  return remote && ref.watch(commerceAccessProvider).open;
});

/// The single source of truth for whether any commerce is available: shop,
/// cart, orders, t-shirt generation, print CTAs, checkout. ADR-180.
///
/// Every other commerce flag derives from this one and is `false` when it is.
final commerceEnabledProvider = Provider<bool>((ref) {
  if (!ref.watch(commerceBuildProvider)) return false;
  return ref.watch(commerceRemoteSwitchProvider);
});

/// Whether the legacy tee/merch flows (V1 shop hub, achievement / pulse /
/// country merch, card print, merch moments, exclusive-design unlocks) are
/// compiled in. M216, ADR-186.
///
/// Off unless the build passes `--dart-define=ROAVVY_LEGACY_MERCH=true`. The
/// code stays in the tree, frozen, for reference; Roavvy Tee v3 replaces it
/// with the Signature tees (My tees, country tee strips, two-country pairs).
const bool kLegacyMerch = bool.fromEnvironment('ROAVVY_LEGACY_MERCH');

/// The legacy-merch build flag, as a provider so tests can override it.
final legacyMerchBuildProvider = Provider<bool>((ref) => kLegacyMerch);

/// Whether legacy merch entry points are shown: commerce must be on AND the
/// legacy flag set. Always `false` when [commerceEnabledProvider] is.
final legacyMerchEnabledProvider = Provider<bool>((ref) {
  if (!ref.watch(commerceEnabledProvider)) return false;
  return ref.watch(legacyMerchBuildProvider);
});
