import 'personal_records.dart';
import 'surprise_badges.dart';

/// What changed between two evaluations of records and surprise badges:
/// the input for the celebration queue (M332).
class JourneyRewardsDiff {
  const JourneyRewardsDiff({
    this.newRecords = const [],
    this.newSurprises = const [],
  });

  /// Records newly set: absent before, or strictly beaten. Ordered by
  /// [PersonalRecord.setAt], then id.
  final List<PersonalRecord> newRecords;

  /// Surprise badges newly unlocked. Ordered by unlock date, then id.
  final List<SurpriseUnlock> newSurprises;

  bool get isEmpty => newRecords.isEmpty && newSurprises.isEmpty;
}

/// Compares [previous] and [current] records / badges (M335).
///
/// - A record counts as new when it did not exist before, or its value
///   strictly beats the previous value. A changed holder at the same value
///   (a back-filled earlier trip that ties) or a worse value (a trip was
///   deleted) is silently adopted, never celebrated.
/// - With an empty [previous] (first run over a back-filled history) every
///   current record is new exactly once: one event per record.
JourneyRewardsDiff diffJourneyRewards({
  required Map<String, PersonalRecord> previousRecords,
  required Map<String, PersonalRecord> currentRecords,
  Map<String, SurpriseUnlock> previousSurprises = const {},
  Map<String, SurpriseUnlock> currentSurprises = const {},
}) {
  final records = <PersonalRecord>[
    for (final r in currentRecords.values)
      if (previousRecords[r.id] == null || r.beats(previousRecords[r.id]!)) r,
  ]..sort((a, b) {
      final c = a.setAt.compareTo(b.setAt);
      return c != 0 ? c : a.id.compareTo(b.id);
    });
  final surprises = <SurpriseUnlock>[
    for (final s in currentSurprises.values)
      if (!previousSurprises.containsKey(s.badgeId)) s,
  ]..sort((a, b) {
      final c = a.unlockedAt.compareTo(b.unlockedAt);
      return c != 0 ? c : a.badgeId.compareTo(b.badgeId);
    });
  return JourneyRewardsDiff(newRecords: records, newSurprises: surprises);
}
