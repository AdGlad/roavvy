import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../features/challenge/heritage_naming.dart';
import '../features/challenge/streak_reminder.dart';
import '../features/notifications/notification_kind.dart';
import '../features/notifications/notification_policy.dart';
import '../features/notifications/scan_nudge_copy.dart';
import 'app_tab.dart';

// Tabs are addressed by name (ADR-052, ADR-180): payloads are `tab:<name>`,
// and MainShell resolves a hidden tab (Shop with commerce off) to Map.
// Scan is not a tab; nudges open Map, where the Scan button lives.
const AppTab _kStatsTab = AppTab.stats;
const AppTab _kScanTab = AppTab.map;

const int _kNudgeNotificationId = 0;
const int _kAchievementNotificationId = 1;
const int _kMemoryPulseNotificationId = 2;
const int _kYearInReviewNotificationId = 3;
const int _kExclusiveDesignNotificationId = 4;
const int _kStreakReminderNotificationId = 5;

/// "Your {year} in Travel… so far" on 1 December (M351). The 1 January
/// "updated" notification reuses [_kYearInReviewNotificationId], so it
/// replaces the legacy Year in Review one.
const int _kYearRecapSoFarNotificationId = 6;

/// "Send a test" (M366).
const int _kTestNotificationId = 7;

/// Order update notifications (M366): 3000-3999.
const int kOrderNotificationIdBase = 3000;
const AppTab _kShopTab = AppTab.shop;

/// Payload of the streak reminder: opens the Daily Challenge (M355 B2).
const String kDailyChallengePayload = 'challenge:daily';

/// Body of the kind Heritage reminder (M359). Never loss copy.
const String kHeritageReminderBody =
    "Today's site is waiting: 5 clues, 2 minutes";

/// Base ID for the memory pulse batch (IDs 200–263, max 64 slots).
const int _kMemoryPulseBatchBase = 200;
const int _kMemoryPulseBatchSize =
    64; // iOS allows up to 64 scheduled local notifications per app.

/// Android notification channel shared by every Roavvy local notification.
/// (iOS has no channels; Android 8+ requires one.)
const AndroidNotificationDetails _kAndroidDetails = AndroidNotificationDetails(
  'roavvy_general',
  'Roavvy',
  channelDescription: 'Achievements, travel memories and reminders',
);

/// Singleton service for local push notifications (ADR-056).
///
/// Schedules:
/// - An immediate notification when an achievement is unlocked (tapping
///   navigates to the Stats tab).
/// - A 30-day nudge after each scan completes (tapping navigates to Scan tab).
///
/// All public methods are no-ops when [init] has not been called, which keeps
/// widget tests safe without needing to mock the plugin.
class NotificationService implements StreakReminderNotifications {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  final _plugin = FlutterLocalNotificationsPlugin();

  /// Emits the tab to switch to when a notification is tapped.
  /// [MainShell] adds a listener in [State.initState].
  final ValueNotifier<AppTab?> pendingTab = ValueNotifier(null);

  /// Emits the tripId of a memory pulse notification tapped by the user.
  /// [_MemoryPulseSection] on the map screen listens to this (M91, ADR-136).
  final ValueNotifier<String?> pendingMemoryTripId = ValueNotifier(null);

  /// Emits the country code when a memory pulse notification is tapped.
  /// [MainShell] listens to this and navigates to [CountryDetailSheet].
  final ValueNotifier<String?> pendingMemoryCountryCode = ValueNotifier(null);

  /// Emits the review year when a Year in Review notification is tapped.
  /// [_YearInReviewBanner] on the map screen listens to this (M94, ADR-139);
  /// with `year_recap_v2` on, [MainShell] handles it instead and opens the
  /// Year in Travel recap (M345, ADR-198).
  final ValueNotifier<int?> pendingYearInReviewYear = ValueNotifier(null);

  /// Set when the streak reminder is tapped; [MainShell] opens the Daily
  /// Challenge (M355 B2).
  final ValueNotifier<bool> pendingDailyChallenge = ValueNotifier(false);

