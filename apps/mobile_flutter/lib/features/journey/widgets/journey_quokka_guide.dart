import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../../shared/quokka/quokka_animation.dart';
import '../journey_feedback.dart';
import '../quokka_guide.dart';
import 'journey_tokens.dart';

/// The Quokka guide beside the Journey next node (M337), over the existing
/// [QuokkaAnimation] Lottie files. It idles, waves on the first open of the
/// day, points when the goal is close and celebrates during moments, with a
/// short hint bubble above it. Long-press → "Hide guide" (also in
/// Settings). Reduce Motion shows a still pose.
///
/// Drawn in a full-canvas Stack, to the left of the next node at [center].
class JourneyQuokkaGuide extends ConsumerStatefulWidget {
  const JourneyQuokkaGuide({
    super.key,
    required this.center,
    required this.canvasWidth,
    this.goal,
    this.now,
  });

  final Offset center;
  final double canvasWidth;
  final NextGoal? goal;

  /// Today, for the once-a-day wave (tests).
  final DateTime? now;

  static const size = 64.0;

  @override
  ConsumerState<JourneyQuokkaGuide> createState() => _JourneyQuokkaGuideState();
}

class _JourneyQuokkaGuideState extends ConsumerState<JourneyQuokkaGuide> {
  bool _firstOpenToday = false;
  bool _settled = false;
  QuokkaGuideMood? _lastMood;

  @override
  void initState() {
    super.initState();
    ref
        .read(quokkaGuideStoreProvider)
        .claimWave(widget.now ?? DateTime.now())
        .then((wave) {
          if (mounted && wave) setState(() => _firstOpenToday = true);
        })
        .catchError((_) {});
  }

  Future<void> _showMenu() async {
    ref.read(journeyFeedbackProvider).nodeTap();
    final hide = await showModalBottomSheet<bool>(
      context: context,
      builder:
          (sheet) => SafeArea(
            child: ListTile(
              key: const Key('journey_quokka_hide'),
              leading: const Icon(Icons.visibility_off_outlined),
              title: const Text('Hide guide'),
              subtitle: const Text('You can bring it back in Settings.'),
              onTap: () => Navigator.of(sheet).pop(true),
            ),
          ),
    );
    if (hide == true) {
      await ref.read(quokkaGuideHiddenProvider.notifier).set(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(quokkaExperimentOnProvider)) return const SizedBox.shrink();
    final hidden = ref.watch(quokkaGuideHiddenProvider);
    if (hidden != false) return const SizedBox.shrink();
    final celebrating = ref.watch(quokkaCelebratingProvider);
    final mood = quokkaMood(
      celebrating: celebrating,
      firstOpenToday: _firstOpenToday,
      goalProgress: widget.goal?.progress,
      settled: _settled,
    );
    // A new celebration replays even after the guide settled.
    if (_lastMood != mood && mood == QuokkaGuideMood.celebrate) {
      _settled = false;
    }
    _lastMood = mood;
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final hint = quokkaHint(widget.goal, mood: mood);

    const s = JourneyQuokkaGuide.size;
    final c = widget.center;
    final left = math.max(8.0, c.dx - JourneyTokens.nextRadius - 16 - s);
    final top = c.dy - s * 0.75;
    final bubbleWidth = math.min(widget.canvasWidth - 24, 220.0);

    final sprite =
        reduceMotion
            ? Image.asset(
              'assets/mascot/quokka_${_pose(mood)}.png',
              key: const ValueKey('journey_quokka_still'),
              width: s,
              height: s,
              fit: BoxFit.contain,
            )
            : QuokkaAnimation(
              key: ValueKey('journey_quokka_${mood.name}'),
              anim: switch (mood) {
                QuokkaGuideMood.idle => QuokkaAnim.idle,
                QuokkaGuideMood.wave => QuokkaAnim.wave,
                QuokkaGuideMood.point => QuokkaAnim.point,
                QuokkaGuideMood.celebrate => QuokkaAnim.celebrate,
              },
              size: s,
              onComplete: () {
                if (mounted && mood != QuokkaGuideMood.celebrate) {
                  setState(() => _settled = true);
                }
              },
            );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 12,
          top: top - 44,
          width: bubbleWidth,
          child: IgnorePointer(
            child: _HintBubble(text: hint, tailX: left + s / 2 - 12),
          ),
        ),
        Positioned(
          left: left,
          top: top,
          width: s,
          height: s,
          child: Semantics(
            label: 'Guide: $hint',
            hint: 'Long press to hide the guide',
            child: GestureDetector(
              key: const Key('journey_quokka'),
              onLongPress: _showMenu,
              child: sprite,
            ),
          ),
        ),
      ],
    );
  }

  static String _pose(QuokkaGuideMood m) => switch (m) {
    QuokkaGuideMood.idle => 'idle',
    QuokkaGuideMood.wave => 'wave',
    QuokkaGuideMood.point => 'point',
    QuokkaGuideMood.celebrate => 'celebrate',
  };
}

class _HintBubble extends StatelessWidget {
  const _HintBubble({required this.text, required this.tailX});

  final String text;

  /// Tail position from the bubble's left edge.
  final double tailX;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      key: const Key('journey_quokka_hint'),
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: cs.outlineVariant),
          ),
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: cs.onSurface,
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(left: tailX.clamp(8.0, 180.0)),
          child: CustomPaint(
            size: const Size(14, 7),
            painter: _TailPainter(cs.surfaceContainerHighest),
          ),
        ),
      ],
    );
  }
}

class _TailPainter extends CustomPainter {
  _TailPainter(this.colour);

  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(size.width, 0)
        ..lineTo(size.width / 2, size.height)
        ..close(),
      Paint()..color = colour,
    );
  }

  @override
  bool shouldRepaint(_TailPainter old) => old.colour != colour;
}
