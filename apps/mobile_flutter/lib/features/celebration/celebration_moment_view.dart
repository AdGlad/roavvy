import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/roavvy_colours.dart';
import '../../core/ux_v3_flags.dart';
import '../badges/badges_providers.dart' show openBadges;
import '../share_card/lit_globe_style.dart' show kShareDisplayFont;
import 'celebration_event.dart';
import 'celebration_queue.dart';

/// Taps before this are ignored, so a stray tap from the previous screen
/// cannot skip a moment unseen (ADR-197: skippable after 400 ms).
const kCelebrationSkipDelay = Duration(milliseconds: 400);

/// Pushes a full-screen [CelebrationMomentView] over the current route and
/// returns what the user chose. Dismissal without a choice counts as
/// [MomentOutcome.next].
Future<MomentOutcome> showCelebrationMoment(
  BuildContext context,
  CelebrationMoment moment, {
  bool still = false,
  VoidCallback? onShare,
  bool playSound = true,
}) async {
  final result = await Navigator.of(context).push<MomentOutcome>(
    PageRouteBuilder<MomentOutcome>(
      opaque: false,
      barrierDismissible: false,
      settings: const RouteSettings(name: CelebrationMomentView.routeName),
      transitionDuration: const Duration(milliseconds: 250),
      pageBuilder:
          (_, __, ___) => CelebrationMomentView(
            moment: moment,
            still: still,
            onShare: onShare,
            playSound: playSound,
          ),
      transitionsBuilder:
          (_, anim, __, child) => FadeTransition(opacity: anim, child: child),
    ),
  );
  return result ?? MomentOutcome.next;
}

/// Pushes the summary card for moments that did not fit under the cap.
Future<MomentOutcome> showCelebrationSummary(
  BuildContext context,
  List<CelebrationMoment> moments,
) async {
  final result = await Navigator.of(context).push<MomentOutcome>(
    PageRouteBuilder<MomentOutcome>(
      opaque: false,
      settings: const RouteSettings(name: CelebrationSummaryView.routeName),
      pageBuilder: (_, __, ___) => CelebrationSummaryView(moments: moments),
      transitionsBuilder:
          (_, anim, __, child) => FadeTransition(opacity: anim, child: child),
    ),
  );
  return result ?? MomentOutcome.next;
}

/// A full-screen milestone moment (M332, ADR-197).
///
/// Dimmed background, a big number or emblem line in Archivo Black, one line
/// of praise, Share and Continue. Plays the existing confetti,
/// `celebration.mp3` and a heavy haptic (a success pattern for a level-up).
/// [still] (Calm mode) and Reduce Motion drop the confetti and scale-in;
/// [still] also drops the sound and uses a light haptic.
///
/// Tapping anywhere outside the buttons after [kCelebrationSkipDelay] skips
/// every remaining celebration.
class CelebrationMomentView extends StatefulWidget {
  const CelebrationMomentView({
    super.key,
    required this.moment,
    this.still = false,
    this.onShare,
    this.playSound = true,
  });

  static const routeName = '/celebration-moment';

  final CelebrationMoment moment;
  final bool still;

  /// Opens the share card; the Share button is hidden when null.
  final VoidCallback? onShare;

  /// False in tests (no audio plugin).
  final bool playSound;

  @override
  State<CelebrationMomentView> createState() => _CelebrationMomentViewState();
}

