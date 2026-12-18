import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../celebration/celebration_mode.dart';
import '../journey_feedback.dart'
    show JourneySoundPlayer, journeySoundPlayerProvider;

/// The four recap beats (M347, ADR-198 motion table).
enum RecapBeatKind {
  /// Numbers count up: 900 ms ease-out-cubic.
  countUp,

  /// Flags stamp in (1.3 → 1.0, 120 ms stagger).
  stamp,

  /// A route or globe draws in: 2.4 s.
  draw,

  /// The persona ring fills, then the name: 1.2 s.
  reveal,
}

extension RecapBeatKindX on RecapBeatKind {
  Duration get duration => switch (this) {
    RecapBeatKind.countUp => const Duration(milliseconds: 900),
    RecapBeatKind.stamp => const Duration(milliseconds: 900),
    RecapBeatKind.draw => const Duration(milliseconds: 2400),
    RecapBeatKind.reveal => const Duration(milliseconds: 1200),
  };

  Curve get curve => switch (this) {
    RecapBeatKind.countUp => Curves.easeOutCubic,
    RecapBeatKind.stamp => Curves.easeOut,
    RecapBeatKind.draw => Curves.easeInOut,
    RecapBeatKind.reveal => Curves.easeOutCubic,
  };
}

/// The moments a beat lands on, each with its haptic and sound.
enum RecapBeatEvent {
  countUpLands,
  flagStamp,
  newContinent,
  guessReveal,
  personaReveal,
}

/// Haptic strengths the recap uses.
enum RecapHaptic { light, medium, heavy }

/// Fires one haptic. Overridable in tests.
typedef RecapHaptics = Future<void> Function(RecapHaptic haptic);

Future<void> _systemHaptic(RecapHaptic h) => switch (h) {
  RecapHaptic.light => HapticFeedback.lightImpact(),
  RecapHaptic.medium => HapticFeedback.mediumImpact(),
  RecapHaptic.heavy => HapticFeedback.heavyImpact(),
};

final recapHapticsProvider = Provider<RecapHaptics>((_) => _systemHaptic);

/// The persona reveal's sound (Full mode only): the app's existing
/// celebration sound. Never generated.
const kRecapRevealSound = 'audio/celebration.mp3';

/// The recap haptics and sound table (plan M345–M354):
///
/// | Event | Full | Calm | Off |
/// |---|---|---|---|
/// | Count-up lands | light | light | none |
/// | Flag stamp | light (1 per 120 ms) | none | none |
/// | New continent, guess reveal | medium | light | none |
/// | Persona reveal | heavy + `celebration.mp3` | light, no sound | none |
class RecapBeatFeedback {
  RecapBeatFeedback({
    required this.mode,
    required this.haptics,
    required this.playSound,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final CelebrationMode mode;
  final RecapHaptics haptics;
  final JourneySoundPlayer playSound;
  final DateTime Function() _clock;
  DateTime? _lastStamp;

  static const kStampThrottle = Duration(milliseconds: 120);

  /// The haptic for [event] in the current mode, or null for none.
  RecapHaptic? hapticFor(RecapBeatEvent event) {
    if (mode == CelebrationMode.off) return null;
    final full = mode == CelebrationMode.full;
    return switch (event) {
      RecapBeatEvent.countUpLands => RecapHaptic.light,
      RecapBeatEvent.flagStamp => full ? RecapHaptic.light : null,
      RecapBeatEvent.newContinent || RecapBeatEvent.guessReveal =>
        full ? RecapHaptic.medium : RecapHaptic.light,
      RecapBeatEvent.personaReveal =>
        full ? RecapHaptic.heavy : RecapHaptic.light,
    };
  }

  /// True when [event] plays a sound in the current mode.
  bool soundFor(RecapBeatEvent event) =>
      mode == CelebrationMode.full && event == RecapBeatEvent.personaReveal;

  void fire(RecapBeatEvent event) {
    final h = hapticFor(event);
    if (h != null) {
      if (event == RecapBeatEvent.flagStamp) {
        final now = _clock();
        final last = _lastStamp;
        if (last != null && now.difference(last) < kStampThrottle) return;
        _lastStamp = now;
      }
      unawaited(haptics(h).catchError((Object _) {}));
    }
    if (soundFor(event)) unawaited(playSound(kRecapRevealSound));
  }
}

final recapBeatFeedbackProvider = Provider<RecapBeatFeedback>(
  (ref) => RecapBeatFeedback(
    mode: ref.watch(celebrationModeProvider),
    haptics: ref.watch(recapHapticsProvider),
    playSound: ref.watch(journeySoundPlayerProvider),
  ),
);

/// Plays one beat when it appears: drives `t` from 0 to 1 over the beat's
/// duration and fires [event] when it lands.
///
/// Reduce Motion (`MediaQuery.disableAnimations`) shows the final state at
/// once (t = 1); the event still fires, since haptics follow the
/// Celebrations setting, not Reduce Motion. Off fires nothing.
class RecapBeat extends ConsumerStatefulWidget {
  const RecapBeat({
    super.key,
    required this.kind,
    required this.builder,
    this.event,
    this.duration,
  });

  final RecapBeatKind kind;

  /// What lands at the end of the beat, if anything.
  final RecapBeatEvent? event;

  /// Overrides [RecapBeatKind.duration].
  final Duration? duration;

  /// Builds the beat at eased progress `t` (0–1).
  final Widget Function(BuildContext context, double t) builder;

  @override
  ConsumerState<RecapBeat> createState() => _RecapBeatState();
}

class _RecapBeatState extends ConsumerState<RecapBeat>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.duration ?? widget.kind.duration,
  );
  bool _started = false;
  bool _landed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.of(context).disableAnimations) {
      _c.value = 1;
      WidgetsBinding.instance.addPostFrameCallback((_) => _land());
    } else {
      _c.forward().whenCompleteOrCancel(_land);
    }
  }

  void _land() {
    if (!mounted || _landed || _c.value < 1) return;
    _landed = true;
    final e = widget.event;
    if (e != null) ref.read(recapBeatFeedbackProvider).fire(e);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder:
        (context, _) => widget.builder(
          context,
          _c.value >= 1 ? 1 : widget.kind.curve.transform(_c.value),
        ),
  );
}

/// The value a count-up shows at progress [t]: the final value at t = 1.
int recapCountAt(int value, double t) =>
    t >= 1 ? value : (value * t.clamp(0.0, 1.0)).round();
