import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/notification_service.dart';
import '../../core/providers.dart';
import 'daily_challenge_service.dart';
import 'daily_challenge_stats.dart';

/// The notification calls [StreakReminder] needs; [NotificationService]
/// implements it, tests pass a fake.
abstract interface class StreakReminderNotifications {
  Future<void> scheduleStreakReminder({required int currentStreak});
  Future<void> cancelStreakReminder();
}

/// Keeps the 8pm "keep your streak alive" reminder in step with the Daily
/// Challenge (M355 B2).
///
/// Owned by the challenge feature rather than the Stats screen: [sync] runs on
/// app open/resume and whenever a game ends. The reminder is scheduled only
/// while there is a streak to lose and today's game has not been played; once
/// today's game ends (solved or failed) it is cancelled.
class StreakReminder {
  StreakReminder(
    this._stats, {
    StreakReminderNotifications? notifications,
    DateTime Function() clock = DateTime.now,
  }) : _notifications = notifications ?? NotificationService.instance,
       _clock = clock;

  final ChallengeStatsService _stats;
  final StreakReminderNotifications _notifications;
  final DateTime Function() _clock;

  Future<void> sync() async {
    try {
      final playedToday = await _stats.hasPlayed(todayLocal(_clock()));
      final streak =
          playedToday ? 0 : (await _stats.loadAggregate()).currentStreak;
      if (streak > 0) {
        await _notifications.scheduleStreakReminder(currentStreak: streak);
      } else {
        await _notifications.cancelStreakReminder();
      }
    } catch (_) {
      // Best-effort: a reminder must never break app start or the game.
    }
  }
}

final streakReminderProvider = Provider<StreakReminder>(
  (ref) => StreakReminder(ref.watch(challengeStatsServiceProvider)),
);