  /// Emits the badge id (empty: the shelf) when an achievement notification
  /// is tapped (M366). [MainShell] switches to Stats; with `ux_v3_progress`
  /// on, `BadgesHost` (M363) then opens the Badges screen focused on it.
  final ValueNotifier<String?> pendingBadgeId = ValueNotifier(null);

  /// Emits the order id (empty: the list) when an order update is tapped.
  final ValueNotifier<String?> pendingOrderId = ValueNotifier(null);

  /// Set when a scan nudge with the M366 payload is tapped.
  final ValueNotifier<bool> pendingScan = ValueNotifier(false);

  /// M366: with `ux_v3_structure` on, every scheduler below goes through this
  /// policy (settings, quiet hours, one a day, foreground, deep links). Null:
  /// today's behaviour. Set by `syncNotificationPolicy`.
  NotificationPolicy? policy;

  /// M374: with `heritage_v2` on, Heritage reminders say "Heritage Daily".
  /// Set by `syncNotificationPolicy`.
  bool heritageDailyNaming = false;

  /// The OS side of [policy].
  late final NotificationSink sink = _PluginSink(this);

  bool _initialized = false;

  /// Initialises the plugin. Must be called once in [main] before [runApp].
  Future<void> init() async {
    if (kIsWeb) return;
    if (_initialized) return;
    _initialized = true;

    const iosSettings = DarwinInitializationSettings(
      // Permissions are requested explicitly via [requestPermission].
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    await _plugin.initialize(
      const InitializationSettings(
        // Android requires its own settings or initialize() throws.
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: iosSettings,
      ),
      onDidReceiveNotificationResponse: _onTap,
    );
  }

  void _onTap(NotificationResponse response) => handlePayload(response.payload);

  /// Routes a tapped notification's [payload] to the matching pending value.
  @visibleForTesting
  void handlePayload(String? payload) {
    if (payload == null) return;
    if (payload.startsWith('tab:')) {
      final tab = AppTab.fromPayload(payload);
      if (tab != null) pendingTab.value = tab;
    } else if (payload.startsWith('memoryPulse:country:')) {
      // New format (M118): "memoryPulse:country:XX"
      pendingMemoryCountryCode.value = payload.substring(20);
    } else if (payload.startsWith('memoryPulse:')) {
      // Legacy format: "memoryPulse:{tripId}" — map tab fallback.
      pendingMemoryTripId.value = payload.substring(12);
    } else if (payload.startsWith('yearInReview:')) {
      final year = int.tryParse(payload.substring(13));
      if (year != null) pendingYearInReviewYear.value = year;
    } else if (payload == kDailyChallengePayload) {
      pendingDailyChallenge.value = true;
    } else if (payload == ScanTarget.kPayload) {
      pendingScan.value = true;
    } else if (payload.startsWith(BadgeTarget.kPrefix)) {
      pendingTab.value = AppTab.stats;
      pendingBadgeId.value = payload.substring(BadgeTarget.kPrefix.length);
    } else if (payload.startsWith(OrderTarget.kPrefix)) {
      pendingOrderId.value = payload.substring(OrderTarget.kPrefix.length);
    }
  }

  /// Routes the payload that cold-started the app when it uses an M366 deep
  /// link (scan, badge, order). Returns true when it did.
  Future<bool> routeLaunchDeepLink() async {
    if (!_initialized) return false;
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details == null || !details.didNotificationLaunchApp) return false;
    final payload = details.notificationResponse?.payload;
    final target = NotificationTarget.fromPayload(payload);
    if (target is ScanTarget ||
        target is BadgeTarget ||
        target is OrderTarget) {
      handlePayload(payload);
      return true;
    }
    return false;
  }

