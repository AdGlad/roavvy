import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../experiments/experiment_service.dart';
import '../notification_service.dart';
import 'app_analytics.dart';

// Trip-cycle user states and the M343 experiment telemetry (ADR-197).
//
// Travel apps are used in bursts around trips, so "daily active" says little.
// The state follows the trip cycle instead and is computed locally from a few
// timestamps kept in shared_preferences (never synced). It reaches Firebase
// only as a user property, and only while analytics consent is on.

/// Analytics user property holding the [TripCycleState].
const kUserPropTripCycle = 'trip_cycle_state';

/// Analytics user property: whether notifications are enabled (`on`/`off`).
const kUserPropNotifications = 'notif_enabled';

const kEventScanCompleted = 'scan_completed';
const kEventAppReturnAfterScan = 'app_return_after_scan';
const kEventNotificationOptOut = 'notification_opt_out';

/// Where a user is in the trip cycle.
enum TripCycleState {
  /// First opened less than [TripCycleTracker.newWindow] ago.
  newUser('new'),

  /// Opened within the last 30 days, with no recent long gap.
  current('current'),

  /// A scan found new trips or countries after a gap of more than 30 days
  /// (since the previous open, or since the previous scan with new finds).
  /// Lasts 30 days from that scan.
  reactivatedAfterTrip('reactivated_after_trip'),

  /// Came back after more than 30 days away and no scan has found anything
  /// new yet. Lasts until such a scan, or 30 days.
  dormantBetweenTrips('dormant_between_trips');

  const TripCycleState(this.value);

  /// The analytics value.
  final String value;
}

/// The timestamps behind [TripCycleState] (all optional).
class TripCycleSnapshot {
  const TripCycleSnapshot({
    this.firstOpen,
    this.lastOpen,
    this.lapsedReturnAt,
    this.reactivatedAt,
    this.lastNewScanAt,
    this.lastScanAt,
    this.returnLoggedForScanAt,
  });

  final DateTime? firstOpen;
  final DateTime? lastOpen;

  /// The open that followed a gap of more than 30 days.
  final DateTime? lapsedReturnAt;

  /// The scan that reactivated the user.
  final DateTime? reactivatedAt;

  /// The last scan that found new trips or countries.
  final DateTime? lastNewScanAt;

  /// The last completed scan (any result), for `app_return_after_scan`.
  final DateTime? lastScanAt;

  /// The [lastScanAt] a return was already logged for.
  final DateTime? returnLoggedForScanAt;
}

/// The state at [now] (pure). Priority: new, reactivated, dormant, current.
TripCycleState tripCycleStateAt(TripCycleSnapshot s, DateTime now) {
  bool within(DateTime? t, Duration d) => t != null && now.difference(t) <= d;
  if (s.firstOpen == null || within(s.firstOpen, TripCycleTracker.newWindow)) {
    return TripCycleState.newUser;
  }
  if (within(s.reactivatedAt, TripCycleTracker.gap)) {
    return TripCycleState.reactivatedAfterTrip;
  }
  if (within(s.lapsedReturnAt, TripCycleTracker.gap)) {
    return TripCycleState.dormantBetweenTrips;
  }
  return TripCycleState.current;
}

/// Persists the minimal trip-cycle timestamps and applies the transitions.
class TripCycleTracker {
  TripCycleTracker({
    Future<SharedPreferences> Function()? prefs,
    DateTime Function()? clock,
  }) : _prefs = prefs ?? SharedPreferences.getInstance,
       _clock = clock ?? DateTime.now;

  final Future<SharedPreferences> Function() _prefs;
  final DateTime Function() _clock;

  /// The trip-cycle gap: longer than this away is "between trips".
  static const gap = Duration(days: 30);

  /// How long a user counts as new after the first open.
  static const newWindow = Duration(days: 7);

  /// The return window for `app_return_after_scan` (the primary metric).
  static const returnWindow = Duration(days: 7);

  /// Opens closer than this to the scan are the same session, not a return.
  static const minReturnDelay = Duration(hours: 1);

  static const kFirstOpen = 'trip_cycle_first_open_v1';
  static const kLastOpen = 'trip_cycle_last_open_v1';
  static const kLapsedReturn = 'trip_cycle_lapsed_return_v1';
  static const kReactivated = 'trip_cycle_reactivated_v1';
  static const kLastNewScan = 'trip_cycle_last_new_scan_v1';
  static const kLastScan = 'trip_cycle_last_scan_v1';
  static const kReturnLogged = 'trip_cycle_return_logged_v1';
  static const kNotifEnabled = 'trip_cycle_notif_enabled_v1';

  /// AppOpenTracker's last-open key (Unix seconds), read once to seed
  /// existing users.
  static const kLegacyLastOpenSeconds = 'appOpen:lastTimestamp';

  DateTime get now => _clock();

  Future<TripCycleSnapshot> load() async {
    final p = await _prefs();
    DateTime? t(String k) {
      final ms = p.getInt(k);
      return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
    }

    return TripCycleSnapshot(
      firstOpen: t(kFirstOpen),
      lastOpen: t(kLastOpen),
      lapsedReturnAt: t(kLapsedReturn),
      reactivatedAt: t(kReactivated),
      lastNewScanAt: t(kLastNewScan),
      lastScanAt: t(kLastScan),
      returnLoggedForScanAt: t(kReturnLogged),
    );
  }

  Future<void> _set(String key, DateTime? value) async {
    final p = await _prefs();
    if (value == null) {
      await p.remove(key);
    } else {
      await p.setInt(key, value.millisecondsSinceEpoch);
    }
  }

