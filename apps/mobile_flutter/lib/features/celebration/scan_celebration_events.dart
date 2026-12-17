import 'package:shared_models/shared_models.dart';

import 'celebration_event.dart';

/// Builds the celebration events for one scan from local data (M332).
///
/// [previousCodes] are the countries visited before the scan; [newCodes]
/// the countries it found. A continent counts as new when none of
/// [previousCodes] is on it. [levelUp] is the new level when the scan
/// crossed one not yet celebrated.
///
/// [perCountryBeats] (the Journey reveal, M332) emits one `newCountries`
/// event per country, in [newCodes] order, each moving the count by one, so
/// every country gets its own stamp beat. Each new continent is still a
/// moment exactly once; a scan crossing two count thresholds (say 5 and 10)
/// gets a moment for each, under the planner's cap.
List<CelebrationEvent> buildScanCelebrationEvents({
  required Iterable<String> previousCodes,
  required List<String> newCodes,
  List<String> newTripIds = const [],
  List<String> newAchievementIds = const [],
  ({int level, String label})? levelUp,
  JourneyRewardsDiff rewards = const JourneyRewardsDiff(),
  bool perCountryBeats = false,
}) {
  final before = previousCodes.toSet()..removeAll(newCodes);
  final events = <CelebrationEvent>[];

  if (newTripIds.isNotEmpty) {
    events.add(CelebrationEvent.newTrips(newTripIds));
  }
  if (newCodes.isNotEmpty) {
    final knownContinents = {
      for (final c in before)
        if (kCountryContinent[c] != null) kCountryContinent[c]!,
    };
    final newContinents = <String>[];
    for (final c in newCodes) {
      final continent = kCountryContinent[c];
      if (continent != null &&
          !knownContinents.contains(continent) &&
          !newContinents.contains(continent)) {
        newContinents.add(continent);
      }
    }
    if (perCountryBeats) {
      final unique = <String>[];
      for (final c in newCodes) {
        if (!unique.contains(c)) unique.add(c);
      }
      final announced = <String>{};
      for (var i = 0; i < unique.length; i++) {
        final continent = kCountryContinent[unique[i]];
        final isNewContinent =
            continent != null &&
            newContinents.contains(continent) &&
            announced.add(continent);
        events.add(
          CelebrationEvent.newCountries(
            codes: [unique[i]],
            countBefore: before.length + i,
            countAfter: before.length + i + 1,
            newContinents: isNewContinent ? [continent] : const [],
          ),
        );
      }
    } else {
      events.add(
        CelebrationEvent.newCountries(
          codes: newCodes,
          countBefore: before.length,
          countAfter: before.length + newCodes.toSet().length,
          newContinents: newContinents,
        ),
      );
    }
  }
  if (newAchievementIds.isNotEmpty) {
    events.add(CelebrationEvent.achievementUnlocked(newAchievementIds));
  }
  if (levelUp != null) {
    events.add(
      CelebrationEvent.levelUp(level: levelUp.level, levelLabel: levelUp.label),
    );
  }
  for (final r in rewards.newRecords) {
    events.add(
      CelebrationEvent.recordSet(
        recordId: r.id,
        title: recordTitle(r.id),
        detail: recordDetail(r),
      ),
    );
  }
  for (final s in rewards.newSurprises) {
    final badge = kSurpriseBadges.where((b) => b.id == s.badgeId).firstOrNull;
    events.add(
      CelebrationEvent.surpriseBadge(
        badgeId: s.badgeId,
        title: badge?.title ?? 'Surprise badge',
        detail: badge?.description,
      ),
    );
  }
  return events;
}

/// Display name for a [PersonalRecordIds] id.
String recordTitle(String id) => switch (id) {
  PersonalRecordIds.longestTrip => 'Longest trip',
  PersonalRecordIds.mostCountriesInYear => 'Most countries in a year',
  PersonalRecordIds.mostContinentsInYear => 'Most continents in a year',
  PersonalRecordIds.mostPhotosOnTrip => 'Most photos on a trip',
  PersonalRecordIds.furthestNorth => 'Furthest north',
  PersonalRecordIds.furthestSouth => 'Furthest south',
  PersonalRecordIds.furthestEast => 'Furthest east',
  PersonalRecordIds.furthestWest => 'Furthest west',
  _ => 'Personal record',
};

/// One line describing [r]'s value, or null for the compass records (their
/// raw degrees read poorly).
String? recordDetail(PersonalRecord r) {
  final v = r.value.round();
  return switch (r.id) {
    PersonalRecordIds.longestTrip => '$v nights — your longest trip yet.',
    PersonalRecordIds.mostCountriesInYear =>
      '$v countries in ${r.year ?? 'one year'}. Your best year yet.',
    PersonalRecordIds.mostContinentsInYear =>
      '$v continents in ${r.year ?? 'one year'}. Your best year yet.',
    PersonalRecordIds.mostPhotosOnTrip => '$v photos on one trip.',
    _ => null,
  };
}
