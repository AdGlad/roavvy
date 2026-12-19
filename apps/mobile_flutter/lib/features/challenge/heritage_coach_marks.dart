import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

// M372 / ADR-200 (`heritage_v2`): three coach marks on the real puzzle the
// first time it is played. Skippable, never shown again (local flag); the "?"
// in the header replays them.

/// One coach-mark step.
class HeritageCoachStep {
  const HeritageCoachStep(this.text);
  final String text;
}

/// The three tips, in order: the clue card, the guess field, the feedback.
const kHeritageCoachSteps = [
  HeritageCoachStep('Clue 1 of 5 — clues get easier'),
  HeritageCoachStep('Type any World Heritage site'),
  HeritageCoachStep(
    'Wrong guesses show how far away you are and unlock the next clue',
  ),
];

/// Remembers (locally) that the tips were seen.
class HeritageCoachMarkStore {
  HeritageCoachMarkStore({Future<SharedPreferences> Function()? prefs})
    : _prefs = prefs ?? SharedPreferences.getInstance;

  static const key = 'heritage_coach_marks_seen_v1';

  final Future<SharedPreferences> Function() _prefs;

  Future<bool> seen() async {
    try {
      return (await _prefs()).getBool(key) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> markSeen() async {
    try {
      await (await _prefs()).setBool(key, true);
    } catch (_) {}
  }
}

final heritageCoachMarkStoreProvider = Provider<HeritageCoachMarkStore>(
  (_) => HeritageCoachMarkStore(),
);

/// True while the tips are on screen. The header "?" sets it to replay.
final heritageCoachMarksVisibleProvider = StateProvider.autoDispose<bool>(
  (_) => false,
);

/// Dims the screen, outlines the current step's target and shows the tip
/// card next to it. Tap "Next" (or the dimmed area) to advance; "Skip tips"
/// ends at once. [onDone] runs once when the tips end either way.
class HeritageCoachMarks extends StatefulWidget {
  const HeritageCoachMarks({
    super.key,
    required this.targets,
    required this.onDone,
  });

  /// One key per step in [kHeritageCoachSteps]; a step whose target is not
  /// on screen shows its card in the middle.
  final List<GlobalKey> targets;
  final VoidCallback onDone;

  @override
  State<HeritageCoachMarks> createState() => _HeritageCoachMarksState();
}

class _HeritageCoachMarksState extends State<HeritageCoachMarks> {
  final _selfKey = GlobalKey();
  int _step = 0;
  Rect? _target;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  void _measure() {
    if (!mounted) return;
    Rect? rect;
    final self = _selfKey.currentContext?.findRenderObject() as RenderBox?;
    final key = _step < widget.targets.length ? widget.targets[_step] : null;
    final box = key?.currentContext?.findRenderObject() as RenderBox?;
    if (self != null && box != null && box.attached && box.hasSize) {
      final topLeft = box.localToGlobal(Offset.zero, ancestor: self);
      rect = (topLeft & box.size).inflate(6);
    }
    setState(() => _target = rect);
  }

  void _next() {
    if (_step >= kHeritageCoachSteps.length - 1) {
      _finish();
      return;
    }
    setState(() {
      _step++;
      _target = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  void _finish() {
    if (_done) return;
    _done = true;
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final last = _step == kHeritageCoachSteps.length - 1;
    final total = kHeritageCoachSteps.length;
    final step = kHeritageCoachSteps[_step];

    final card = Semantics(
      container: true,
      liveRegion: true,
      label: 'Tip ${_step + 1} of $total. ${step.text}',
      child: Material(
        key: const ValueKey('heritage-coach-card'),
        elevation: 8,
        borderRadius: BorderRadius.circular(16),
        color: theme.colorScheme.surface,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: Text(
                  'Tip ${_step + 1} of $total',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              ExcludeSemantics(
                child: Text(
                  step.text,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Row(
                children: [
                  TextButton(
                    onPressed: _finish,
                    child: const Text('Skip tips'),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: _next,
                    child: Text(last ? 'Got it' : 'Next'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    return BlockSemantics(
      child: LayoutBuilder(
        key: _selfKey,
        builder: (context, constraints) {
          final h = constraints.maxHeight;
          final target = _target;
          Widget placed;
          if (target == null) {
            placed = Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: card,
              ),
            );
          } else if (target.center.dy < h / 2) {
            placed = Positioned(
              left: 16,
              right: 16,
              top: (target.bottom + 12).clamp(0, h - 160),
              child: card,
            );
          } else {
            placed = Positioned(
              left: 16,
              right: 16,
              bottom: (h - target.top + 12).clamp(0, h - 160),
              child: card,
            );
          }
          return Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _next,
                  child: AnimatedSwitcher(
                    duration:
                        reduceMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 200),
                    child: CustomPaint(
                      key: ValueKey('$_step-$target'),
                      painter: _ScrimPainter(
                        hole: target,
                        scrim: Colors.black.withValues(alpha: 0.55),
                        outline: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                ),
              ),
              if (target == null) Positioned.fill(child: placed) else placed,
            ],
          );
        },
      ),
    );
  }
}

class _ScrimPainter extends CustomPainter {
  _ScrimPainter({
    required this.hole,
    required this.scrim,
    required this.outline,
  });

  final Rect? hole;
  final Color scrim;
  final Color outline;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Path()..addRect(Offset.zero & size);
    final h = hole;
    if (h == null) {
      canvas.drawPath(all, Paint()..color = scrim);
      return;
    }
    final rr = RRect.fromRectAndRadius(h, const Radius.circular(14));
    final path = Path.combine(
      PathOperation.difference,
      all,
      Path()..addRRect(rr),
    );
    canvas.drawPath(path, Paint()..color = scrim);
    canvas.drawRRect(
      rr,
      Paint()
        ..color = outline
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_ScrimPainter old) =>
      old.hole != hole || old.scrim != scrim || old.outline != outline;
}
