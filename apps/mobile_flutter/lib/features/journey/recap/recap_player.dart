import 'package:flutter/material.dart';

import '../../share_card/lit_globe_style.dart' show ShareCardColors;
import 'recap_beat.dart' show RecapPlayback;
import 'recap_script.dart';

/// Lets a slide tell the player it has been answered (interactive slides).
class RecapSlideHandle {
  const RecapSlideHandle._(
    this._complete, {
    required this.waitsForInput,
    ValueChanged<bool>? hold,
  }) : _hold = hold;

  final VoidCallback _complete;
  final ValueChanged<bool>? _hold;

  /// Pauses (true) or resumes (false) the story while the slide shows
  /// something the user opened, e.g. a flipped flag (M349).
  void hold(bool paused) => _hold?.call(paused);

  /// True when the player is holding on this slide for an answer.
  final bool waitsForInput;

  /// Marks the slide answered and moves on.
  void complete() => _complete();
}

/// Reports one slide view when the slide leaves the screen (M352): how long
/// it was shown and whether the user skipped it (moved on or closed before
/// it finished, or skipped an interactive slide without answering).
typedef RecapSlideViewed =
    void Function(int index, Duration viewed, bool skipped);

typedef RecapSlideBuilder =
    Widget Function(BuildContext context, int index, RecapSlideHandle handle);

/// Plays a recap script (M347, ADR-198), story style:
///
/// - auto-advances after each slide's duration, the current progress
///   segment filling in real time; the last slide never closes itself, it
///   waits for Done, Share or close (M348);
/// - hold anywhere on the slide to pause (beats hold too, via
///   [RecapPlayback]); tap the left third to go back,
///   anywhere else to go on; swipe down to close;
/// - slides that wait for input pulse their segment until answered (via
///   [RecapSlideHandle.complete]) or skipped with Next;
/// - pauses while the app is in the background;
/// - with VoiceOver / TalkBack (`MediaQuery.accessibleNavigation`) nothing
///   auto-advances and Back and Next are buttons.
class RecapPlayer extends StatefulWidget {
  const RecapPlayer({
    super.key,
    required this.slides,
    required this.slideBuilder,
    required this.title,
    this.actionsBuilder,
    this.onClose,
    this.onIndexChanged,
    this.onSlideViewed,
    this.onComplete,
    this.header,
  });

  final List<RecapSlide> slides;
  final RecapSlideBuilder slideBuilder;

  /// Shown beside the close button.
  final String title;

  /// Extra actions (Share, Share all) left of Next, for the slide at index.
  final Widget Function(BuildContext context, int index)? actionsBuilder;

  /// Called on close, swipe down, or Done. Defaults to popping the route.
  final VoidCallback? onClose;

  final ValueChanged<int>? onIndexChanged;

  /// Measurement hook (M352): each slide view as it ends.
  final RecapSlideViewed? onSlideViewed;

  /// Measurement hook (M352): called once, when the last slide is reached.
  final VoidCallback? onComplete;

  /// Shown under the title row (the archive's year chips, M351).
  final Widget? header;

  @override
  State<RecapPlayer> createState() => RecapPlayerState();
}

