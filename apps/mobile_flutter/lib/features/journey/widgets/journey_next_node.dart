import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_models/shared_models.dart';

import '../model/goal_copy.dart';
import 'journey_tokens.dart';

// ── Disc ──────────────────────────────────────────────────────────────────────

/// The r40 white next-goal disc with a primary-colour progress arc and a slow
/// 2 s opacity pulse (0.6–1.0) that stops with Reduce Motion (M326).
class JourneyNextDisc extends StatefulWidget {
  const JourneyNextDisc({super.key, required this.progress, this.child});

  /// 0.0–1.0.
  final double progress;
  final Widget? child;

  @override
  State<JourneyNextDisc> createState() => _JourneyNextDiscState();
}

class _JourneyNextDiscState extends State<JourneyNextDisc>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: JourneyTokens.pulse,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _pulse
        ..stop()
        ..value = 1.0;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const r = JourneyTokens.nextRadius;
    return SizedBox(
      width: r * 2,
      height: r * 2,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Pulsing halo behind the disc.
          FadeTransition(
            opacity: Tween(begin: 0.6, end: 1.0).animate(_pulse),
            child: Container(
              width: r * 2,
              height: r * 2,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: cs.primary.withValues(alpha: 0.35),
                    blurRadius: 16,
                    spreadRadius: 2,
                  ),
                ],
              ),
            ),
          ),
          Container(
            width: r * 2,
            height: r * 2,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              border: Border.all(color: cs.outlineVariant, width: 1),
            ),
          ),
          CustomPaint(
            size: const Size.square(r * 2),
            painter: _ArcPainter(
              progress: widget.progress,
              color: cs.primary,
              track: cs.primary.withValues(alpha: 0.15),
            ),
          ),
          if (widget.child != null) widget.child!,
        ],
      ),
    );
  }
}

class _ArcPainter extends CustomPainter {
  const _ArcPainter({
    required this.progress,
    required this.color,
    required this.track,
  });

  final double progress;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 5.0;
    final rect = (Offset.zero & size).deflate(stroke / 2 + 2);
    final base =
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = track;
    canvas.drawArc(rect, 0, math.pi * 2, false, base);
    final p = progress.clamp(0.0, 1.0);
    if (p <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * p,
      false,
      base
        ..color = color
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_ArcPainter old) =>
      old.progress != progress || old.color != color;
}

// ── Next node ─────────────────────────────────────────────────────────────────

/// The first item on the path: the next goal (M326). Drawn in a full-canvas
/// Stack like the other path nodes, centred on [center], with the bold goal
/// label underneath.
class JourneyNextNode extends StatelessWidget {
  const JourneyNextNode({
    super.key,
    required this.goal,
    required this.center,
    required this.canvasWidth,
    required this.onTap,
  });

  final NextGoal goal;
  final Offset center;
  final double canvasWidth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const r = JourneyTokens.nextRadius;
    final labelWidth = math.min(canvasWidth - 32, 300.0);
    final pct = (goal.progress * 100).round();
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: center.dx - r,
          top: center.dy - r,
          child: Semantics(
            button: true,
            label: 'Next goal: ${goalLabel(goal)}, $pct percent',
            child: GestureDetector(
              key: const Key('journey_next_node'),
              onTap: () {
                HapticFeedback.selectionClick();
                onTap();
              },
              child: JourneyNextDisc(
                progress: goal.progress,
                child: ExcludeSemantics(
                  child: Text(
                    '$pct%',
                    style: TextStyle(
                      color: cs.primary,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: center.dx - labelWidth / 2,
          top: center.dy + r + 6,
          width: labelWidth,
          child: GestureDetector(
            onTap: onTap,
            child: ExcludeSemantics(
              child: Text(
                goalLabel(goal),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: cs.onSurface,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ── Goal sheet ────────────────────────────────────────────────────────────────

/// The chosen goal with its progress and how to get there, then the next few
/// goals and a link to every badge on Stats (M326).
class JourneyGoalSheet extends StatelessWidget {
  const JourneyGoalSheet({
    super.key,
    required this.goal,
    required this.alternatives,
    this.onSeeAllBadges,
  });

  final NextGoal goal;
  final List<NextGoal> alternatives;
  final VoidCallback? onSeeAllBadges;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Your next goal',
              style: theme.textTheme.labelLarge?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              goal.title,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            _GoalProgress(goal: goal, big: true),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lightbulb_outline, size: 18, color: cs.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    goalHint(goal),
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
            if (alternatives.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text(
                'Also within reach',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              for (final g in alternatives.take(3))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: _GoalProgress(goal: g),
                ),
            ],
            if (onSeeAllBadges != null) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('journey_goal_see_all'),
                  onPressed: () {
                    Navigator.of(context).pop();
                    onSeeAllBadges!();
                  },
                  icon: const Icon(Icons.emoji_events_outlined),
                  label: const Text('See all badges'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _GoalProgress extends StatelessWidget {
  const _GoalProgress({required this.goal, this.big = false});

  final NextGoal goal;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          goalLabel(goal),
          style: (big ? theme.textTheme.bodyLarge : theme.textTheme.bodyMedium)
              ?.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        LinearProgressIndicator(
          value: goal.progress,
          minHeight: big ? 8 : 5,
          borderRadius: BorderRadius.circular(4),
          color: cs.primary,
          backgroundColor: cs.primary.withValues(alpha: 0.15),
        ),
        const SizedBox(height: 4),
        Text(
          '${goal.current} / ${goal.target} '
          '${goalUnit(goal, count: goal.target)}',
          style: theme.textTheme.bodySmall?.copyWith(
            color: cs.onSurfaceVariant,
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}

// ── Empty state ───────────────────────────────────────────────────────────────

/// Phase 1 empty state: the next node becomes "Scan your photos to start your
/// journey" with a filled Scan button and the onboarding privacy note (M326).
class JourneyEmptyNext extends StatelessWidget {
  const JourneyEmptyNext({super.key, this.onScan});

  final VoidCallback? onScan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            JourneyNextDisc(
              progress: 0,
              child: Icon(Icons.photo_library_outlined, color: cs.primary),
            ),
            const SizedBox(height: 16),
            Text(
              'Scan your photos to start your journey',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('journey_empty_scan'),
              onPressed: onScan,
              icon: const Icon(Icons.photo_camera_outlined),
              label: const Text('Scan'),
            ),
            const SizedBox(height: 16),
            Text(
              kPhotoPrivacyNote,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
