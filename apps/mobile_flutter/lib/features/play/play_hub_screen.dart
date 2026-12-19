import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_models/shared_models.dart' show questMonthName;

import '../../core/country_names.dart';
import '../../core/heritage_flags.dart';
import '../../core/providers.dart';
import '../challenge/daily_challenge_screen.dart';
import '../challenge/habit_streak_strip.dart'
    show kHabitFlame, kHabitIce, kHabitGold;
import '../challenge/heritage_naming.dart';
import '../heritage_passport/passport_entry_points.dart';
import '../journey/side_quests.dart';
import '../map/country_profile_screen.dart';
import '../share_card/share_card_sheet.dart';
import '../travel_timeline/trip_detail_sheet.dart';
import '../visits/trip_edit_sheet.dart';
import '../world_leap/presentation/screens/world_leap_lobby_screen.dart';
import 'daily_quests.dart';

/// Deep teal for next steps (UX v3 colour tokens).
const kPlayPrimary = Color(0xFF0F6E66);

/// The Play tab with `ux_v3_habit` on (M360, ADR-199): streak and freezes,
/// today's Heritage site, World Leap, three daily quests and the monthly
/// badge. The Heritage chips on Map and Journey stay as shortcuts.
class PlayHubScreen extends ConsumerWidget {
  const PlayHubScreen({super.key, this.onNavigateToScan});

  /// Starts a scan (the scan quest, for someone with an empty map).
  final VoidCallback? onNavigateToScan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final quests = ref.watch(dailyQuestsProvider);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () async => _refresh(ref),
          child: ListView(
            key: const Key('play_hub_list'),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              const _Header(),
              const SizedBox(height: 16),
              _HeritageCard(
                onTap: () => _push(context, ref, const DailyChallengeScreen()),
              ),
              // M375 (heritage_v2): the Heritage Passport.
              const HeritagePassportHubLink(),
              const SizedBox(height: 12),
              _WorldLeapCard(
                onTap: () => _push(context, ref, const _WorldLeapRoute()),
              ),
              const SizedBox(height: 24),
              Text(
                'Daily quests',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              ...switch (quests) {
                AsyncData(:final value) => [
                  if (value.showMoment) _AllDoneMoment(view: value),
                  for (final q in value.quests)
                    _QuestRow(
                      quest: q,
                      view: value,
                      done: value.done.contains(q),
                      onTap: () => _openQuest(context, ref, q, value),
                    ),
                  const SizedBox(height: 20),
                  _MonthlyBadge(view: value),
                ],
                AsyncError() => [
                  Text(
                    "Today's quests aren't available right now.",
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
                _ => [
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ],
              },
            ],
          ),
        ),
      ),
    );
  }

  static void _refresh(WidgetRef ref) {
    ref.invalidate(dailyQuestsProvider);
    ref.invalidate(dailyChallengeProgressProvider);
    ref.invalidate(challengeAggregateProvider);
    ref.invalidate(worldLeapWeekBestProvider);
    ref.invalidate(worldLeapBestProvider);
  }

  Future<void> _push(BuildContext context, WidgetRef ref, Widget screen) async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => screen));
    _refresh(ref);
  }

  Future<void> _sheet(BuildContext context, WidgetRef ref, Widget sheet) async {
    await showModalBottomSheet<Object?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: sheet is TripDetailSheet ? Colors.transparent : null,
      builder: (_) => sheet,
    );
    _refresh(ref);
  }

  Future<void> _openQuest(
    BuildContext context,
    WidgetRef ref,
    QuestKind quest,
    DailyQuestsView view,
  ) async {
    switch (quest) {
      case QuestKind.heritageChallenge:
        await _push(context, ref, const DailyChallengeScreen());
      case QuestKind.worldLeapRun:
        await _push(context, ref, const _WorldLeapRoute());
      case QuestKind.openMemory:
        final trip = view.memoryTrip;
        if (trip == null) return;
        await _sheet(
          context,
          ref,
          TripDetailSheet(trip: trip, isFirstVisit: false),
        );
      case QuestKind.addTripDates:
        final code = view.undatedCountry;
        if (code == null) return;
        await _sheet(context, ref, TripEditSheet(countryCode: code));
        ref.invalidate(tripListProvider);
      case QuestKind.shareCard:
        await showShareCardSheet(context);
        _refresh(ref);
      case QuestKind.visitCountryPage:
        final code = view.pageCountry;
        if (code == null) return;
        final visits =
            ref.read(effectiveVisitsProvider).valueOrNull ?? const [];
        final visit = visits.where((v) => v.countryCode == code).firstOrNull;
        await _push(
          context,
          ref,
          CountryProfileScreen(isoCode: code, visit: visit),
        );
      case QuestKind.scanPhotos:
        onNavigateToScan?.call();
    }
  }
}

