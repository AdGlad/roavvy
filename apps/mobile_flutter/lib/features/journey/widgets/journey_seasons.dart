import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../seasons_providers.dart';
import 'journey_tokens.dart';

// Travel seasons on Journey (M340, ADR-197). Positive framing only: a year
// without a new place is a quiet ○, never "lost"; there are no penalties.

/// The year-band season chip: "● 3 new places", "○ still to come" (the
/// current year) or "○". Null when [y] is unknown.
String? seasonMarkerLabel(SeasonYear? y) {
  if (y == null) return null;
  final n = y.newCountryCodes.length + y.newRegionCodes.length;
  if (n > 0) return '● $n new ${n == 1 ? 'place' : 'places'}';
  return y.isOpen ? '○ still to come' : '○';
}

/// Screen-reader text for [seasonMarkerLabel]; never relies on the glyph.
String seasonMarkerSemantics(SeasonYear y) {
  final n = y.newCountryCodes.length + y.newRegionCodes.length;
  if (n > 0) return '$n new ${n == 1 ? 'place' : 'places'} this year';
  return y.isOpen ? 'New places still to come this year' : 'A quieter year';
}

/// Opens the seasonal-goal sheet; returns after it closes.
Future<void> showSeasonGoalSheet(BuildContext context, {int? year}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => JourneySeasonGoalSheet(initialYear: year),
    );

/// Set or clear the optional seasonal goal: "N new countries in YEAR"
/// (M340). Stored locally by `SeasonGoalStore`; no history of missed goals.
class JourneySeasonGoalSheet extends ConsumerStatefulWidget {
  const JourneySeasonGoalSheet({super.key, this.initialYear, this.now});

  final int? initialYear;
  final DateTime? now;

  @override
  ConsumerState<JourneySeasonGoalSheet> createState() =>
      _JourneySeasonGoalSheetState();
}

class _JourneySeasonGoalSheetState
    extends ConsumerState<JourneySeasonGoalSheet> {
  late int _year;
  int _target = 3;
  bool _arc = true;
  bool _loaded = false;

  int get _thisYear => (widget.now ?? DateTime.now()).year;

  @override
  void initState() {
    super.initState();
    _year = widget.initialYear ?? _thisYear;
    _load();
  }

  Future<void> _load() async {
    final store = ref.read(seasonGoalStoreProvider);
    try {
      final goal = await store.loadGoal();
      final arc = await store.showGoalArc();
      if (!mounted) return;
      setState(() {
        if (goal != null && goal.year >= _thisYear) {
          _year = widget.initialYear ?? goal.year;
          _target = goal.targetNewCountries;
        }
        _arc = arc;
        _loaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  Future<void> _save() async {
    final store = ref.read(seasonGoalStoreProvider);
    await store.setGoal(SeasonGoal(year: _year, targetNewCountries: _target));
    await store.setShowGoalArc(_arc);
    ref.invalidate(seasonGoalProvider);
    ref.invalidate(seasonGoalArcProvider);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _clear() async {
    await ref.read(seasonGoalStoreProvider).clearGoal();
    ref.invalidate(seasonGoalProvider);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final hasGoal = ref.watch(seasonGoalProvider).valueOrNull != null;
    return SafeArea(
      top: false,
      child: Padding(
        key: const Key('journey_season_goal_sheet'),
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
              'Seasonal goal',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Optional, just for fun. Nothing happens if you do not reach it.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            SegmentedButton<int>(
              segments: [
                for (final y in [_thisYear, _thisYear + 1])
                  ButtonSegment(value: y, label: Text('$y')),
              ],
              selected: {_year},
              onSelectionChanged: (s) => setState(() => _year = s.first),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                IconButton.filledTonal(
                  key: const Key('season_goal_minus'),
                  tooltip: 'Fewer',
                  onPressed:
                      _target > 1 ? () => setState(() => _target--) : null,
                  icon: const Icon(Icons.remove),
                ),
                Expanded(
                  child: Text(
                    '$_target new ${_target == 1 ? 'country' : 'countries'} '
                    'in $_year',
                    key: const Key('season_goal_label'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton.filledTonal(
                  key: const Key('season_goal_plus'),
                  tooltip: 'More',
                  onPressed:
                      _target < 50 ? () => setState(() => _target++) : null,
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            SwitchListTile(
              key: const Key('season_goal_arc'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Show progress on my next goal'),
              value: _arc,
              onChanged: (v) => setState(() => _arc = v),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                if (hasGoal)
                  TextButton(
                    key: const Key('season_goal_clear'),
                    onPressed: _clear,
                    child: const Text('Clear goal'),
                  ),
                const Spacer(),
                FilledButton(
                  key: const Key('season_goal_save'),
                  onPressed: _loaded ? _save : null,
                  child: const Text('Set goal'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The seasonal goal's progress arc around the Journey next node (M340):
/// a thin outer ring, so it never competes with the goal's own arc.
class JourneySeasonArc extends StatelessWidget {
  const JourneySeasonArc({
    super.key,
    required this.center,
    required this.progress,
  });

  final Offset center;
  final SeasonGoalProgress progress;

  static const radius = JourneyTokens.nextRadius + 9;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: center.dx - radius,
          top: center.dy - radius,
          width: radius * 2,
          height: radius * 2,
          child: IgnorePointer(
            child: Semantics(
              label: SeasonsCopy.goalProgress(progress),
              child: CustomPaint(
                key: const Key('journey_season_arc'),
                painter: _SeasonArcPainter(
                  fraction: progress.fraction,
                  colour: cs.tertiary,
                  track: cs.tertiary.withValues(alpha: 0.15),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SeasonArcPainter extends CustomPainter {
  _SeasonArcPainter({
    required this.fraction,
    required this.colour,
    required this.track,
  });

  final double fraction;
  final Color colour;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(2);
    final p =
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, math.pi * 2, false, p..color = track);
    if (fraction > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * fraction,
        false,
        p..color = colour,
      );
    }
  }

  @override
  bool shouldRepaint(_SeasonArcPainter old) =>
      old.fraction != fraction || old.colour != colour;
}

/// The year-end card (M340): "You reached 2 of 3. Set a new goal?" with
/// "Set a new goal" and "Not now" (which simply clears the old goal).
class JourneySeasonResultCard extends ConsumerWidget {
  const JourneySeasonResultCard({super.key, required this.progress});

  final SeasonGoalProgress progress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      key: const Key('journey_season_result'),
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 6),
      decoration: BoxDecoration(
        color: cs.tertiaryContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.wb_sunny_outlined, color: cs.onTertiaryContainer),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  SeasonsCopy.goalResult(progress),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: cs.onTertiaryContainer,
                  ),
                ),
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                key: const Key('season_result_later'),
                onPressed: () async {
                  await ref.read(seasonGoalStoreProvider).clearGoal();
                  ref.invalidate(seasonGoalProvider);
                },
                child: const Text('Not now'),
              ),
              FilledButton.tonal(
                key: const Key('season_result_new'),
                onPressed: () async {
                  await ref.read(seasonGoalStoreProvider).clearGoal();
                  ref.invalidate(seasonGoalProvider);
                  if (context.mounted) {
                    await showSeasonGoalSheet(
                      context,
                      year: DateTime.now().year,
                    );
                  }
                },
                child: const Text('Set a new goal'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
