import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/analytics/app_analytics.dart';
import '../../../core/heritage_flags.dart';
import '../../../core/providers.dart';
import '../../challenge/daily_challenge_screen.dart';
import '../../challenge/heritage_naming.dart';
import '../../world_leap/presentation/screens/world_leap_lobby_screen.dart';
import '../journey_feedback.dart';
import '../side_quests.dart';
import 'journey_tokens.dart';

/// Two small side-quest bubbles beside the Journey next node (M336): the
/// Heritage Challenge (today's state and the existing 🔥 streak) and World
/// Leap (best score). A soft secondary colour, so they never compete with
/// the next node. Drawn in a full-canvas Stack, to the right of [center].
class JourneySideQuests extends ConsumerWidget {
  const JourneySideQuests({
    super.key,
    required this.center,
    required this.canvasWidth,
  });

  /// The next node's centre.
  final Offset center;
  final double canvasWidth;

  static const _pillHeight = 34.0;
  static const _pillWidth = 104.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(dailyChallengeProgressProvider).valueOrNull;
    final streak =
        ref.watch(challengeAggregateProvider).valueOrNull?.currentStreak ?? 0;
    final best = ref.watch(worldLeapBestProvider).valueOrNull;

    final heritageLabel =
        streak > 0
            ? '🔥 $streak'
            : progress?.solved == true
            ? 'Solved'
            : progress?.failed == true
            ? 'Done today'
            : 'Today';
    final leapLabel =
        best == null
            ? 'Play'
            : 'Best ${NumberFormat.decimalPattern().format(best)}';

    final left = (center.dx + JourneyTokens.nextRadius + 14).clamp(
      0.0,
      canvasWidth - _pillWidth - 8,
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: left,
          top: center.dy - _pillHeight - 4,
          width: _pillWidth,
          height: _pillHeight,
          child: _QuestPill(
            key: const Key('journey_sidequest_heritage'),
            icon: Icons.account_balance,
            label: heritageLabel,
            semantics:
                '${heritageSideQuestName(v2: ref.watch(heritageV2Provider))}, '
                '${streak > 0 ? '$streak day streak' : heritageLabel}',
            onTap: () => _open(context, ref, 'heritage'),
          ),
        ),
        Positioned(
          left: left,
          top: center.dy + 4,
          width: _pillWidth,
          height: _pillHeight,
          child: _QuestPill(
            key: const Key('journey_sidequest_world_leap'),
            icon: Icons.flight,
            label: leapLabel,
            semantics: 'World Leap, $leapLabel',
            onTap: () => _open(context, ref, 'world_leap'),
          ),
        ),
      ],
    );
  }

  Future<void> _open(BuildContext context, WidgetRef ref, String quest) async {
    ref.read(journeyFeedbackProvider).nodeTap();
    unawaited(ref.read(journeyAnalyticsProvider).journeySideQuestTap(quest));
    final route = MaterialPageRoute<void>(
      builder:
          (_) =>
              quest == 'heritage'
                  ? const DailyChallengeScreen()
                  : const _WorldLeapRoute(),
    );
    await Navigator.of(context).push(route);
    // The bubbles update after play.
    ref.invalidate(dailyChallengeProgressProvider);
    ref.invalidate(challengeAggregateProvider);
    ref.invalidate(worldLeapBestProvider);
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

class _QuestPill extends StatelessWidget {
  const _QuestPill({
    super.key,
    required this.icon,
    required this.label,
    required this.semantics,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String semantics;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: semantics,
      excludeSemantics: true,
      child: Material(
        color: cs.secondaryContainer.withValues(alpha: 0.7),
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 12,
                  backgroundColor: cs.secondary.withValues(alpha: 0.18),
                  child: Icon(icon, size: 14, color: cs.secondary),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: JourneyTokens.minLabel,
                      fontWeight: FontWeight.w700,
                      color: cs.onSecondaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
