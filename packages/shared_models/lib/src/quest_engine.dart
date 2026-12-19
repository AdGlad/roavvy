/// Daily quests (M360, ADR-199): three small tasks a day on the Play hub,
/// chosen deterministically from the local date and what the user can
/// actually do. Pure: no clock, no storage.

/// A local app event that can complete a quest. Emitted by the features
/// (challenge, memories, trips, share, World Leap, country page, scan).
/// Stored by name, so values may be added but never renamed.
enum QuestEvent {
  challengePlayed,
  worldLeapRun,
  memoryOpened,
  tripDatesAdded,
  shareCompleted,
  countryPageOpened,
  scanCompleted,
}

/// A quest in the catalogue. Stored by name, so values may be added but
/// never renamed.
enum QuestKind {
  heritageChallenge(QuestEvent.challengePlayed, travel: false),
  worldLeapRun(QuestEvent.worldLeapRun, travel: false),
  openMemory(QuestEvent.memoryOpened, travel: true),
  addTripDates(QuestEvent.tripDatesAdded, travel: true),
  shareCard(QuestEvent.shareCompleted, travel: true),
  visitCountryPage(QuestEvent.countryPageOpened, travel: true),
  scanPhotos(QuestEvent.scanCompleted, travel: true);

  const QuestKind(this.event, {required this.travel});

  /// The event that completes this quest.
  final QuestEvent event;

  /// True when the quest points into the travel features (not a game).
  final bool travel;

  static QuestKind? byName(String name) {
    for (final k in values) {
      if (k.name == name) return k;
    }
    return null;
  }
}

/// What the user can do today, so impossible quests are never offered.
class QuestEligibility {
  const QuestEligibility({
    this.visitedCountries = 0,
    this.tripsWithPhotos = 0,
    this.undatedCountries = 0,
  });

  /// Countries on the map.
  final int visitedCountries;

  /// Trips with at least one photo (a memory to open).
  final int tripsWithPhotos;

  /// Visited countries with no trip, so no dates yet.
  final int undatedCountries;

  bool allows(QuestKind kind) => switch (kind) {
        QuestKind.heritageChallenge => true,
        QuestKind.worldLeapRun => true,
        QuestKind.openMemory => tripsWithPhotos > 0,
        QuestKind.addTripDates => undatedCountries > 0,
        QuestKind.shareCard => visitedCountries > 0,
        QuestKind.visitCountryPage => visitedCountries > 0,
        // Only for someone with nothing on the map yet: their next step.
        QuestKind.scanPhotos => visitedCountries == 0,
      };
}

/// Daily quest selection, completion and the monthly badge rule.
abstract final class QuestEngine {
  /// Quests offered per day.
  static const questsPerDay = 3;

  /// Travel quests per day when that many are possible.
  static const minTravelQuests = 2;

  /// Quest days in a calendar month that earn the monthly badge.
  static const questDaysForMonthlyBadge = 10;

  /// Today's quests for local [date] (`YYYY-MM-DD`): the same date and
  /// eligibility always give the same quests. At least [minTravelQuests]
  /// point into travel features whenever that many are possible; never an
  /// impossible quest. Returned in catalogue order.
  static List<QuestKind> select({
    required String date,
    required QuestEligibility eligibility,
  }) {
    final rng = _Rng(_fnv1a(date));
    final travel = [
      for (final k in QuestKind.values)
        if (k.travel && eligibility.allows(k)) k,
    ];
    final play = [
      for (final k in QuestKind.values)
        if (!k.travel && eligibility.allows(k)) k,
    ];
    rng.shuffle(travel);
    rng.shuffle(play);

    final picked = <QuestKind>[];
    final travelFirst =
        travel.length < minTravelQuests ? travel.length : minTravelQuests;
    picked.addAll(travel.take(travelFirst));
    final rest = [...travel.skip(travelFirst), ...play];
    rng.shuffle(rest);
    for (final k in rest) {
      if (picked.length >= questsPerDay) break;
      picked.add(k);
    }
    picked.sort((a, b) => a.index.compareTo(b.index));
    return picked;
  }

  /// The quests in [quests] completed by today's [events].
  static Set<QuestKind> completed(
    Iterable<QuestKind> quests,
    Iterable<QuestEvent> events,
  ) {
    final seen = events.toSet();
    return {
      for (final q in quests)
        if (seen.contains(q.event)) q,
    };
  }

  /// True when every quest of the day is done.
  static bool allDone(List<QuestKind> quests, Iterable<QuestEvent> events) =>
      quests.isNotEmpty && completed(quests, events).length == quests.length;

  /// Quest days (`YYYY-MM-DD`, a day with all quests done) in [year]/[month].
  static int questDaysInMonth(Iterable<String> questDays, int year, int month) {
    final prefix = monthKey(year, month);
    return questDays.where((d) => d.startsWith('$prefix-')).toSet().length;
  }

  /// `YYYY-MM` for [year]/[month].
  static String monthKey(int year, int month) =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}';

  /// Whether the monthly badge is due now: enough quest days and not yet
  /// awarded for that month.
  static bool monthlyBadgeDue({
    required int questDays,
    required bool alreadyAwarded,
  }) =>
      !alreadyAwarded && questDays >= questDaysForMonthlyBadge;
}

/// FNV-1a 32-bit: stable across runs and platforms (unlike String.hashCode).
int _fnv1a(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h ^= c;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return h;
}

/// Small xorshift32 generator; deterministic for a seed.
class _Rng {
  _Rng(int seed) : _s = seed == 0 ? 0x9e3779b9 : seed;

  int _s;

  int next(int max) {
    var x = _s;
    x ^= (x << 13) & 0xffffffff;
    x ^= x >> 17;
    x ^= (x << 5) & 0xffffffff;
    _s = x & 0xffffffff;
    return _s % max;
  }

  void shuffle<T>(List<T> list) {
    for (var i = list.length - 1; i > 0; i--) {
      final j = next(i + 1);
      final t = list[i];
      list[i] = list[j];
      list[j] = t;
    }
  }
}
