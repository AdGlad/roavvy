import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_models/shared_models.dart';

import '../../core/providers.dart';
import 'heritage_result_widgets.dart' show kHeritageStarGold;

// Heritage Daily stats v2 (M374, ADR-200, flag `heritage_v2`): star chart,
// best region, average clue solved, passport count and a 30-day grid that
// shows stars as shapes.

/// Every finished day, newest first.
final heritageDayRowsProvider = FutureProvider<List<HeritageDayRow>>(
  (ref) => ref.watch(challengeStatsServiceProvider).heritageDayRows(),
);

/// Stamps in the Heritage Passport. Null until the passport exists (M375
/// overrides or replaces this); the stats card hides while it is null.
final heritagePassportCountProvider = Provider<int?>((_) => null);

/// "Days played" with the habit streak (it counts played days, not solved
/// ones); "Current Streak" otherwise.
String heritageStatsStreakLabel({required bool habit}) =>
    habit ? 'Days played' : 'Current Streak';

/// "Clue 2.4".
String averageClueLabel(double avg) => 'Clue ${avg.toStringAsFixed(1)}';

/// What VoiceOver reads for a 30-day grid cell.
String heritageGridCellLabel(String date, HeritageDayRow? row) {
  final d = DateFormat('d MMM').format(DateTime.parse(date));
  if (row == null) return '$d, not played';
  final stars = HeritageStats.starsOf(row);
  if (stars == 0) return '$d, played, not solved';
  return '$d, ${HeritageScore.semanticsLabel(stars)}';
}

// ── Star chart ───────────────────────────────────────────────────────────────

/// A Wordle-style histogram of days by stars: one labelled bar for 3★, 2★,
/// 1★ and missed. Each bar reads as "3 stars: 4 days".
class HeritageStarChart extends StatelessWidget {
  const HeritageStarChart({super.key, required this.distribution});

  final HeritageStarDistribution distribution;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final most = distribution.counts.fold<int>(0, (a, b) => a > b ? a : b);
    return Column(
      key: const Key('heritage-star-chart'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var s = HeritageScore.maxStars; s >= 0; s--)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Semantics(
              container: true,
              label: HeritageStats.barSemanticsLabel(
                s,
                distribution.daysWith(s),
              ),
              excludeSemantics: true,
              child: Row(
                key: Key('heritage-star-bar-$s'),
                children: [
                  SizedBox(
                    width: 64,
                    child: Text(
                      s == 0 ? 'Missed' : HeritageScore.starLine(s),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color:
                            s == 0
                                ? theme.colorScheme.onSurfaceVariant
                                : kHeritageStarGold,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, c) {
                        final n = distribution.daysWith(s);
                        final frac = most == 0 ? 0.0 : n / most;
                        return Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            constraints: BoxConstraints(
                              minWidth: 28,
                              maxWidth: c.maxWidth,
                            ),
                            width: c.maxWidth * frac,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            alignment: Alignment.centerRight,
                            decoration: BoxDecoration(
                              color:
                                  s == 0
                                      ? theme
                                          .colorScheme
                                          .surfaceContainerHighest
                                      : kHeritageStarGold.withValues(
                                        alpha: 0.35 + 0.2 * s,
                                      ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '$n',
                              key: Key('heritage-star-count-$s'),
                              style: theme.textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// ── 30-day star grid ─────────────────────────────────────────────────────────

/// The last 30 local days, today first. Each played day shows its stars as
/// star shapes (1–3), a missed day a dash, an unplayed day an empty outline,
/// so the grid never relies on colour.
class HeritageStarGrid extends StatelessWidget {
  const HeritageStarGrid({super.key, required this.rows, this.today});

  final List<HeritageDayRow> rows;

  /// Defaults to now (tests pin it).
  final DateTime? today;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final byDate = {for (final r in rows) r.date: r};
    final t = today ?? DateTime.now();
    final dates = List.generate(30, (i) {
      final d = DateTime(t.year, t.month, t.day - i);
      return DateFormat('yyyy-MM-dd').format(d);
    });
    return Wrap(
      key: const Key('heritage-star-grid'),
      spacing: 6,
      runSpacing: 6,
      children: [for (final date in dates) _cell(theme, date, byDate[date])],
    );
  }

  Widget _cell(ThemeData theme, String date, HeritageDayRow? row) {
    final label = heritageGridCellLabel(date, row);
    final Widget content;
    final Color bg;
    if (row == null) {
      bg = Colors.transparent;
      content = const SizedBox.shrink(key: Key('grid-empty'));
    } else {
      final stars = HeritageStats.starsOf(row);
      if (stars == 0) {
        bg = theme.colorScheme.surfaceContainerHighest;
        content = Icon(
          Icons.remove_rounded,
          key: const Key('grid-missed'),
          size: 16,
          color: theme.colorScheme.onSurfaceVariant,
        );
      } else {
        bg = kHeritageStarGold.withValues(alpha: 0.18);
        content = Row(
          key: Key('grid-stars-$stars'),
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < stars; i++)
              const Icon(Icons.star_rounded, size: 8, color: Color(0xFFB07F00)),
          ],
        );
      }
    }
    return Tooltip(
      message: label,
      child: Semantics(
        label: label,
        excludeSemantics: true,
        child: Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: content,
        ),
      ),
    );
  }
}

// ── Section ──────────────────────────────────────────────────────────────────

/// Stats v2: the star chart, best region, average clue solved, passport
/// count (when M375 provides it) and the 30-day star grid.
class HeritageStatsV2Section extends ConsumerWidget {
  const HeritageStatsV2Section({super.key, this.today});

  final DateTime? today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final rows = ref.watch(heritageDayRowsProvider).valueOrNull ?? const [];
    final sites = ref.watch(allWhsSitesProvider).valueOrNull ?? const [];
    final passport = ref.watch(heritagePassportCountProvider);
    final regionById = {for (final s in sites) s.siteId: s.region};
    final best = HeritageStats.bestRegion(rows, (id) => regionById[id]);
    final avg = HeritageStats.averageClueSolved(rows);

    Widget heading(String text) => Semantics(
      header: true,
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
    );

    return Column(
      key: const Key('heritage-stats-v2'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading('Stars'),
        const SizedBox(height: 12),
        HeritageStarChart(distribution: HeritageStats.distribution(rows)),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            if (best != null)
              _Fact(
                key: const Key('heritage-best-region'),
                icon: Icons.public_rounded,
                label: 'Best region',
                value: best,
              ),
            if (avg != null)
              _Fact(
                key: const Key('heritage-avg-clue'),
                icon: Icons.visibility_outlined,
                label: 'Average clue solved',
                value: averageClueLabel(avg),
              ),
            if (passport != null)
              _Fact(
                key: const Key('heritage-passport-count'),
                icon: Icons.menu_book_rounded,
                label: 'Passport stamps',
                value: '$passport',
              ),
          ],
        ),
        const SizedBox(height: 24),
        heading('Last 30 days'),
        const SizedBox(height: 12),
        HeritageStarGrid(rows: rows, today: today),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      label: '$label: $value',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minWidth: 140),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: theme.colorScheme.primary),
            const SizedBox(height: 8),
            Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
