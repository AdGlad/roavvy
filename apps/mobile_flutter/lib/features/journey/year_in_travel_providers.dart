import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import 'journey_flags.dart';
import 'model/year_in_travel.dart';

/// The clock the Year in Travel entry reads; overridden in tests.
final yearInTravelClockProvider = Provider<DateTime Function()>(
  (_) => DateTime.now,
);

/// The year the Year in Travel entry recaps (M339), or null when the entry
/// is hidden: outside 1 December – 31 January, or with `journey_v2_phase3`
/// off.
final yearInTravelEntryYearProvider = Provider<int?>((ref) {
  if (!ref.watch(journeyFlagsProvider).phase3) return null;
  return yearInTravelEntryYear(ref.watch(yearInTravelClockProvider)());
});

/// The Year in Travel recap for a year, from [tripListProvider] and the
/// trip-unit gap the Journey path uses (M334).
final yearInTravelProvider = FutureProvider.family<YearInTravelData, int>((
  ref,
  year,
) async {
  final trips = await ref.watch(tripListProvider.future);
  final gap = ref.watch(journeyTripUnitGapDaysProvider);
  return YearInTravelData.build(trips, year, gapDays: gap);
});

/// The current calendar year's recap ("your year so far"), for surfaces that
/// show this year's counts outside the recap: the Stats year card and the
/// Map banner (M346, ADR-198: one data source). Not gated by the phase-3
/// flag or the December/January window.
final currentYearInTravelProvider = FutureProvider<YearInTravelData>((ref) {
  final year = ref.watch(yearInTravelClockProvider)().year;
  return ref.watch(yearInTravelProvider(year).future);
});
