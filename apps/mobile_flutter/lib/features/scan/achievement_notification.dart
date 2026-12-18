import 'package:flutter/widgets.dart';
import 'package:shared_models/shared_models.dart';

import '../../core/notification_service.dart';

/// Posts a notification; [NotificationService.scheduleAchievementUnlock] in
/// the app, a fake in tests.
typedef AchievementNotificationPoster =
    Future<void> Function({
      required String title,
      required String body,
      required int id,
    });

/// First id of the achievement notification range (1000–1999). Ids below are
/// the fixed slots in [NotificationService].
const int kAchievementNotificationIdBase = 1000;

/// One notification for all of [achievementIds], or null when none is known.
({String title, String body})? groupedAchievementNotification(
  List<String> achievementIds,
) {
  final byId = {for (final a in kAchievements) a.id: a};
  final unlocked = [
    for (final id in achievementIds)
      if (byId[id] != null) byId[id]!,
  ];
  if (unlocked.isEmpty) return null;
  if (unlocked.length == 1) {
    return (title: unlocked.first.title, body: unlocked.first.description);
  }
  final names = unlocked.map((a) => a.title).toList();
  final shown = names.take(3).join(', ');
  final more = names.length > 3 ? ' and ${names.length - 3} more' : '';
  return (
    title: '${unlocked.length} achievements unlocked',
    body: '$shown$more.',
  );
}

/// A per-scan notification id, so one scan's notification never replaces
/// another's.
int achievementNotificationId(DateTime now) =>
    kAchievementNotificationIdBase +
    (now.millisecondsSinceEpoch ~/ 1000) % 1000;

/// Notifies about [achievementIds] (M355 B5): nothing while the app is in the
/// foreground (the scan summary already shows them), otherwise ONE grouped
/// notification. Returns true when one was posted.
Future<bool> notifyUnlockedAchievements(
  List<String> achievementIds, {
  AppLifecycleState? lifecycle,
  AchievementNotificationPoster? post,
  DateTime? now,
}) async {
  final state = lifecycle ?? WidgetsBinding.instance.lifecycleState;
  // Null means no lifecycle event yet: the app is starting in the foreground.
  if (state == null || state == AppLifecycleState.resumed) return false;
  final content = groupedAchievementNotification(achievementIds);
  if (content == null) return false;
  // M366: one badge deep-links to that badge; several open the shelf.
  final badgeId = achievementIds.length == 1 ? achievementIds.single : null;
  await (post ??
      ({required String title, required String body, required int id}) =>
          NotificationService.instance.scheduleAchievementUnlock(
            title: title,
            body: body,
            id: id,
            badgeId: badgeId,
          ))(
    title: content.title,
    body: content.body,
    id: achievementNotificationId(now ?? DateTime.now()),
  );
  return true;
}