  /// Records an app open (cold start or resume). Returns the new state and,
  /// when this open is the first return within [returnWindow] of the last
  /// scan, the whole days since that scan.
  ///
  /// On the first open after upgrading, an existing user's last open comes
  /// from [kLegacyLastOpenSeconds] (AppOpenTracker), so they are not counted
  /// as new. Call this before `AppOpenTracker.recordNow()` overwrites it.
  Future<({TripCycleState state, int? returnDays})> recordOpen() async {
    final at = now;
    final legacySeconds = (await _prefs()).getInt(kLegacyLastOpenSeconds);
    final s = await load();
    var lastOpen = s.lastOpen;
    if (s.firstOpen == null) {
      final legacy =
          legacySeconds == null
              ? null
              : DateTime.fromMillisecondsSinceEpoch(legacySeconds * 1000);
      final seeded = legacy != null && legacy.isBefore(at) ? legacy : null;
      await _set(kFirstOpen, seeded ?? at);
      lastOpen ??= seeded;
    }
    if (lastOpen != null && at.difference(lastOpen) > gap) {
      await _set(kLapsedReturn, at);
    }
    await _set(kLastOpen, at);

    int? returnDays;
    final scan = s.lastScanAt;
    if (scan != null && s.returnLoggedForScanAt != scan) {
      final since = at.difference(scan);
      if (since >= minReturnDelay && since <= returnWindow) {
        returnDays = since.inDays;
        await _set(kReturnLogged, scan);
      }
    }
    return (state: tripCycleStateAt(await load(), at), returnDays: returnDays);
  }

  /// Records a completed scan. [foundNew] is true when it found new trips or
  /// countries.
  Future<TripCycleState> recordScan({required bool foundNew}) async {
    final at = now;
    final s = await load();
    await _set(kLastScan, at);
    if (foundNew) {
      final afterLapse =
          s.lapsedReturnAt != null && at.difference(s.lapsedReturnAt!) <= gap;
      final afterQuiet =
          s.lastNewScanAt != null && at.difference(s.lastNewScanAt!) > gap;
      if (afterLapse || afterQuiet) {
        await _set(kReactivated, at);
        await _set(kLapsedReturn, null);
      }
      await _set(kLastNewScan, at);
    }
    return tripCycleStateAt(await load(), at);
  }

  /// The current state without recording anything.
  Future<TripCycleState> current() async => tripCycleStateAt(await load(), now);

  /// Stores whether notifications are on; returns the previous value.
  Future<bool?> swapNotificationsEnabled(bool enabled) async {
    final p = await _prefs();
    final prev = p.getBool(kNotifEnabled);
    await p.setBool(kNotifEnabled, enabled);
    return prev;
  }
}

/// Sends the M343 telemetry: trip-cycle and experiment user properties,
/// `scan_completed`, `app_return_after_scan` and `notification_opt_out`.
///
/// Everything goes through [AppAnalytics], so with consent off nothing
/// reaches Firebase. The local timestamps are still kept so the state is right
/// once the user opts in.
class JourneyExperimentTelemetry {
  JourneyExperimentTelemetry({
    required AppAnalytics analytics,
    required TripCycleTracker tracker,
    required ExperimentAssignments Function() assignments,
    Future<bool?> Function()? notificationsEnabled,
  }) : _analytics = analytics,
       _tracker = tracker,
       _assignments = assignments,
       _notificationsEnabled = notificationsEnabled;

  final AppAnalytics _analytics;
  final TripCycleTracker _tracker;
  final ExperimentAssignments Function() _assignments;
  final Future<bool?> Function()? _notificationsEnabled;

  /// Call on every app open (cold start and resume).
  Future<void> onAppOpen() async {
    try {
      final r = await _tracker.recordOpen();
      if (r.returnDays != null) {
        await _analytics.logEvent(kEventAppReturnAfterScan, {
          'days': r.returnDays!,
        });
      }
      await _setProperties(r.state);
      await _checkNotifications();
    } catch (_) {}
  }

  /// Call when a scan finishes. [foundNew]: new trips or countries.
  Future<void> onScanCompleted({required bool foundNew}) async {
    try {
      final state = await _tracker.recordScan(foundNew: foundNew);
      // Firebase parameters cannot be bool: 1 / 0.
      await _analytics.logEvent(kEventScanCompleted, {
        'found_new': foundNew ? 1 : 0,
      });
      await _setProperties(state);
    } catch (_) {}
  }

  /// Call after the user turns consent on, so the properties are set at once
  /// rather than on the next open.
  Future<void> onConsentGranted() async {
    try {
      await _setProperties(await _tracker.current());
    } catch (_) {}
  }

  Future<void> _setProperties(TripCycleState state) async {
    await _analytics.setUserProperty(kUserPropTripCycle, state.value);
    for (final e in _assignments().userProperties.entries) {
      await _analytics.setUserProperty(e.key, e.value);
    }
  }

  Future<void> _checkNotifications() async {
    final enabled = await _notificationsEnabled?.call();
    if (enabled == null) return;
    final prev = await _tracker.swapNotificationsEnabled(enabled);
    await _analytics.setUserProperty(
      kUserPropNotifications,
      enabled ? 'on' : 'off',
    );
    if (prev == true && !enabled) {
      await _analytics.logEvent(kEventNotificationOptOut, const {});
    }
  }
}

final tripCycleTrackerProvider = Provider<TripCycleTracker>(
  (_) => TripCycleTracker(),
);

final journeyExperimentTelemetryProvider = Provider<JourneyExperimentTelemetry>(
  (ref) => JourneyExperimentTelemetry(
    analytics: ref.watch(appAnalyticsProvider),
    tracker: ref.watch(tripCycleTrackerProvider),
    assignments: () => ref.read(experimentAssignmentsProvider),
    notificationsEnabled: NotificationService.instance.notificationsEnabled,
  ),
);