  /// Sends a sample notification in a few seconds, shown even while the app
  /// is open (Notifications settings, "Send a test"). Bypasses the policy.
  Future<void> sendTest() async {
    if (!_initialized) return;
    await _plugin.zonedSchedule(
      _kTestNotificationId,
      'Two years ago today: Kyoto',
      'This is how Roavvy notifications look.',
      tz.TZDateTime.now(tz.local).add(const Duration(seconds: 5)),
      const NotificationDetails(
        android: _kAndroidDetails,
        iOS: DarwinNotificationDetails(),
      ),
      payload: 'tab:map',
      androidScheduleMode: AndroidScheduleMode.inexact,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  /// M366: the order update notification ("Your tee has shipped"). Only sent
  /// through the policy (Shop switch); a no-op with `ux_v3_structure` off.
  Future<void> notifyOrderUpdate({
    required String orderId,
    required String title,
    required String body,
  }) async {
    final p = policy;
    if (!_initialized || p == null) return;
    await p.notify(
      NotificationRequest(
        id: kOrderNotificationIdBase + orderId.hashCode.abs() % 1000,
        kind: NotificationKind.orderUpdate,
        title: title,
        body: body,
        target: OrderTarget(orderId),
      ),
    );
  }

  /// True if the streak reminder cold-started the app (M355 B2).
  Future<bool> getLaunchOpensDailyChallenge() async {
    if (!_initialized) return false;
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details == null || !details.didNotificationLaunchApp) return false;
    return details.notificationResponse?.payload == kDailyChallengePayload;
  }

  /// Returns the tab named in the notification that cold-started the app, or
  /// null if the app was not launched from a notification.
  Future<AppTab?> getLaunchTab() async {
    if (!_initialized) return null;
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details == null || !details.didNotificationLaunchApp) return null;
    final payload = details.notificationResponse?.payload;
    return AppTab.fromPayload(payload);
  }