class _CelebrationMomentViewState extends State<CelebrationMomentView>
    with SingleTickerProviderStateMixin {
  late final ConfettiController _confetti = ConfettiController(
    duration: const Duration(milliseconds: 1500),
  );
  late final AnimationController _scale = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );
  AudioPlayer? _audio;
  bool _canSkip = false;
  Timer? _skipTimer;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _skipTimer = Timer(kCelebrationSkipDelay, () => _canSkip = true);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final animate = !widget.still && !reduceMotion;
    if (animate) {
      _scale.forward();
    } else {
      _scale.value = 1;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _haptic();
      if (!widget.still && widget.playSound) _playSound();
      if (animate) _confetti.play();
    });
  }

  Future<void> _haptic() async {
    if (widget.still) {
      await HapticFeedback.lightImpact();
      return;
    }
    await HapticFeedback.heavyImpact();
    if (widget.moment.kind == CelebrationMomentKind.levelUp) {
      // Success pattern: heavy, then medium.
      await Future<void>.delayed(const Duration(milliseconds: 120));
      await HapticFeedback.mediumImpact();
    }
  }

  Future<void> _playSound() async {
    try {
      _audio = AudioPlayer();
      await _audio!.play(AssetSource('audio/celebration.mp3'));
    } catch (_) {
      // No audio plugin (tests) or the device is silent: the moment still
      // reads without sound.
    }
  }

  @override
  void dispose() {
    _skipTimer?.cancel();
    _audio?.dispose();
    _confetti.dispose();
    _scale.dispose();
    super.dispose();
  }

  void _skip() {
    if (!_canSkip) return;
    Navigator.of(context).pop(MomentOutcome.skipAll);
  }

  /// M363: a record or surprise moment links to the Badges screen, with
  /// `ux_v3_progress` on.
  bool get _showSeeAllBadges {
    final kind = widget.moment.kind;
    if (kind != CelebrationMomentKind.record &&
        kind != CelebrationMomentKind.surpriseBadge) {
      return false;
    }
    try {
      return ProviderScope.containerOf(
        context,
        listen: false,
      ).read(uxV3FlagsProvider).progress;
    } catch (_) {
      return false; // no ProviderScope (isolated widget tests)
    }
  }

  /// Ends the celebration (skipping the rest) and opens the Badges screen
  /// focused on this moment's badge.
  void _seeAllBadges() {
    final nav = Navigator.of(context);
    final id = widget.moment.badgeId;
    nav.pop(MomentOutcome.skipAll);
    unawaited(openBadges(nav.context, focusId: id));
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.moment;
    final theme = Theme.of(context);
    return Material(
      key: const Key('celebration-moment'),
      color: Colors.black.withValues(alpha: 0.82),
      child: GestureDetector(
        key: const Key('celebration-skip-area'),
        behavior: HitTestBehavior.opaque,
        onTap: _skip,
        child: Stack(
          children: [
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  children: [
                    const Spacer(flex: 3),
                    ScaleTransition(
                      scale: CurvedAnimation(
                        parent: _scale,
                        curve: Curves.easeOutBack,
                      ),
                      child: Semantics(
                        header: true,
                        label: m.summaryLine,
                        child: ExcludeSemantics(
                          child: Column(
                            children: [
                              if (m.number != null)
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    m.number!,
                                    style: const TextStyle(
                                      fontFamily: kShareDisplayFont,
                                      fontSize: 96,
                                      height: 1,
                                      color: RoavvyColours.roavvyGold,
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 8),
                              Text(
                                m.headline,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontFamily: kShareDisplayFont,
                                  fontSize: 30,
                                  height: 1.1,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      m.praise,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                    ),
                    const Spacer(flex: 4),
                    if (widget.onShare != null)
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          key: const Key('celebration-share'),
                          onPressed: widget.onShare,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Colors.white54),
                            minimumSize: const Size.fromHeight(48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                            ),
                          ),
                          icon: const Icon(Icons.ios_share),
                          label: const Text('Share'),
                        ),
                      ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        key: const Key('celebration-continue'),
                        onPressed:
                            () => Navigator.of(context).pop(MomentOutcome.next),
                        style: FilledButton.styleFrom(
                          backgroundColor: RoavvyColours.roavvyCoral,
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                        child: const Text('Continue'),
                      ),
                    ),
                    if (_showSeeAllBadges)
                      TextButton(
                        key: const Key('celebration-see-all-badges'),
                        onPressed: _seeAllBadges,
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(44),
                        ),
                        child: const Text('See all badges'),
                      ),
                    const SizedBox(height: 12),
                    Text(
                      'Tap anywhere to skip',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.white60,
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
            Align(
              alignment: Alignment.topCenter,
              child: ConfettiWidget(
                confettiController: _confetti,
                blastDirectionality: BlastDirectionality.explosive,
                numberOfParticles: 30,
                colors: const [
                  RoavvyColours.roavvyGold,
                  RoavvyColours.roavvyCoral,
                  Colors.white,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The moments that did not fit under the cap, as one quiet card.
class CelebrationSummaryView extends StatelessWidget {
  const CelebrationSummaryView({super.key, required this.moments});

  static const routeName = '/celebration-summary';

  final List<CelebrationMoment> moments;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      key: const Key('celebration-summary'),
      color: Colors.black.withValues(alpha: 0.82),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text(
                'AND THERE\'S MORE',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: kShareDisplayFont,
                  fontSize: 26,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 20),
              for (final m in moments)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.star_rounded,
                        color: RoavvyColours.roavvyGold,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          m.summaryLine,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const Key('celebration-summary-continue'),
                  onPressed:
                      () => Navigator.of(context).pop(MomentOutcome.next),
                  style: FilledButton.styleFrom(
                    backgroundColor: RoavvyColours.roavvyCoral,
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  child: const Text('Continue'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
