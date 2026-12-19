import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../model/year_in_travel.dart';
import '../year_in_travel_providers.dart';
import '../year_recap_flags.dart';
import '../year_recap_launcher.dart';
import 'recap_season.dart';
import 'recap_theme.dart';

// The Year in Travel archive (M351, ADR-198 rule 8): every past year with a
// trip, plus the current year, any time of year.

/// The archive's years, newest first (see [recapArchiveYears]).
final recapArchiveYearsProvider = FutureProvider<List<int>>((ref) async {
  final trips = await ref.watch(tripListProvider.future);
  return recapArchiveYears(trips, ref.watch(yearInTravelClockProvider)());
});

/// The year the Stats year card shows and opens with `year_recap_v2` on:
/// the promoted year from 1 December to 31 January, else this year.
final recapStatsYearProvider = Provider<int>(
  (ref) => recapStatsYear(ref.watch(yearInTravelClockProvider)()),
);

/// The Stats year card's recap ([recapStatsYearProvider]'s year).
final recapStatsYearDataProvider = FutureProvider<YearInTravelData>(
  (ref) =>
      ref.watch(yearInTravelProvider(ref.watch(recapStatsYearProvider)).future),
);

/// Year chips in the recap header: tapping another year replaces the recap
/// with that year's (source `archive`). Hidden with `year_recap_v2` off or
/// when the archive has only one year.
class RecapYearChips extends ConsumerWidget {
  const RecapYearChips({super.key, required this.year});

  /// The year being shown.
  final int year;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(yearRecapV2Provider)) return const SizedBox.shrink();
    final years = ref.watch(recapArchiveYearsProvider).valueOrNull;
    if (years == null || years.length < 2) return const SizedBox.shrink();
    return SizedBox(
      height: 40,
      child: ListView(
        key: const Key('recap_year_chips'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          for (final y in years)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                key: Key('recap_year_$y'),
                label: Text('$y'),
                selected: y == year,
                showCheckmark: false,
                visualDensity: VisualDensity.compact,
                labelStyle: TextStyle(
                  color: y == year ? RecapColors.navy : Colors.white,
                  fontWeight: FontWeight.w700,
                ),
                selectedColor: RecapColors.gold,
                backgroundColor: Colors.black.withValues(alpha: 0.25),
                side: BorderSide(color: Colors.white.withValues(alpha: 0.4)),
                onSelected:
                    y == year
                        ? null
                        : (_) => unawaited(
                          openYearRecap(
                            context,
                            y,
                            YearRecapSource.archive,
                            replace: true,
                          ),
                        ),
              ),
            ),
        ],
      ),
    );
  }
}

/// "Earlier years" on Stats: opens any archived year's recap (source
/// `archive`). Hidden with `year_recap_v2` off or when there is no year
/// besides the one the Stats card already opens.
class RecapEarlierYearsRow extends ConsumerWidget {
  const RecapEarlierYearsRow({
    super.key,
    this.padding = const EdgeInsets.fromLTRB(16, 0, 16, 20),
  });

  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(yearRecapV2Provider)) return const SizedBox.shrink();
    final years = ref.watch(recapArchiveYearsProvider).valueOrNull;
    if (years == null) return const SizedBox.shrink();
    final cardYear = ref.watch(recapStatsYearProvider);
    final others = [
      for (final y in years)
        if (y != cardYear) y,
    ];
    if (others.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      key: const Key('recap_earlier_years'),
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Earlier years',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final y in others)
                ActionChip(
                  key: Key('recap_archive_$y'),
                  avatar: const Icon(Icons.play_circle_outline, size: 18),
                  label: Text('$y'),
                  onPressed:
                      () => unawaited(
                        openYearRecap(context, y, YearRecapSource.archive),
                      ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
