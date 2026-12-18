import 'package:flutter/widgets.dart';

import '../../core/app_tab.dart';
import '../../core/notification_service.dart';
import '../../core/providers.dart';
import 'daily_quests.dart' show QuestReader;

// One next step back into the app after a game (M361, ADR-199 principle 2):
// Heritage → "See {country} on your map", World Leap → "Back to today's
// quests". Both close the game's routes and switch the shell tab through
// [NotificationService.pendingTab], the shell's existing tab request.

/// Label for the World Leap next step.
const kBackToQuestsLabel = "Back to today's quests";

/// Closes every pushed route and shows the Map tab with the globe turned to
/// [lat], [lng] (the Heritage site, highlighted).
void openMapAt(
  BuildContext context,
  QuestReader read, {
  required double lat,
  required double lng,
}) {
  read(globeTargetProvider.notifier).state = (lat, lng);
  read(challengeSiteHighlightProvider.notifier).state = (lat, lng);
  NotificationService.instance.pendingTab.value = AppTab.map;
  Navigator.of(context).popUntil((r) => r.isFirst);
}

/// Closes every pushed route and shows the Play tab (the Play hub with
/// today's quests when `ux_v3_habit` is on).
void openPlayHub(BuildContext context) {
  NotificationService.instance.pendingTab.value = AppTab.play;
  Navigator.of(context).popUntil((r) => r.isFirst);
}
