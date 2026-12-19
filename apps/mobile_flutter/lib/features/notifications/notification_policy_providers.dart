import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/heritage_flags.dart';
import '../../core/notification_service.dart';
import '../../core/providers.dart';
import '../../core/ux_v3_flags.dart';
import 'notification_policy.dart';
import 'notification_prefs.dart';
import 'scan_nudge_copy.dart';

/// True while the app is open and visible. Null lifecycle means no event yet:
/// the app is starting in the foreground.
bool appIsInForeground() {
  final state = WidgetsBinding.instance.lifecycleState;
  return state == null || state == AppLifecycleState.resumed;
}

/// The one [NotificationPolicy] (M366).
final notificationPolicyProvider = Provider<NotificationPolicy>((ref) {
  final store = ref.read(notificationPrefsStoreProvider);
  return NotificationPolicy(
    sink: NotificationService.instance.sink,
    loadPrefs: store.load,
    isForeground: appIsInForeground,
    scanNudgeCopy: () async {
      final trips = await ref.read(tripListProvider.future);
      return scanNudgeCopy(trips, DateTime.now());
    },
  );
});

/// Attaches the policy to [NotificationService] while `ux_v3_structure` is
/// on (detaches it when off) and re-plans the schedule. Call on app open and
/// resume, before the schedulers run. Never throws.
///
/// [read] is a `WidgetRef.read` or `Ref.read`.
void syncNotificationPolicy(
  T Function<T>(ProviderListenable<T> provider) read,
) {
  try {
    final service = NotificationService.instance;
    // M374: "Heritage Daily" in reminder copy with heritage_v2.
    service.heritageDailyNaming = read(heritageV2Provider);
    final on = read(uxV3FlagsProvider).structure;
    if (!on) {
      service.policy = null;
      return;
    }
    final policy = read(notificationPolicyProvider);
    service.policy = policy;
    policy.reconcile().ignore();
  } catch (_) {
    // Notifications are best effort.
  }
}