/// Title and subtitle for each quest.
({String title, IconData icon}) questCopy(QuestKind q, DailyQuestsView view) {
  String name(String? code) =>
      code == null ? '' : (kCountryNames[code.toUpperCase()] ?? code);
  return switch (q) {
    QuestKind.heritageChallenge => (
      title: "Play today's Heritage site",
      icon: Icons.account_balance,
    ),
    QuestKind.worldLeapRun => (
      title: 'Play a World Leap run',
      icon: Icons.flight,
    ),
    QuestKind.openMemory => (
      title:
          view.memoryTrip == null
              ? 'Open a memory'
              : 'Open a memory: ${name(view.memoryTrip!.countryCode)} '
                  '${view.memoryTrip!.startedOn.year}',
      icon: Icons.photo_library_outlined,
    ),
    QuestKind.addTripDates => (
      title:
          view.undatedCountry == null
              ? 'Add dates to a trip'
              : 'Add dates to your ${name(view.undatedCountry)} trip',
      icon: Icons.event_outlined,
    ),
    QuestKind.shareCard => (title: 'Share any card', icon: Icons.ios_share),
    QuestKind.visitCountryPage => (
      title:
          view.pageCountry == null
              ? 'Visit a country page'
              : 'Visit your ${name(view.pageCountry)} page',
      icon: Icons.public,
    ),
    QuestKind.scanPhotos => (
      title: 'Scan your photos for countries',
      icon: Icons.travel_explore,
    ),
  };
}

