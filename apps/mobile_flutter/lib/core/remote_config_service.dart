import 'dart:async';

import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';

import '../features/celebration/celebration_rules.dart';
import '../features/journey/journey_flags.dart';
import '../features/journey/year_recap_flags.dart';
import 'env/app_env.dart';
import 'experiments/experiment_service.dart';
import 'heritage_flags.dart';
import 'ux_v3_flags.dart';

/// Wraps Firebase Remote Config initialisation and periodic refresh.
///
/// Defaults are fail-open: if the config cannot be fetched (offline, cold
/// start before first fetch), purchasing stays enabled.
class RemoteConfigService {
  RemoteConfigService._();

  /// Called when real-time RC updates are activated. Callers (e.g. MainShell)
  /// should invalidate purchasing providers when this fires.
  static final onUpdate = StreamController<void>.broadcast();

  /// Fast path: only local work (settings + defaults) is awaited. The network
  /// fetch runs in the background so a slow or broken connection can never
  /// delay [runApp]. Defaults are fail-open, so the store stays functional
  /// until the fetch lands; providers are refreshed via [onUpdate].
  static Future<void> initialise() async {
    final rc = FirebaseRemoteConfig.instance;
    await rc.setConfigSettings(
      RemoteConfigSettings(
        fetchTimeout: const Duration(seconds: 10),
        // Debug/emulator: fetch on every call. Production: honour the 1-hour
        // minimum enforced by the Firebase SDK to avoid quota exhaustion.
        minimumFetchInterval:
            kDebugMode ? Duration.zero : const Duration(hours: 1),
      ),
    );
    await rc.setDefaults({
      // ADR-180 kill switch: can only turn commerce off; the build decides
      // whether it exists at all (ROAVVY_COMMERCE).
      'commerce_enabled': true,
      'purchasing_enabled': true,
      // Per-template flags — all fail-open.
      'purchasing_enabled_passport': true,
      'purchasing_enabled_flags': true,
      'purchasing_enabled_tour_dates': true,
      'purchasing_enabled_heart_flags': true,
      'purchasing_enabled_ribbon': true,
      'purchasing_enabled_typography': true,
      'purchasing_enabled_badge': true,
      'purchasing_enabled_word_cloud': true,
      'purchasing_enabled_landmark': true,
      // M202: cloud AI design critic — fail-CLOSED (off) until validated for
      // cost/latency. When off, the "Design for me" gallery is heuristic-only.
      'ai_design_critic_enabled': false,
      // M27: Studio V2 fulfilment — fail-CLOSED (off) until M26.1's print
      // placement is confirmed against a physical sample. With it off, a
      // Studio design still renders its real print files, uploads them and
      // resolves its variant; it just stops before createMerchCart, which is
      // the call that mints a Shopify checkout somebody could pay. Nothing
      // here can be ordered by accident while the placement is unproven.
      'studio_v2_fulfilment_enabled': false,
      // M325 / ADR-197: Journey v2 phase 1. Off in prod, on in dev until the
      // console value says otherwise.
      kJourneyV2Phase1Key: journeyV2Phase1Default(AppEnv.current),
      // M333 / ADR-197: Journey v2 phase 2 (trip memory sheet). Off in prod,
      // on in dev.
      kJourneyV2Phase2Key: journeyV2Phase2Default(AppEnv.current),
      // M339 / ADR-197: Journey v2 phase 3 (Year in Travel). Off in prod, on
      // in dev.
      kJourneyV2Phase3Key: journeyV2Phase3Default(AppEnv.current),
      // M345 / ADR-198: one Year in Travel recap from every entry point. Off
      // in prod, on in dev.
      kYearRecapV2Key: yearRecapV2Default(AppEnv.current),
      // M347 / ADR-198: recap slide length in ms (map slide gets 2 s more).
      kRecapSlideMsKey: 5000,
      // M332 / ADR-197: celebration tier rules (country thresholds, moment
      // cap, which events are moments). Tuned remotely by M343.
      ...kCelebrationRemoteConfigDefaults,
      // M343 / ADR-197: experiment variants (Firebase A/B Testing sets
      // these). Defaults are today's behaviour.
      ...kExperimentRemoteConfigDefaults,
      // M355–M370 / ADR-199: UX v3 phase flags. Off in prod, on in dev.
      ...uxV3RemoteConfigDefaults(AppEnv.current),
      // M372–M377 / ADR-200: Heritage Daily v2. Off in prod, on in dev.
      ...heritageV2RemoteConfigDefaults(AppEnv.current),
    });

    // Background fetch — never blocks startup. Notify listeners when fresh
    // values activate so purchasing providers re-read them.
    unawaited(() async {
      try {
        final activated = await rc.fetchAndActivate();
        if (activated) onUpdate.add(null);
      } catch (_) {}
    }());

    // Real-time listener: Firebase pushes changes instantly, bypassing the
    // 1-hour minimum fetch interval. When a new value arrives, activate it
    // and notify listeners so Riverpod providers can be invalidated.
    rc.onConfigUpdated.listen((_) async {
      try {
        await rc.activate();
        onUpdate.add(null);
      } catch (_) {}
    });
  }

  /// Re-fetches and activates config. Called on foreground resume.
  /// Failure is silent — cached / default values remain in effect.
  static Future<void> refresh() async {
    try {
      await FirebaseRemoteConfig.instance.fetchAndActivate();
    } catch (_) {}
  }
}