class RecapPlayerState extends State<RecapPlayer>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _progress = AnimationController(vsync: this)
    ..addStatusListener((s) {
      // The story never closes itself: the last slide waits for Done.
      if (s == AnimationStatus.completed && _index < widget.slides.length - 1) {
        _go(1);
      }
    });
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  int _index = 0;
  bool _held = false;
  bool _slideHeld = false;
  bool _backgrounded = false;
  bool _autoAdvance = true;
  bool _started = false;

  // M352 measurement: the open slide view, and whether it was answered.
  final Stopwatch _viewWatch = Stopwatch();
  bool _viewOpen = false;
  bool _answered = false;
  bool _completeReported = false;

  /// The current slide index.
  int get index => _index;

  /// True while playback is paused (held, or the app is in the background).
  bool get paused => _held || _slideHeld || _backgrounded;

  RecapSlide get _slide => widget.slides[_index];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auto = !MediaQuery.of(context).accessibleNavigation;
    if (!_started || auto != _autoAdvance) {
      _autoAdvance = auto;
      _started = true;
      _startSlide();
    }
  }

  @override
  void didUpdateWidget(RecapPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.slides.length != oldWidget.slides.length) {
      _index = _index.clamp(0, widget.slides.length - 1);
      _startSlide();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final away = state != AppLifecycleState.resumed;
    if (away == _backgrounded) return;
    if (mounted) setState(() => _backgrounded = away);
    _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _endView(forward: true);
    _progress.dispose();
    _pulse.dispose();
    super.dispose();
  }

  void _startSlide() {
    if (widget.slides.isEmpty) return;
    _progress
      ..stop()
      ..duration = _slide.duration
      ..value = 0;
    _beginView();
    _sync();
  }

  void _beginView() {
    _viewWatch
      ..reset()
      ..start();
    _viewOpen = true;
    _answered = false;
    if (_index == widget.slides.length - 1 && !_completeReported) {
      _completeReported = true;
      widget.onComplete?.call();
    }
  }

  /// Reports the open slide view, once. Leaving forward (or closing) before
  /// the slide finished counts as a skip; going back does not.
  void _endView({required bool forward}) {
    if (!_viewOpen || widget.slides.isEmpty) return;
    _viewOpen = false;
    _viewWatch.stop();
    final index = _index.clamp(0, widget.slides.length - 1);
    final skipped =
        forward &&
        (widget.slides[index].waitsForInput
            ? !_answered
            : _autoAdvance && _progress.value < 1);
    widget.onSlideViewed?.call(index, _viewWatch.elapsed, skipped);
  }

  /// Runs or stops the timers to match the current state.
  void _sync() {
    if (widget.slides.isEmpty) return;
    final waits = _slide.waitsForInput;
    if (waits && !_backgrounded) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else {
      _pulse.stop();
    }
    final run = _autoAdvance && !waits && !paused && _progress.value < 1;
    if (run) {
      if (!_progress.isAnimating) _progress.forward();
    } else {
      _progress.stop();
    }
  }

  void _close() {
    _endView(forward: true);
    _progress.stop();
    final close = widget.onClose;
    if (close != null) {
      close();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  void _go(int delta) {
    if (!mounted || widget.slides.isEmpty) return;
    _slideHeld = false;
    _endView(forward: delta > 0);
    final next = _index + delta;
    if (next < 0) {
      _startSlide();
      return;
    }
    if (next >= widget.slides.length) {
      _close();
      return;
    }
    setState(() => _index = next);
    widget.onIndexChanged?.call(next);
    _startSlide();
  }

  /// Goes to the next slide (Done on the last slide closes).
  void next() => _go(1);

  /// Goes to the previous slide (or restarts the first).
  void back() => _go(-1);

  void _hold(bool held) {
    if (_held == held) return;
    setState(() => _held = held);
    _sync();
  }

  @override
  Widget build(BuildContext context) {
    final slides = widget.slides;
    if (slides.isEmpty) return const SizedBox.shrink();
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final last = _index == slides.length - 1;
    final index = _index;
    final handle = RecapSlideHandle._(
      () {
        if (mounted && _index == index) {
          _answered = true;
          _go(1);
        }
      },
      waitsForInput: _slide.waitsForInput,
      hold: (held) {
        if (!mounted || _index != index || _slideHeld == held) return;
        setState(() => _slideHeld = held);
        _sync();
      },
    );

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: _ProgressSegments(
            count: slides.length,
            index: _index,
            progress: _progress,
            pulse: _pulse,
            waiting: _slide.waitsForInput,
            auto: _autoAdvance,
          ),
        ),
        Row(
          children: [
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                widget.title,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconButton(
              key: const Key('yit_close'),
              tooltip: 'Close',
              color: Colors.white,
              icon: const Icon(Icons.close),
              onPressed: _close,
            ),
          ],
        ),
        if (widget.header != null) widget.header!,
        Expanded(
          child: LayoutBuilder(
            builder:
                (context, constraints) => Listener(
                  onPointerDown: (_) => _hold(true),
                  onPointerUp: (_) => _hold(false),
                  onPointerCancel: (_) => _hold(false),
                  child: GestureDetector(
                    key: const Key('yit_slide_area'),
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (d) {
                      final back =
                          d.localPosition.dx < constraints.maxWidth / 3;
                      // On the last slide only Done (or close) ends it.
                      if (!back && _index == widget.slides.length - 1) {
                        return;
                      }
                      _go(back ? -1 : 1);
                    },
                    // A hold claims the gesture, so letting go after a
                    // pause resumes rather than counting as a tap.
                    onLongPress: () {},
                    onVerticalDragEnd: (d) {
                      if ((d.primaryVelocity ?? 0) > 300) _close();
                    },
                    child: Center(
                      child: AnimatedSwitcher(
                        duration: Duration(
                          milliseconds: reduceMotion ? 200 : 280,
                        ),
                        transitionBuilder:
                            (child, animation) =>
                                reduceMotion
                                    ? FadeTransition(
                                      opacity: animation,
                                      child: child,
                                    )
                                    : FadeTransition(
                                      opacity: animation,
                                      child: SlideTransition(
                                        position: Tween(
                                          begin: const Offset(0.08, 0),
                                          end: Offset.zero,
                                        ).animate(animation),
                                        child: child,
                                      ),
                                    ),
                        child: KeyedSubtree(
                          key: ValueKey('recap_slide_$_index'),
                          child: RecapPlayback(
                            paused: paused,
                            child: widget.slideBuilder(context, _index, handle),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              // Actions shrink rather than overflow on narrow phones.
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child:
                        widget.actionsBuilder?.call(context, _index) ??
                        const SizedBox.shrink(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (!_autoAdvance) ...[
                Semantics(
                  button: true,
                  label: 'Previous slide',
                  excludeSemantics: true,
                  child: TextButton(
                    key: const Key('yit_back'),
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    onPressed: _index == 0 ? null : back,
                    child: const Text('Back'),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              FilledButton(
                key: const Key('yit_next'),
                style: FilledButton.styleFrom(
                  backgroundColor: ShareCardColors.gold,
                  foregroundColor: ShareCardColors.night,
                ),
                onPressed: next,
                child: Text(
                  last
                      ? 'Done'
                      : _slide.waitsForInput
                      ? 'Skip'
                      : 'Next',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Story progress: one segment per slide. Past slides are full, the current
/// one fills with the slide timer (or pulses while it waits for input), later
/// ones are empty.
class _ProgressSegments extends StatelessWidget {
  const _ProgressSegments({
    required this.count,
    required this.index,
    required this.progress,
    required this.pulse,
    required this.waiting,
    required this.auto,
  });

  final int count;
  final int index;
  final Animation<double> progress;
  final Animation<double> pulse;
  final bool waiting;
  final bool auto;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Slide ${index + 1} of $count',
      child: AnimatedBuilder(
        animation: Listenable.merge([progress, pulse]),
        builder:
            (context, _) => Row(
              children: [
                for (var i = 0; i < count; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  Expanded(child: _segment(i)),
                ],
              ],
            ),
      ),
    );
  }

  Widget _segment(int i) {
    final double fill;
    var opacity = 1.0;
    if (i < index) {
      fill = 1;
    } else if (i > index) {
      fill = 0;
    } else if (waiting) {
      fill = 1;
      opacity = 0.35 + 0.65 * pulse.value;
    } else {
      fill = auto ? progress.value : 1;
    }
    return Container(
      key: Key('yit_segment_$i'),
      height: 4,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(2),
      ),
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        key: Key('yit_segment_fill_$i'),
        widthFactor: fill,
        heightFactor: 1,
        child: Opacity(
          opacity: opacity,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ),
    );
  }
}