class _Header extends ConsumerWidget {
  const _Header();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final agg = ref.watch(challengeAggregateProvider).valueOrNull;
    final days = agg?.habit?.current ?? agg?.currentStreak ?? 0;
    final freezes = agg?.habit?.freezesHeld ?? 0;
    return Row(
      children: [
        Expanded(
          child: Text(
            'Play',
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        _Chip(
          key: const Key('play_hub_streak'),
          icon: Icons.local_fire_department_rounded,
          iconColor: kHabitFlame,
          label: '$days ${days == 1 ? 'day' : 'days'}',
          semantics: '$days day streak',
        ),
        const SizedBox(width: 8),
        _Chip(
          key: const Key('play_hub_freezes'),
          icon: Icons.ac_unit_rounded,
          iconColor: kHabitIce,
          label: '$freezes',
          semantics: '$freezes streak freeze${freezes == 1 ? '' : 's'}',
        ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.semantics,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String semantics;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      label: semantics,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: iconColor),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

class _GameCard extends StatelessWidget {
  const _GameCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.action,
    required this.onTap,
    this.done = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String action;
  final VoidCallback onTap;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Material(
      color: cs.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: kPlayPrimary.withValues(alpha: 0.12),
                child: Icon(icon, color: kPlayPrimary),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              done
                  ? const Icon(
                    Icons.check_circle,
                    color: kPlayPrimary,
                    size: 28,
                  )
                  : FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: kPlayPrimary,
                      foregroundColor: Colors.white,
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: onTap,
                    child: Text(action),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeritageCard extends ConsumerWidget {
  const _HeritageCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(dailyChallengeProgressProvider).valueOrNull;
    final played = progress != null && (progress.solved || progress.failed);
    return _GameCard(
      key: const Key('play_hub_heritage'),
      icon: Icons.account_balance,
      // M374: one name, "Heritage Daily" (heritage_v2).
      title: heritagePlayHubTitle(v2: ref.watch(heritageV2Provider)),
      subtitle:
          !played
              ? '5 clues · about 2 minutes'
              : progress.solved
              ? 'Solved today · new site tomorrow'
              : 'Played today · it still counts',
      action: 'Play',
      done: played,
      onTap: onTap,
    );
  }
}

class _WorldLeapCard extends ConsumerWidget {
  const _WorldLeapCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final best = ref.watch(worldLeapWeekBestProvider).valueOrNull;
    return _GameCard(
      key: const Key('play_hub_world_leap'),
      icon: Icons.flight,
      title: 'World Leap',
      subtitle:
          best == null
              ? 'Hop the globe, one country at a time'
              : 'Best this week · ${NumberFormat.decimalPattern().format(best)}',
      action: 'Play',
      onTap: onTap,
    );
  }
}

class _QuestRow extends StatelessWidget {
  const _QuestRow({
    required this.quest,
    required this.view,
    required this.done,
    required this.onTap,
  });

  final QuestKind quest;
  final DailyQuestsView view;
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final copy = questCopy(quest, view);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        button: !done,
        label: '${copy.title}${done ? ', done' : ''}',
        excludeSemantics: true,
        child: Material(
          key: Key('play_hub_quest_${quest.name}'),
          color: cs.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: done ? null : onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    copy.icon,
                    color: done ? cs.onSurfaceVariant : kPlayPrimary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      copy.title,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: done ? cs.onSurfaceVariant : null,
                        decoration: done ? TextDecoration.lineThrough : null,
                      ),
                    ),
                  ),
                  Icon(
                    done ? Icons.check_circle : Icons.chevron_right,
                    key: done ? Key('play_hub_quest_done_${quest.name}') : null,
                    color: done ? kPlayPrimary : cs.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// All three done: a small moment, shown once on the hub.
class _AllDoneMoment extends ConsumerStatefulWidget {
  const _AllDoneMoment({required this.view});

  final DailyQuestsView view;

  @override
  ConsumerState<_AllDoneMoment> createState() => _AllDoneMomentState();
}

class _AllDoneMomentState extends ConsumerState<_AllDoneMoment> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(ref.read(questTrackerProvider).markMomentShown());
    });
  }

  @override
  Widget build(BuildContext context) {
    final view = widget.view;
    final xp = view.day.rewardXp;
    final badge = view.day.badgeMonth != null;
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final card = Container(
      key: const Key('play_hub_all_done'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kHabitGold.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kHabitGold, width: 1.5),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.emoji_events_rounded,
            color: Color(0xFF8A6400),
            size: 28,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              [
                'All 3 quests done',
                if (xp > 0) '+$xp XP',
                if (badge) '${questMonthName(view.month)} badge earned',
              ].join(' · '),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
    if (reduceMotion) return card;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.85, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutBack,
      builder: (_, s, child) => Transform.scale(scale: s, child: child),
      child: card,
    );
  }
}

class _MonthlyBadge extends StatelessWidget {
  const _MonthlyBadge({required this.view});

  final DailyQuestsView view;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    const target = QuestEngine.questDaysForMonthlyBadge;
    final days = view.monthQuestDays.clamp(0, target);
    final month = questMonthName(view.month);
    final earned = view.monthBadgeEarned;
    return Container(
      key: const Key('play_hub_monthly_badge'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(
            earned ? Icons.workspace_premium : Icons.workspace_premium_outlined,
            color: earned ? kHabitGold : cs.onSurfaceVariant,
            size: 32,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  earned
                      ? '$month badge earned'
                      : '$month badge · $days of $target quest days',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: days / target,
                    minHeight: 6,
                    color: kHabitGold,
                    backgroundColor: cs.surfaceContainerHighest,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'A quest day is a day you finish all 3.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 12,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The World Leap lobby (a tab screen) as a pushed route with a back button.
class _WorldLeapRoute extends StatelessWidget {
  const _WorldLeapRoute();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: const WorldLeapLobbyScreen(),
    );
  }
}
