import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'journey_tokens.dart';

/// A one-time 600 ms gold sparkle burst around a new find (M329).
///
/// Plays once when [play] first becomes true; draws nothing otherwise. The
/// caller decides whether sparkles are allowed (Celebrations mode, Reduce
/// Motion).
class JourneySparkle extends StatefulWidget {
  const JourneySparkle({super.key, required this.radius, required this.play});

  final double radius;
  final bool play;

  @override
  State<JourneySparkle> createState() => _JourneySparkleState();
}

class _JourneySparkleState extends State<JourneySparkle>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: JourneyTokens.sparkle,
  );
  bool _played = false;

  @override
  void initState() {
    super.initState();
    _maybePlay();
  }

  @override
  void didUpdateWidget(JourneySparkle old) {
    super.didUpdateWidget(old);
    _maybePlay();
  }

  void _maybePlay() {
    if (widget.play && !_played) {
      _played = true;
      _ctrl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.radius * 4;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder:
            (_, __) =>
                _ctrl.isAnimating
                    ? CustomPaint(
                      size: Size.square(size),
                      painter: _SparklePainter(
                        t: _ctrl.value,
                        radius: widget.radius,
                      ),
                    )
                    : SizedBox.square(dimension: size),
      ),
    );
  }
}

class _SparklePainter extends CustomPainter {
  const _SparklePainter({required this.t, required this.radius});

  final double t;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final eased = Curves.easeOut.transform(t);
    final paint =
        Paint()
          ..color = JourneyTokens.gold.withValues(alpha: (1 - t).clamp(0, 1));
    const rays = 8;
    for (var i = 0; i < rays; i++) {
      final a = i * math.pi * 2 / rays;
      final d = radius + 4 + eased * radius * 0.8;
      final p = c + Offset(math.cos(a), math.sin(a)) * d;
      canvas.drawCircle(p, 3.5 * (1 - t) + 1, paint);
    }
  }

  @override
  bool shouldRepaint(_SparklePainter old) => old.t != t;
}
