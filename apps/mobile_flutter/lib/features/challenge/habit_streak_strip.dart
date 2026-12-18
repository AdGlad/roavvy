import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_models/shared_models.dart';

import '../../core/notification_service.dart';
import '../celebration/celebration_mode.dart';
import 'streak_reminder.dart';

// Forgiving Heritage streak UI (M359, ux_v3_habit). Colours from the UX v3
// plan: gold for solved days, ice for freezes, primary for next steps.

const kHabitGold = Color(0xFFF5B301);
const kHabitIce = Color(0xFF7CC8F2);
const kHabitFlame = Color(0xFFFF6F00);

/// Copy shown when a freeze covered a missed day in the current run.
const kFreezeKeptStreakCopy = 'Your freeze kept your streak';

/// Flame with the number of days played, the 7-day strip and, when a
/// freeze was used, "Your freeze kept your streak".
class HabitStreakPanel extends StatelessWidget {
  const HabitStreakPanel({super.key, required this.streak});

  final HabitStreakResult streak;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final days = streak.current;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.local_fire_department_rounded,
                color: kHabitFlame,
                size: 28,
              ),
              const SizedBox(width: 6),
              Text(
                '$days',
                key: const Key('habit-streak-days'),
                style: const TextStyle(
                  fontFamily: 'ArchivoBlack',
                  fontSize: 28,
                  height: 1,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  days == 1 ? 'day played' : 'days played',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (streak.freezesHeld > 0)
                Semantics(
                  label:
                      '${streak.freezesHeld} streak freeze'
                      '${streak.freezesHeld == 1 ? '' : 's'} held',
                  child: _IceChip(label: '×${streak.freezesHeld}'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          HabitWeekStrip(days: streak.strip),
          if (streak.freezeKeptStreak) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.ac_unit_rounded, size: 16, color: kHabitIce),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    kFreezeKeptStreakCopy,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Seven days, oldest first: a gold dot for solved days, an ice chip for a
/// freeze, a filled circle for any played day, an outline otherwise.
class HabitWeekStrip extends StatelessWidget {
  const HabitWeekStrip({super.key, required this.days});

  final List<HabitStripDay> days;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [for (final d in days) _DayCell(day: d)],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({required this.day});

  final HabitStripDay day;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final date = DateTime.parse(day.date);
    final label = DateFormat('E').format(date).substring(0, 1);
    final played =
        day.status == HabitDayStatus.solved ||
        day.status == HabitDayStatus.played;
    final Widget mark = switch (day.status) {
      HabitDayStatus.freeze => const Icon(
        Icons.ac_unit_rounded,
        size: 16,
        color: Color(0xFF0B3A52),
      ),
      HabitDayStatus.solved => Container(
        key: Key('habit-gold-${day.date}'),
        width: 10,
        height: 10,
        decoration: const BoxDecoration(
          color: kHabitGold,
          shape: BoxShape.circle,
        ),
      ),
      _ => const SizedBox.shrink(),
    };
    final Color fill = switch (day.status) {
      HabitDayStatus.freeze => kHabitIce,
      _ when played => theme.colorScheme.primary,
      _ => Colors.transparent,
    };
    final Color border = switch (day.status) {
      HabitDayStatus.pending => theme.colorScheme.primary,
      HabitDayStatus.missed => theme.colorScheme.outlineVariant,
      _ => fill,
    };
    final status = switch (day.status) {
      HabitDayStatus.solved => 'played and solved',
      HabitDayStatus.played => 'played',
      HabitDayStatus.freeze => 'covered by a freeze',
      HabitDayStatus.missed => 'not played',
      HabitDayStatus.pending => 'today, not played yet',
    };
    return Semantics(
      label: '${DateFormat('EEEE d MMMM').format(date)}: $status',
      child: Column(
        key: Key('habit-day-${day.date}-${day.status.name}'),
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: fill,
              shape: BoxShape.circle,
              border: Border.all(color: border, width: 2),
            ),
            child: mark,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 12,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _IceChip extends StatelessWidget {
  const _IceChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: kHabitIce,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.ac_unit_rounded, size: 14, color: Color(0xFF0B3A52)),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Color(0xFF0B3A52),
            ),
          ),
        ],
      ),
    );
  }
}

/// Soft haptic when a freeze kept the streak, unless celebrations are off.
void freezeUsedHaptic(WidgetRef ref) {
  if (ref.read(celebrationModeProvider).haptics) {
    HapticFeedback.lightImpact();
  }
}

/// The reminder opt-in, asked once after a game ends (never before the first
/// play). "Remind me" asks for notification permission, then lets
/// [StreakReminder] schedule; "Not now" is remembered too.
class HeritageReminderOptIn extends ConsumerStatefulWidget {
  const HeritageReminderOptIn({super.key, this.requestPermission});

  /// Injectable for tests; defaults to [NotificationService.requestPermission].
  final Future<bool> Function()? requestPermission;

  @override
  ConsumerState<HeritageReminderOptIn> createState() =>
      _HeritageReminderOptInState();
}

class _HeritageReminderOptInState extends ConsumerState<HeritageReminderOptIn> {
  bool? _asked; // null while loading
  bool _done = false;

  @override
  void initState() {
    super.initState();
    ref.read(heritageReminderPrefsProvider).optIn().then((v) {
      if (mounted) setState(() => _asked = v != null);
    });
  }

  Future<void> _answer(bool yes) async {
    var granted = false;
    if (yes) {
      granted =
          await (widget.requestPermission ??
              NotificationService.instance.requestPermission)();
    }
    await ref.read(heritageReminderPrefsProvider).setOptIn(yes && granted);
    await ref.read(streakReminderProvider).sync();
    if (mounted) setState(() => _done = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_asked != false || _done) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Container(
      key: const Key('heritage-reminder-opt-in'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Want a gentle reminder?',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            "At 7pm, only on days you haven't played: "
            '"$kHeritageReminderBody".',
            style: theme.textTheme.bodySmall?.copyWith(fontSize: 13),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => _answer(false),
                child: const Text('Not now'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () => _answer(true),
                child: const Text('Remind me'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