  /// Returns the review year if a Year in Review notification cold-started the
  /// app, or null otherwise (M94, ADR-139).
  Future<int?> getLaunchYearInReviewYear() async {
    if (!_initialized) return null;
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details == null || !details.didNotificationLaunchApp) return null;
    final payload = details.notificationResponse?.payload;
    if (payload == null || !payload.startsWith('yearInReview:')) return null;
    return int.tryParse(payload.substring(13));
  }

  /// Returns the tripId if a legacy memory pulse notification cold-started the
  /// app, or null otherwise (M91, ADR-136).
  Future<String?> getLaunchMemoryTripId() async {
    if (!_initialized) return null;
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details == null || !details.didNotificationLaunchApp) return null;
    final payload = details.notificationResponse?.payload;
    if (payload == null || !payload.startsWith('memoryPulse:')) return null;
    if (payload.startsWith('memoryPulse:country:'))
      return null; // handled separately
    return payload.substring(12);
  }

  /// Returns the country code if a memory pulse notification cold-started the
  /// app with the new "memoryPulse:country:XX" format, or null otherwise (M118).
  Future<String?> getLaunchMemoryCountryCode() async {
    if (!_initialized) return null;
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details == null || !details.didNotificationLaunchApp) return null;
    final payload = details.notificationResponse?.payload;
    if (payload == null || !payload.startsWith('memoryPulse:country:'))
      return null;
    return payload.substring(20);
  }

  /// Requests notification permission from iOS. Returns true if granted.
  /// Call once, after the first successful scan (ADR-056).
  Future<bool> requestPermission() async {
    if (!_initialized) return false;
    final android =
        _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
    if (android != null) {
      // Android 13+ runtime POST_NOTIFICATIONS prompt; older: always true.
      return await android.requestNotificationsPermission() ?? false;
    }
    final impl =
        _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
    if (impl == null) return false;
    final granted = await impl.requestPermissions(
      alert: true,
      badge: true,
      sound: true,
    );
    return granted ?? false;
  }

  /// Returns true if the system permission status is no longer undetermined
  /// (i.e. the user has already been prompted — granted or denied).
  Future<bool> hasRequestedPermission() async {
    if (!_initialized) return false;
    final android =
        _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
    if (android != null) {
      // Android cannot report "never asked"; treat enabled as already asked
      // so the prompt is only shown while notifications are off.
      return await android.areNotificationsEnabled() ?? false;
    }
    final impl =
        _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
    if (impl == null) return false;
    final settings = await impl.checkPermissions();
    // isEnabled is null only when status is truly undetermined (never asked).
    return settings?.isEnabled != null;
  }

  /// Whether notifications are currently allowed, or null when unknown (not
  /// initialised, never asked on iOS). Used for the M343 opt-out guard rail.
  Future<bool?> notificationsEnabled() async {
    if (!_initialized) return null;
    try {
      final android =
          _plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >();
      if (android != null) return await android.areNotificationsEnabled();
      final impl =
          _plugin
              .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin
              >();
      return (await impl?.checkPermissions())?.isEnabled;
    } catch (_) {
      return null;
    }
  }

  /// Fires an immediate local notification for achievement unlocks.
  /// Tapping it switches to the Stats tab.
  ///
  /// M355 B5: callers post ONE grouped notification per scan with its own
  /// [id] (see `notifyUnlockedAchievements`), so a later scan's notification
  /// no longer replaces an earlier one. All share one thread/group.
  Future<void> scheduleAchievementUnlock({
    required String title,
    required String body,
    int id = _kAchievementNotificationId,
    String? badgeId,
  }) async {
    if (!_initialized) return;
    final p = policy;
    if (p != null) {
      await p.notify(
        NotificationRequest(
          id: id,
          kind: NotificationKind.achievement,
          title: title,
          body: body,
          target: BadgeTarget(badgeId),
          thread: 'achievements',
        ),
      );
      return;
    }
    await _plugin.show(
      id,
      title,
      body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'roavvy_general',
          'Roavvy',
          channelDescription: 'Achievements, travel memories and reminders',
          groupKey: 'roavvy_achievements',
        ),
        iOS: DarwinNotificationDetails(threadIdentifier: 'achievements'),
      ),
      payload: _kStatsTab.payload,
    );
  }

  /// Fires an immediate notification when an exclusive merch design unlocks
  /// after a scan (M144). Tapping switches to the Shop tab.
  ///
  /// Callers must only call this when commerce is on (ADR-180); with commerce
  /// off there is no Shop and nothing to design, and the scan skips it.
  ///
  /// Uses a single notification slot — only the most recent exclusive unlock
  /// is kept if multiple designs unlock in the same scan.
  Future<void> notifyExclusiveDesignUnlocked({
    required String designLabel,
  }) async {
    if (!_initialized) return;
    // M366: no promotions; Shop notifications are order updates only.
    if (policy != null) return;
    await _plugin.show(
      _kExclusiveDesignNotificationId,
      'New exclusive design unlocked!',
      'Design your "$designLabel" shirt now.',
      const NotificationDetails(
        android: _kAndroidDetails,
        iOS: DarwinNotificationDetails(),
      ),
      payload: _kShopTab.payload,
    );
  }

  /// Cancels any existing memory pulse notification and schedules a new one
  /// at [deliverAt] (9:00 AM local time on the anniversary date).
  ///
  /// Tapping the notification sets [pendingMemoryTripId] via `_onTap`
  /// (payload `memoryPulse:{tripId}`). Used by [MemoryPulseService] (M91).
  Future<void> scheduleMemoryPulse({
    required String title,
    required String body,
    required String tripId,
    required DateTime deliverAt,
  }) async {
    if (!_initialized) return;
    await _plugin.cancel(_kMemoryPulseNotificationId);
    await _plugin.zonedSchedule(
      _kMemoryPulseNotificationId,
      title,
      body,
      tz.TZDateTime.from(deliverAt, tz.local),
      const NotificationDetails(
        android: _kAndroidDetails,
        iOS: DarwinNotificationDetails(),
      ),
      payload: 'memoryPulse:$tripId',
      androidScheduleMode: AndroidScheduleMode.inexact,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  /// Replaces the entire anniversary notification batch with [anniversaries].
  ///
  /// Each entry is a (deliverAt, countryCode) pair. Up to
  /// [_kMemoryPulseBatchSize] entries are scheduled using IDs
  /// [_kMemoryPulseBatchBase] … [_kMemoryPulseBatchBase + batchSize - 1].
  ///
  /// Tapping any of these switches to the country detail screen via
  /// `pendingMemoryCountryCode` (payload `memoryPulse:country:XX`). (M118)
  Future<void> scheduleMemoryPulseBatch(
    List<({DateTime deliverAt, String countryCode, String title, String body})>
    anniversaries,
  ) async {
    if (!_initialized) return;
    final p = policy;
    if (p != null) {
      final slots = anniversaries.take(_kMemoryPulseBatchSize).toList();
      await p.replaceKind(
        NotificationKind.memory,
        [
          for (var i = 0; i < slots.length; i++)
            NotificationRequest(
              id: _kMemoryPulseBatchBase + i,
              kind: NotificationKind.memory,
              title: slots[i].title,
              body: slots[i].body,
              at: slots[i].deliverAt,
              target: CountryTarget(slots[i].countryCode),
            ),
        ],
        clearIds: [
          _kMemoryPulseNotificationId,
          for (var i = 0; i < _kMemoryPulseBatchSize; i++)
            _kMemoryPulseBatchBase + i,
        ],
      );
      return;
    }

    // Cancel all existing batch slots.
    for (var i = 0; i < _kMemoryPulseBatchSize; i++) {
      await _plugin.cancel(_kMemoryPulseBatchBase + i);
    }

    final slots = anniversaries.take(_kMemoryPulseBatchSize).toList();
    for (var i = 0; i < slots.length; i++) {
      final a = slots[i];
      await _plugin.zonedSchedule(
        _kMemoryPulseBatchBase + i,
        a.title,
        a.body,
        tz.TZDateTime.from(a.deliverAt, tz.local),
        const NotificationDetails(
          android: _kAndroidDetails,
          iOS: DarwinNotificationDetails(
            interruptionLevel: InterruptionLevel.active,
          ),
        ),
        payload: 'memoryPulse:country:${a.countryCode}',
        androidScheduleMode: AndroidScheduleMode.inexact,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    }
  }

  /// Cancels any existing Year in Review notification and schedules a new one
  /// for January 1st [forYear] at 9:00 AM UTC. Tapping it sets
  /// [pendingYearInReviewYear] to the review year (forYear - 1). (M94, ADR-139)
  Future<void> scheduleYearInReview({required int forYear}) async {
    if (!_initialized) return;
    final deliverAt = DateTime.utc(forYear, 1, 1, 9, 0, 0);
    final reviewYear = forYear - 1;
    final p = policy;
    if (p != null) {
      if (deliverAt.isBefore(DateTime.now().toUtc())) {
        await p.cancel(_kYearInReviewNotificationId);
        return;
      }
      await p.schedule(
        NotificationRequest(
          id: _kYearInReviewNotificationId,
          kind: NotificationKind.recap,
          title: 'Your $reviewYear in Travel is ready 🌍',
          body: 'See every country, trip, and highlight from last year.',
          at: deliverAt.toLocal(),
          target: RecapTarget(reviewYear),
        ),
      );
      return;
    }
    await _plugin.cancel(_kYearInReviewNotificationId);
    if (deliverAt.isBefore(DateTime.now().toUtc())) return;
    await _plugin.zonedSchedule(
      _kYearInReviewNotificationId,
      'Your $reviewYear in Travel is ready 🌍',
      'See every country, trip, and highlight from last year.',
      tz.TZDateTime.from(deliverAt, tz.local),
      const NotificationDetails(
        android: _kAndroidDetails,
        iOS: DarwinNotificationDetails(),
      ),
      payload: 'yearInReview:$reviewYear',
      androidScheduleMode: AndroidScheduleMode.inexact,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  /// Schedules (or, with [at] null, cancels) a Year in Travel notification
  /// (M351, ADR-198 rule 8). [soFar] picks the 1 December "so far" slot,
  /// else the 1 January "updated" slot. [at] is local wall-clock time, so
  /// 09:00 means 09:00 wherever the user is. Tapping opens the recap for
  /// [year] (payload `yearInReview:{year}`). Never asks for permission.
  Future<void> scheduleYearRecap({
    required bool soFar,
    required int year,
    required DateTime? at,
    String title = '',
    String body = '',
  }) async {
    if (!_initialized) return;
    final id =
        soFar ? _kYearRecapSoFarNotificationId : _kYearInReviewNotificationId;
    final p = policy;
    if (p != null) {
      if (at == null || !at.isAfter(DateTime.now())) {
        await p.cancel(id);
        return;
      }
      await p.schedule(
        NotificationRequest(
          id: id,
          kind: NotificationKind.recap,
          title: title,
          body: body,
          at: at,
          target: RecapTarget(year),
        ),
      );
      return;
    }
    await _plugin.cancel(id);
    if (at == null || !at.isAfter(DateTime.now())) return;
    await _plugin.zonedSchedule(
      id,
      title,
      body,
      tz.TZDateTime.from(at, tz.local),
      const NotificationDetails(
        android: _kAndroidDetails,
        iOS: DarwinNotificationDetails(),
      ),
      payload: 'yearInReview:$year',
      androidScheduleMode: AndroidScheduleMode.inexact,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  /// Schedules a streak-at-risk reminder for 8pm today, replacing any pending
  /// one. Pass [currentStreak] so the message is personalised. Driven by
  /// [StreakReminder] (M355 B2), which cancels it once today is played.
  /// Tapping it opens the Daily Challenge.
  /// No-op if [currentStreak] is 0 or the 8pm window has already passed today.
  @override
  Future<void> scheduleStreakReminder({required int currentStreak}) async {
    if (!_initialized) return;
    if (currentStreak <= 0) return;
    final now = DateTime.now();
    final target = DateTime(now.year, now.month, now.day, 20, 0);
    final p = policy;
    if (p != null) {
      if (!target.isAfter(now)) {
        await p.cancel(_kStreakReminderNotificationId);
        return;
      }
      await p.schedule(
        NotificationRequest(
          id: _kStreakReminderNotificationId,
          kind: NotificationKind.challenge,
          title: 'Keep your $currentStreak-day streak alive!',
          body: heritageStreakReminderBody(v2: heritageDailyNaming),
          at: target,
          target: const ChallengeTarget(),
          timeSensitive: true,
        ),
      );
      return;
    }
    await _plugin.cancel(_kStreakReminderNotificationId);
    if (!target.isAfter(now)) return; // window already passed
    await _plugin.zonedSchedule(
      _kStreakReminderNotificationId,
      'Keep your $currentStreak-day streak alive!',
      heritageStreakReminderBody(v2: heritageDailyNaming),
      tz.TZDateTime.from(target, tz.local),
      const NotificationDetails(
        android: _kAndroidDetails,
        iOS: DarwinNotificationDetails(
          interruptionLevel: InterruptionLevel.timeSensitive,
        ),
      ),
      payload: kDailyChallengePayload,
      androidScheduleMode: AndroidScheduleMode.inexact,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  /// The kind Heritage reminder (M359, `ux_v3_habit`): scheduled by
  /// [StreakReminder] only after the user opted in, for a day not yet
  /// played. Shares the streak reminder id, so either replaces the other.
  @override
  Future<void> scheduleHeritageReminder({required DateTime at}) async {
    if (!_initialized) return;
    final p = policy;
    if (p != null) {
      // M366: the challenge type, quiet hours, 1/day and foreground rules.
      await p.schedule(
        NotificationRequest(
          id: _kStreakReminderNotificationId,
          kind: NotificationKind.challenge,
          title: heritageGameName(v2: heritageDailyNaming),
          body: kHeritageReminderBody,
          at: at,
          target: const ChallengeTarget(),
        ),
      );
      return;
    }
    await _plugin.cancel(_kStreakReminderNotificationId);
    if (!at.isAfter(DateTime.now())) return;
    await _plugin.zonedSchedule(
      _kStreakReminderNotificationId,
      heritageGameName(v2: heritageDailyNaming),
      kHeritageReminderBody,
      tz.TZDateTime.from(at, tz.local),
      const NotificationDetails(
        android: _kAndroidDetails,
        iOS: DarwinNotificationDetails(),
      ),
      payload: kDailyChallengePayload,
      androidScheduleMode: AndroidScheduleMode.inexact,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  /// Cancels the streak reminder (today's challenge played, or no streak).
  @override
  Future<void> cancelStreakReminder() async {
    if (!_initialized) return;
    final p = policy;
    if (p != null) return p.cancel(_kStreakReminderNotificationId);
    await _plugin.cancel(_kStreakReminderNotificationId);
  }

  /// Cancels any pending scan nudge and schedules a new one 30 days from now.
  /// Tapping it navigates to the Map tab where the Scan button lives.
  Future<void> scheduleNudge() async {
    if (!_initialized) return;
    final p = policy;
    if (p != null) {
      // M366: personal copy from the last trip, late morning in 30 days.
      var copy = kGenericScanNudge;
      try {
        final load = p.scanNudgeCopy;
        if (load != null) copy = await load();
      } catch (_) {}
      final now = p.now();
      await p.schedule(
        NotificationRequest(
          id: _kNudgeNotificationId,
          kind: NotificationKind.scanNudge,
          title: copy.title,
          body: copy.body,
          at: DateTime(now.year, now.month, now.day + 30, 11),
          target: const ScanTarget(),
        ),
      );
      return;
    }
    await _plugin.cancel(_kNudgeNotificationId);
    await _plugin.zonedSchedule(
      _kNudgeNotificationId,
      'Time to explore',
      'Scan your recent photos to discover new countries.',
      tz.TZDateTime.now(tz.UTC).add(const Duration(days: 30)),
      const NotificationDetails(
        android: _kAndroidDetails,
        iOS: DarwinNotificationDetails(),
      ),
      payload: _kScanTab.payload,
      androidScheduleMode: AndroidScheduleMode.inexact,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }
}

/// [NotificationPolicy]'s OS side (M366).
class _PluginSink implements NotificationSink {
  _PluginSink(this._s);
  final NotificationService _s;

  NotificationDetails _details(NotificationRequest r, {required bool shown}) =>
      NotificationDetails(
        android: AndroidNotificationDetails(
          'roavvy_general',
          'Roavvy',
          channelDescription: 'Achievements, travel memories and reminders',
          groupKey: r.thread == null ? null : 'roavvy_${r.thread}',
        ),
        iOS: DarwinNotificationDetails(
          threadIdentifier: r.thread,
          interruptionLevel:
              r.timeSensitive
                  ? InterruptionLevel.timeSensitive
                  : InterruptionLevel.active,
          // Scheduled ones must not appear while the app is open.
          presentAlert: shown ? null : false,
          presentBanner: shown ? null : false,
          presentList: shown ? null : false,
          presentSound: shown ? null : false,
        ),
      );

  @override
  Future<void> show(NotificationRequest r) async {
    if (!_s._initialized) return;
    await _s._plugin.show(
      r.id,
      r.title,
      r.body,
      _details(r, shown: true),
      payload: r.payload,
    );
  }

  @override
  Future<void> schedule(NotificationRequest r, DateTime at) async {
    if (!_s._initialized) return;
    await _s._plugin.zonedSchedule(
      r.id,
      r.title,
      r.body,
      tz.TZDateTime.from(at, tz.local),
      _details(r, shown: false),
      payload: r.payload,
      androidScheduleMode: AndroidScheduleMode.inexact,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  @override
  Future<void> cancel(int id) async {
    if (!_s._initialized) return;
    await _s._plugin.cancel(id);
  }
}
