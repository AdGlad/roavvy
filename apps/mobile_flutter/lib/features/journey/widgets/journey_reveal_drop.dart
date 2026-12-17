import 'package:flutter/material.dart';

import 'journey_tokens.dart';

/// A path node during the post-scan reveal (M332): invisible while [hidden],
/// then dropped in with a 350 ms spring when it turns visible. Reduce Motion
/// shows it at once. Nodes are full-canvas Stacks, so [center] is the scale
/// origin.
class JourneyRevealDrop extends StatefulWidget {
  const JourneyRevealDrop({
    super.key,
    required this.hidden,
    required this.center,
    required this.child,
  });

  final bool hidden;
  final Offset center;
  final Widget child;

  @override
  State<JourneyRevealDrop> createState() => _JourneyRevealDropState();
}

class _JourneyRevealDropState extends State<JourneyRevealDrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: JourneyTokens.nodeDropIn,
    value: 1,
  );

  @override
  void initState() {
    super.initState();
    if (widget.hidden) _ctrl.value = 0;
  }

  @override
  void didUpdateWidget(JourneyRevealDrop old) {
    super.didUpdateWidget(old);
    if (widget.hidden && !old.hidden) {
      _ctrl.value = 0;
    } else if (!widget.hidden && old.hidden) {
      if (MediaQuery.of(context).disableAnimations) {
        _ctrl.value = 1;
      } else {
        _ctrl.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.hidden) {
      return IgnorePointer(
        key: const ValueKey('journey_reveal_hidden'),
        child: Opacity(opacity: 0, child: widget.child),
      );
    }
    return AnimatedBuilder(
      animation: _ctrl,
      child: widget.child,
      builder: (context, child) {
        final t = _ctrl.value;
        if (t >= 1) return child!;
        final scale = Curves.easeOutBack.transform(t);
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.scale(
            scale: 0.4 + 0.6 * scale,
            alignment: Alignment.topLeft,
            origin: widget.center,
            child: child,
          ),
        );
      },
    );
  }
}
