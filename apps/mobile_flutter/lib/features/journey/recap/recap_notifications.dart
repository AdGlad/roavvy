import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../../../core/notification_service.dart';
import '../../../core/providers.dart';
import '../year_in_travel_providers.dart' show yearInTravelClockProvider;
import '../year_recap_flags.dart';
import 'recap_season.dart';

/// Schedules (or cancels, with [at] null) one recap notification slot.
typedef RecapNotificationSink =
    Future<void> Function({
      required bool soFar,
      required int year,
      required DateTime? at,
      String title,
      String body,
    });

/// Keeps the Year in Travel notifications in line with the trips (M351,
/// ADR-198 rule 8): 1 December "so far" and, when December added travel,
/// 1 January "updated", both at 09:00 local time. Run on every app open and
/// resume while `year_recap_v2` is on; each run replaces what was scheduled.
///
/// Respects the user's notification settings: when notifications are off it
/// cancels both and schedules nothing, and it never asks for permission.
class RecapNotificationScheduler {
  RecapNotificationScheduler({
    required this.sink,
    required this.notificationsEnabled,
    required this.now,
  });

  final RecapNotificationSink sink;

  /// Whether notifications are allowed (null: unknown, e.g. never asked).
  final Future<bool?> Function() notificationsEnabled;
  final DateTime Function() now;

  /// Re-plans from [trips] and the countries' first-seen dates. Returns the
  /// plan that was scheduled.
  Future<RecapNotificationPlan> refresh(
    List<TripRecord> trips, {
    Iterable<DateTime?> firstSeen = const [],
  }) async {
    var plan = RecapNotificationPlan.of(now(), trips, firstSeen: firstSeen);
    if (await notificationsEnabled() == false) {
      plan = RecapNotificationPlan.none;
    }
    await _apply(true, plan.soFar);
    await _apply(false, plan.updated);
    return plan;
  }

  /// Cancels both slots (flag turned off).
  Future<void> cancelAll() async {
    await _apply(true, null);
    await _apply(false, null);
  }

  Future<void> _apply(bool soFar, RecapNotification? n) => sink(
    soFar: soFar,
    year: n?.year ?? 0,
    at: n?.at,
    title: n?.title ?? '',
    body: n?.body ?? '',
  );
}

final recapNotificationSchedulerProvider = Provider<RecapNotificationScheduler>(
  (ref) => RecapNotificationScheduler(
    sink: NotificationService.instance.scheduleYearRecap,
    notificationsEnabled: NotificationService.instance.notificationsEnabled,
    now: ref.watch(yearInTravelClockProvider),
  ),
);

/// Refreshes the recap notifications from the current trips and visits.
/// With `year_recap_v2` off it does nothing (the legacy Year in Review
/// notification stays with the Map banner). Never throws.
///
/// [read] is a `WidgetRef.read` or `Ref.read`.
Future<void> refreshRecapNotifications(
  T Function<T>(ProviderListenable<T> provider) read,
) async {
  try {
    if (!read(yearRecapV2Provider)) return;
    final trips = await read(tripListProvider.future);
    List<DateTime?> firstSeen = const [];
    try {
      final visits = await read(effectiveVisitsProvider.future);
      firstSeen = [for (final v in visits) v.firstSeen];
    } catch (_) {}
    await read(
      recapNotificationSchedulerProvider,
    ).refresh(trips, firstSeen: firstSeen);
  } catch (_) {
    // Notifications are best effort.
  }
}
