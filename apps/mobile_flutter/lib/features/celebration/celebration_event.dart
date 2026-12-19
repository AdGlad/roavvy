/// Events the [CelebrationQueue] takes in (M332, ADR-197).
enum CelebrationEventType {
  newTrips,
  newCountries,
  achievementUnlocked,
  levelUp,
  recordSet,
  surpriseBadge,

  /// A finished Heritage Daily day (M373, ADR-200 §4): 3 stars is a moment,
  /// 1–2 stars a beat, a miss nothing.
  heritageResult,
}

/// Short or full-screen (ADR-197 decision 3).
enum CelebrationTier {
  /// Under 1 s, light haptic: a routine trip, a repeat country, a minor
  /// badge.
  beat,

  /// Full-screen: a new continent, a country-count milestone, a level-up or
  /// a record.
  moment,
}

/// What a moment is about. Ordered by [importance] when a scan produces more
/// moments than the cap.
enum CelebrationMomentKind {
  countryCount(100),
  newContinent(90),
  levelUp(80),
  record(70),
  surpriseBadge(60),

  /// A three-star Heritage Daily solve (M373).
  heritageExpert(50);

  const CelebrationMomentKind(this.importance);

  /// Higher plays first.
  final int importance;
}

/// One thing that happened. Built from local data (a scan result, a level
/// change, a records diff) so it can play before any sync.
class CelebrationEvent {
  const CelebrationEvent._(
    this.type, {
    this.codes = const [],
    this.ids = const [],
    this.countBefore = 0,
    this.countAfter = 0,
    this.newContinents = const [],
    this.level,
    this.levelLabel,
    this.title,
    this.detail,
    this.stars = 0,
  });

  /// New trips (always a beat).
  factory CelebrationEvent.newTrips(List<String> tripIds) =>
      CelebrationEvent._(CelebrationEventType.newTrips, ids: tripIds);

  /// New countries. [countBefore] / [countAfter] are the visited-country
  /// totals around the scan; [newContinents] are continents visited for the
  /// first time.
  factory CelebrationEvent.newCountries({
    required List<String> codes,
    required int countBefore,
    required int countAfter,
    List<String> newContinents = const [],
  }) => CelebrationEvent._(
    CelebrationEventType.newCountries,
    codes: codes,
    countBefore: countBefore,
    countAfter: countAfter,
    newContinents: newContinents,
  );

  factory CelebrationEvent.achievementUnlocked(List<String> achievementIds) =>
      CelebrationEvent._(
        CelebrationEventType.achievementUnlocked,
        ids: achievementIds,
      );

  factory CelebrationEvent.levelUp({
    required int level,
    required String levelLabel,
  }) => CelebrationEvent._(
    CelebrationEventType.levelUp,
    level: level,
    levelLabel: levelLabel,
  );

  /// A personal record set or beaten (M335). [title] is the record name and
  /// [detail] its value in words.
  factory CelebrationEvent.recordSet({
    required String recordId,
    required String title,
    String? detail,
  }) => CelebrationEvent._(
    CelebrationEventType.recordSet,
    ids: [recordId],
    title: title,
    detail: detail,
  );

  factory CelebrationEvent.surpriseBadge({
    required String badgeId,
    required String title,
    String? detail,
  }) => CelebrationEvent._(
    CelebrationEventType.surpriseBadge,
    ids: [badgeId],
    title: title,
    detail: detail,
  );

  /// A Heritage Daily result (M373): [stars] (0–3) and the clues seen.
  factory CelebrationEvent.heritageResult({
    required int stars,
    required int cluesSeen,
  }) => CelebrationEvent._(
    CelebrationEventType.heritageResult,
    stars: stars,
    countAfter: cluesSeen,
  );

  final CelebrationEventType type;

  /// Heritage Daily stars (0–3); 0 for every other event.
  final int stars;
  final List<String> codes;
  final List<String> ids;
  final int countBefore;
  final int countAfter;
  final List<String> newContinents;
  final int? level;
  final String? levelLabel;
  final String? title;
  final String? detail;
}

/// A routine event, played briefly (the Journey reveal drops nodes in; the
/// scan flow plays the country celebration).
class CelebrationBeat {
  const CelebrationBeat(this.event);
  final CelebrationEvent event;
}

/// A full-screen moment.
class CelebrationMoment {
  const CelebrationMoment({
    required this.kind,
    required this.headline,
    required this.praise,
    this.number,
    this.rank = 0,
    this.codes = const [],
    this.badgeId,
  });

  final CelebrationMomentKind kind;

  /// The record or surprise badge id the moment is about, for "See all
  /// badges" (M363). Null for other moments.
  final String? badgeId;

  /// Big Archivo Black text, e.g. "COUNTRIES" under [number], or
  /// "NEW CONTINENT · ASIA".
  final String headline;

  /// Optional big number above [headline] ("10").
  final String? number;

  /// One line of praise.
  final String praise;

  /// Tie-break within a kind: higher plays first (the count for a country
  /// milestone, the level for a level-up).
  final int rank;

  /// Country codes the moment is about (for Share).
  final List<String> codes;

  /// One line for the summary card.
  String get summaryLine => number == null ? headline : '$number $headline';

  @override
  String toString() => 'CelebrationMoment(${kind.name}, $summaryLine)';
}

/// One scan's merged sequence: beats first, then at most the cap of moments
/// in order of importance, then a summary of the moments that did not fit,
/// then the commerce offer (always last).
class CelebrationSequence {
  const CelebrationSequence({
    this.beats = const [],
    this.moments = const [],
    this.summary = const [],
    this.offerCommerce = false,
  });

  final List<CelebrationBeat> beats;
  final List<CelebrationMoment> moments;
  final List<CelebrationMoment> summary;

  /// Whether the commerce step runs at the end. The step applies its own
  /// gates (ADR-180) and may show nothing.
  final bool offerCommerce;

  bool get hasCelebrations =>
      beats.isNotEmpty || moments.isNotEmpty || summary.isNotEmpty;

  static const empty = CelebrationSequence();
}
