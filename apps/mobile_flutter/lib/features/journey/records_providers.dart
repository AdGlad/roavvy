import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../../core/providers.dart';

/// Current personal records (M335, ADR-197), computed from [tripListProvider]
/// by the pure [RecordsEngine]. Keyed by [PersonalRecordIds] id.
///
/// No UI reads this yet: the path nodes (M327) and the celebration queue
/// (M332) will, together with [diffJourneyRewards].
final personalRecordsProvider = FutureProvider<Map<String, PersonalRecord>>((
  ref,
) async {
  final trips = await ref.watch(tripListProvider.future);
  return RecordsEngine.compute(trips);
});

/// Surprise badges unlocked by the current trips (M335). Hidden badges are
/// in [kSurpriseBadges]; nothing is persisted or celebrated yet.
final surpriseBadgesProvider = FutureProvider<Map<String, SurpriseUnlock>>((
  ref,
) async {
  final trips = await ref.watch(tripListProvider.future);
  return SurpriseBadgeEngine.evaluate(trips);
});
