import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_models/shared_models.dart';

import '../../../core/heritage_flags.dart';
import '../../../core/providers.dart';
import '../daily_challenge_screen.dart';
import '../heritage_naming.dart';
import '../heritage_result_widgets.dart' show kHeritageStarGold;
import 'practice_providers.dart';

// The practice archive (M377, ADR-200, flag `heritage_v2`): Heritage Daily
// days the user missed, each shown by date and difficulty only (no
// spoilers), played with the daily's own screen in practice mode.

/// "Practice never changes your streak." — the list's promise.
const kPracticeSubtitle =
    'Play $kHeritageDailyName days you missed. Earn stars and passport '
    'stamps. Practice never changes your streak.';

/// "Tue 15 Dec".
String practiceDateLabel(String date) =>
    DateFormat('EEE d MMM').format(DateTime.parse(date));

/// "Easy" / "Medium" / "Hard".
String practiceDifficultyLabel(String tier) =>
    tier.isEmpty ? 'Medium' : '${tier[0].toUpperCase()}${tier.substring(1)}';

/// Opens the practice list.
Future<void> openHeritagePractice(BuildContext context) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        settings: const RouteSettings(name: PracticeScreen.routeName),
        builder: (_) => const PracticeScreen(),
      ),
    );

/// Opens [date] as a practice game.
Future<void> openPracticeDay(BuildContext context, String date) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        settings: const RouteSettings(name: PracticeChallengeScope.routeName),
        builder: (_) => PracticeChallengeScope(date: date),
      ),
    );

/// The daily game screen playing a past [date] as practice: the same
/// [DailyChallengeScreen], with the game notifier swapped for the practice
/// one and [challengePracticeDateProvider] set.
class PracticeChallengeScope extends StatelessWidget {
  const PracticeChallengeScope({super.key, required this.date});

  static const routeName = '/heritage-practice-day';

  final String date;

  @override
  Widget build(BuildContext context) => ProviderScope(
    overrides: [
      challengePracticeDateProvider.overrideWithValue(date),
      dailyChallengeNotifierProvider.overrideWith(
        (ref) => createPracticeChallengeNotifier(ref, date),
      ),
    ],
    child: const DailyChallengeScreen(),
  );
}

/// AppBar action that opens the practice list. Nothing with `heritage_v2`
/// off.
class PracticeEntryButton extends ConsumerWidget {
  const PracticeEntryButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(heritageV2Provider)) return const SizedBox.shrink();
    return TextButton.icon(
      key: const Key('heritage-practice-entry'),
      onPressed: () => openHeritagePractice(context),
      icon: const Icon(Icons.history_edu_rounded),
      label: const Text('Practice'),
    );
  }
}

/// Practice results on the stats screen, apart from the daily figures
/// (which never include practice). Tapping opens the list. Nothing with
/// `heritage_v2` off.
class PracticeStatsCard extends ConsumerWidget {
  const PracticeStatsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(heritageV2Provider)) return const SizedBox.shrink();
    final agg = ref.watch(challengeAggregateProvider).valueOrNull;
    final played = agg?.practicePlayed ?? 0;
    final theme = Theme.of(context);
    final summary =
        played == 0
            ? 'Play days you missed for stars and stamps.'
            : '$played day${played == 1 ? '' : 's'} · '
                '${agg!.practiceSolved} solved · ${agg.practiceStars} ★';
    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: const Key('heritage-practice-stats'),
        borderRadius: BorderRadius.circular(14),
        onTap: () => openHeritagePractice(context),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(Icons.history_edu_rounded, color: theme.colorScheme.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Practice',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      summary,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      'Not counted in your streak or win rate.',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}

/// The practice list.
class PracticeScreen extends ConsumerStatefulWidget {
  const PracticeScreen({super.key});

  static const routeName = '/heritage-practice';

  @override
  ConsumerState<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends ConsumerState<PracticeScreen> {
  Future<void> _open(PracticeDay day) async {
    await openPracticeDay(context, day.date);
    if (mounted) ref.invalidate(practiceLocalStateProvider);
  }

  @override
  Widget build(BuildContext context) {
    final days = ref.watch(practiceDaysProvider);
    final list = ref.watch(practiceListControllerProvider);
    final theme = Theme.of(context);
    final firstLoad = list.pagesLoaded == 0;

    Widget body;
    if (days == null || (firstLoad && list.loading)) {
      body = const Center(child: CircularProgressIndicator());
    } else if (firstLoad && list.failed) {
      body = _Message(
        text: "Couldn't load past days. Check your connection.",
        action: TextButton(
          onPressed:
              () =>
                  ref
                      .read(practiceListControllerProvider.notifier)
                      .loadNextPage(),
          child: const Text('Try again'),
        ),
      );
    } else {
      body = ListView(
        key: const Key('practice-list'),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text(
            kPracticeSubtitle,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          if (days.isEmpty && !list.hasMore)
            const _Message(text: "No missed days. You've played them all!"),
          if (days.isEmpty && list.hasMore)
            const _Message(text: 'No missed days in the last 30.'),
          for (final d in days) _PracticeTile(day: d, onTap: () => _open(d)),
          const SizedBox(height: 12),
          if (list.loading)
            const Center(child: CircularProgressIndicator())
          else if (list.failed)
            Center(
              child: TextButton(
                onPressed:
                    () =>
                        ref
                            .read(practiceListControllerProvider.notifier)
                            .loadNextPage(),
                child: const Text("Couldn't load. Try again"),
              ),
            )
          else if (list.hasMore)
            Center(
              child: OutlinedButton(
                key: const Key('practice-load-older'),
                onPressed:
                    () =>
                        ref
                            .read(practiceListControllerProvider.notifier)
                            .loadNextPage(),
                child: const Text('Show older days'),
              ),
            ),
        ],
      );
    }

    return Scaffold(appBar: AppBar(title: const Text('Practice')), body: body);
  }
}

class _PracticeTile extends StatelessWidget {
  const _PracticeTile({required this.day, required this.onTap});

  final PracticeDay day;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final date = practiceDateLabel(day.date);
    final difficulty = practiceDifficultyLabel(day.difficulty);
    final Widget trailing;
    final String status;
    switch (day.status) {
      case PracticeStatus.practised:
        final stars = day.stars ?? 0;
        status = stars == 0 ? 'Practised' : 'Practised, $stars of 3 stars';
        trailing = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++)
              Icon(
                i < stars ? Icons.star_rounded : Icons.star_outline_rounded,
                size: 18,
                color:
                    i < stars ? kHeritageStarGold : theme.colorScheme.outline,
              ),
          ],
        );
      case PracticeStatus.inProgress:
        status = 'In progress';
        trailing = const Text('Continue');
      case PracticeStatus.open:
        status = 'Not played';
        trailing = const Text('Play');
    }
    return Semantics(
      button: true,
      label: '$date, $difficulty, $status',
      excludeSemantics: true,
      child: Card(
        margin: const EdgeInsets.symmetric(vertical: 4),
        child: ListTile(
          key: Key('practice-day-${day.date}'),
          onTap: onTap,
          title: Text(date),
          subtitle: Text(
            day.status == PracticeStatus.practised
                ? '$difficulty · Practice'
                : difficulty,
          ),
          trailing: trailing,
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(text, textAlign: TextAlign.center),
        if (action != null) action!,
      ],
    ),
  );
}
