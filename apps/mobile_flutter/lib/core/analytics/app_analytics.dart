import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/world_leap/application/world_leap_analytics_service.dart'
    show IAnalyticsLogger;
import 'trip_cycle.dart';

/// Stores the user's analytics consent (M325, ADR-197).
///
/// Defaults to **false**: nothing is collected until the user opts in. The
/// native defaults agree (`FIREBASE_ANALYTICS_COLLECTION_ENABLED` = false in
/// Info.plist, `firebase_analytics_collection_enabled` = false in the Android
/// manifest), so the SDK sends nothing before Dart runs either.
class AnalyticsConsentStore {
  AnalyticsConsentStore({Future<SharedPreferences> Function()? prefs})
    : _prefs = prefs ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _prefs;

  static const kConsentKey = 'analytics_consent_v1';

  Future<bool> load() async {
    try {
      return (await _prefs()).getBool(kConsentKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> save(bool consented) async =>
      (await _prefs()).setBool(kConsentKey, consented);
}

/// Production [IAnalyticsLogger] backed by Firebase Analytics.
///
/// * Collection is disabled until [setConsent] (or [applyStoredConsent])
///   turns it on. While disabled, [logEvent] is a no-op and never touches the
///   SDK.
/// * Parameters must be anonymous: types, tiers, goal ids. Never names,
///   emails, country lists or coordinates. Only `String` and `num` values are
///   forwarded; anything else is dropped.
class AppAnalytics implements IAnalyticsLogger {
  AppAnalytics({
    FirebaseAnalytics? Function()? analytics,
    AnalyticsConsentStore? consentStore,
  }) : _analytics = analytics ?? _defaultAnalytics,
       _consentStore = consentStore ?? AnalyticsConsentStore();

  /// The app's shared instance; [appAnalyticsProvider] returns it, and
  /// `main()` applies the stored consent to it at startup.
  static final instance = AppAnalytics();

  final FirebaseAnalytics? Function() _analytics;
  final AnalyticsConsentStore _consentStore;

  bool _enabled = false;

  /// Whether events are currently forwarded to Firebase.
  bool get isEnabled => _enabled;

  static FirebaseAnalytics? _defaultAnalytics() {
    try {
      return FirebaseAnalytics.instance;
    } catch (_) {
      // No Firebase app (tests, dev entrypoints).
      return null;
    }
  }

  /// Reads the stored consent and applies it to the SDK. Call once at startup
  /// after `Firebase.initializeApp`.
  Future<void> applyStoredConsent() async {
    await _apply(await _consentStore.load());
  }

  /// Records the user's choice and applies it immediately.
  Future<void> setConsent(bool consented) async {
    await _consentStore.save(consented);
    await _apply(consented);
  }

  Future<void> _apply(bool consented) async {
    _enabled = consented;
    try {
      await _analytics()?.setAnalyticsCollectionEnabled(consented);
    } catch (e) {
      debugPrint('[analytics] setAnalyticsCollectionEnabled failed: $e');
    }
  }

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {
    if (!_enabled) return;
    final clean = <String, Object>{
      for (final e in parameters.entries)
        if (e.value is String || e.value is num) e.key: e.value,
    };
    if (kDebugMode) debugPrint('[analytics] $name $clean');
    try {
      await _analytics()?.logEvent(name: name, parameters: clean);
    } catch (e) {
      debugPrint('[analytics] logEvent failed: $e');
    }
  }

  /// Sets an anonymous user property (M343: trip-cycle state, experiment
  /// variants). A no-op without consent, like [logEvent].
  Future<void> setUserProperty(String name, String value) async {
    if (!_enabled) return;
    if (kDebugMode) debugPrint('[analytics] user property $name=$value');
    try {
      await _analytics()?.setUserProperty(name: name, value: value);
    } catch (e) {
      debugPrint('[analytics] setUserProperty failed: $e');
    }
  }
}

// ── Journey / celebration events (ADR-197) ────────────────────────────────────

const kEventJourneyOpen = 'journey_open';
const kEventJourneyNodeTap = 'journey_node_tap';
const kEventJourneyShare = 'journey_share';
const kEventJourneyNextTap = 'journey_next_tap';
const kEventCelebrationShown = 'celebration_shown';
const kEventCelebrationSkipped = 'celebration_skipped';
const kEventJourneySideQuestTap = 'journey_sidequest_tap';

/// Typed helpers for the Journey v2 events. Parameters carry no personal or
/// location data: node *type*, goal *id* (an achievement id such as
/// `countries_10`), celebration *tier*.
class JourneyAnalytics {
  const JourneyAnalytics(this._logger);

  final IAnalyticsLogger _logger;

  Future<void> journeyOpen() => _logger.logEvent(kEventJourneyOpen, const {});

  /// [type] is a `JourneyItem.analyticsType` (trip, milestone, …).
  Future<void> journeyNodeTap(String type) =>
      _logger.logEvent(kEventJourneyNodeTap, {'type': type});

  Future<void> journeyShare() => _logger.logEvent(kEventJourneyShare, const {});

  Future<void> journeyNextTap(String goalId) =>
      _logger.logEvent(kEventJourneyNextTap, {'goal': goalId});

  /// [tier] is `beat` or `moment`.
  Future<void> celebrationShown(String tier) =>
      _logger.logEvent(kEventCelebrationShown, {'tier': tier});

  Future<void> celebrationSkipped(String tier) =>
      _logger.logEvent(kEventCelebrationSkipped, {'tier': tier});

  /// [quest] is `heritage` or `world_leap` (M336).
  Future<void> journeySideQuestTap(String quest) =>
      _logger.logEvent(kEventJourneySideQuestTap, {'quest': quest});
}

// ── Providers ─────────────────────────────────────────────────────────────────

/// The app-wide analytics logger. Disabled until consent.
final appAnalyticsProvider = Provider<AppAnalytics>(
  (_) => AppAnalytics.instance,
);

final journeyAnalyticsProvider = Provider<JourneyAnalytics>(
  (ref) => JourneyAnalytics(ref.watch(appAnalyticsProvider)),
);

/// The user's analytics consent, for the Settings switch.
final analyticsConsentProvider =
    AsyncNotifierProvider<AnalyticsConsentNotifier, bool>(
      AnalyticsConsentNotifier.new,
    );

class AnalyticsConsentNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() => AnalyticsConsentStore().load();

  Future<void> set(bool consented) async {
    state = AsyncData(consented);
    await ref.read(appAnalyticsProvider).setConsent(consented);
    // M343: set the trip-cycle and experiment properties straight away.
    if (consented) {
      await ref.read(journeyExperimentTelemetryProvider).onConsentGranted();
    }
  }
}
