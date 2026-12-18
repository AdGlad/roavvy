import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/notification_service.dart';
import '../../core/providers.dart';
import '../../core/ux_v3_flags.dart';
import 'daily_challenge_service.dart';
import 'daily_challenge_stats.dart';

/// The notification calls [StreakReminder] needs; [NotificationService]
/// implements it, tests pass a fake.
abstract interface class StreakReminderNotifications {
  Future<void> scheduleStreakReminder({required int currentStreak});
  Future<void> cancelStreakReminder();

  /// The kind Heritage reminder (M359): "Today's site is waiting: 5 clues,
  /// 2 minutes" at [at] (local), replacing any pending streak reminder.
  Future<void> scheduleHeritageReminder({required DateTime at});
}

/// The user's answer to the Heritage reminder opt-in (M359). Null until the
/// question has been asked (after the first play, never before).
class HeritageReminderPrefs {
  HeritageReminderPrefs({Future<SharedPreferences> Function()? prefs})
    : _prefs = prefs ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _prefs;

  static const kOptInKey = 'heritage_reminder_opt_in_v1';

  Future<bool?> optIn() async => (await _prefs()).getBool(kOptInKey);

  Future<void> setOptIn(bool value) async =>
      (await _prefs()).setBool(kOptInKey, value);
}

final heritageReminderPrefsProvider = Provider<HeritageReminderPrefs>(
  (_) => HeritageReminderPrefs(),
);

/// Hour (local) of the Heritage reminder (M359).
const int kHeritageReminderHour = 19;

/// Keeps the Daily Challenge reminder in step with play.
///
/// Owned by the challenge feature: [sync] runs on app open/resume and
/// whenever a game ends. It is the ONE place that decides the reminder, so
/// the notification policy (M366) can wrap it.
///
/// - `ux_v3_habit` off (M355 B2): the 8pm "keep your streak" reminder, only
///   while there is a streak and today is unplayed.
/// - `ux_v3_habit` on (M359): opt-in only; fires at 19:00 local on a day that
///   is still unplayed. Playing today cancels today's reminder and moves it
///   to tomorrow 19:00 (tomorrow is unplayed). Never loss copy.
class StreakReminder {
  StreakReminder(
    this._stats, {
    StreakReminderNotifications? notifications,
    DateTime Function() clock = DateTime.now,
    bool Function()? habit,
    HeritageReminderPrefs? prefs,
  }) : _notifications = notifications ?? NotificationService.instance,
       _clock = clock,
       _habit = habit ?? (() => false),
       _prefs = prefs ?? HeritageReminderPrefs();

  final ChallengeStatsService _stats;
  final StreakReminderNotifications _notifications;
  final DateTime Function() _clock;
  final bool Function() _habit;
  final HeritageReminderPrefs _prefs;

  Future<void> sync() async {
    try {
      if (_habit()) {
        await _syncHabit();
        return;
      }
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

  Future<void> _syncHabit() async {
    if (await _prefs.optIn() != true) {
      await _notifications.cancelStreakReminder();
      return;
    }
    final now = _clock();
    final playedToday = await _stats.hasPlayed(todayLocal(now));
    await _notifications.cancelStreakReminder();
    await _notifications.scheduleHeritageReminder(
      at: nextHeritageReminderAt(now: now, playedToday: playedToday),
    );
  }

  /// The next 19:00 (local) on a day that is not yet played: today when
  /// today is unplayed and 19:00 is still ahead, otherwise tomorrow.
  static DateTime nextHeritageReminderAt({
    required DateTime now,
    required bool playedToday,
  }) {
    final today = DateTime(now.year, now.month, now.day, kHeritageReminderHour);
    if (!playedToday && today.isAfter(now)) return today;
    return DateTime(now.year, now.month, now.day + 1, kHeritageReminderHour);
  }
}

final streakReminderProvider = Provider<StreakReminder>(
  (ref) => StreakReminder(
    ref.watch(challengeStatsServiceProvider),
    habit: () => ref.read(uxV3FlagsProvider).habit,
    prefs: ref.watch(heritageReminderPrefsProvider),
  ),
);
