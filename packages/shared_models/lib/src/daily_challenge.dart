/// A single typed clue in the Daily Heritage Challenge.
///
/// [type] is one of: `geography`, `category`, `historical`, `location`, `direct`.
/// Backwards-compatible: old Firestore documents emit plain strings; those are
/// parsed as `ChallengeClue(type: 'general', text: value)`.
class ChallengeClue {
  const ChallengeClue({required this.type, required this.text});

  final String type;
  final String text;

  factory ChallengeClue.fromJson(Object json) {
    if (json is String) {
      return ChallengeClue(type: 'general', text: json);
    }
    final m = json as Map<String, dynamic>;
    return ChallengeClue(
      type: m['type'] as String? ?? 'general',
      text: m['text'] as String,
    );
  }
}

/// The server-side document fetched from Firestore for a given date.
///
/// The date is the device's LOCAL calendar date (`YYYY-MM-DD`, M355): the
/// client asks for its own today, so everyone plays their own day.
///
/// Clues are ordered from hardest (index 0, shown first) to easiest (index 4).
class DailyChallenge {
  const DailyChallenge({
    required this.siteId,
    required this.clues,
    this.difficulty = 'medium',
    this.difficultyLevel,
    this.hook,
    this.nextRegion,
  });

  /// Parses a `daily_challenge/{date}` document. Tolerant: every M376 field
  /// is optional, and `difficulty` may be a String tier or (defensively) an
  /// int level.
  factory DailyChallenge.fromFirestore(Map<String, dynamic> data) {
    final rawDifficulty = data['difficulty'];
    final rawLevel = data['difficultyLevel'] ??
        (rawDifficulty is num ? rawDifficulty : null);
    final level = rawLevel is num ? rawLevel.toInt() : null;
    final validLevel = (level != null && level >= 1 && level <= 5) ? level : null;
    final String tier;
    if (rawDifficulty is String) {
      tier = rawDifficulty;
    } else if (validLevel == null) {
      tier = 'medium';
    } else {
      tier = validLevel <= 2 ? 'easy' : (validLevel == 3 ? 'medium' : 'hard');
    }
    final rawClues = data['clues'] as List<dynamic>? ?? const [];
    return DailyChallenge(
      siteId: data['siteId'] as String,
      clues: rawClues
          .map<ChallengeClue>((e) => ChallengeClue.fromJson(e as Object))
          .toList(),
      difficulty: tier,
      difficultyLevel: validLevel,
      hook: _nonEmpty(data['hook']),
      nextRegion: _nonEmpty(data['nextRegion']),
    );
  }

  static String? _nonEmpty(Object? v) =>
      v is String && v.trim().isNotEmpty ? v : null;

  /// UNESCO `id_no` matching [WorldHeritageSite.siteId] in the bundled dataset.
  final String siteId;

  /// Five progressive typed clues. Always length 5.
  final List<ChallengeClue> clues;

  /// Difficulty tier: `'easy'`, `'medium'`, or `'hard'`.
  final String difficulty;

  /// Difficulty level 1 (famous) – 5 (obscure) from the server schedule
  /// (M376). Null for documents written before M376.
  final int? difficultyLevel;

  /// One memorable line about the site, safe to show after the answer
  /// (never contains the site name). Null before M376.
  final String? hook;

  /// UNESCO region of the next day's site, for the "tomorrow" teaser.
  /// Null when unknown or before M376.
  final String? nextRegion;
}

/// Local progress state for a single day's Daily Heritage Challenge.
///
/// Persisted to the [DailyChallengeProgressTable] in Drift. Never synced to
/// Firestore — this is private per-device state (ADR-002).
class DailyChallengeProgress {
  const DailyChallengeProgress({
    required this.date,
    required this.siteId,
    required this.cluesRevealed,
    required this.guesses,
    required this.solved,
    this.solvedAtClue,
    this.failed = false,
    this.reveals = 0,
  });

  /// Local date string in `YYYY-MM-DD` format. Primary key in local DB.
  final String date;

  /// The [WorldHeritageSite.siteId] for this day's challenge.
  final String siteId;

  /// Number of clues revealed so far (1–5). Starts at 1 (first clue auto-shown).
  final int cluesRevealed;

  /// Wrong guesses submitted by the user. Does not include the correct answer
  /// and never includes clue reveals (M371 H3; see [reveals]).
  final List<String> guesses;

  /// Clues the user revealed by hand. Each still uses one of the five slots
  /// (M371), but it is not a guess: "wrong guesses" and Avg Guesses ignore it.
  /// Clues shown automatically after a wrong guess are not counted here.
  final int reveals;

  /// Slots used of the five: real guesses plus hand reveals.
  int get slotsUsed => guesses.length + reveals;

  /// Slots used of the five under the active rules. With [freeReveals]
  /// (M372, `heritage_v2`) a hand reveal is free: only wrong guesses use a
  /// slot, and [reveals] is kept for scoring (M373 stars). Without it, the
  /// M371 rule ([slotsUsed]).
  int slotsUsedWith({required bool freeReveals}) =>
      freeReveals ? guesses.length : slotsUsed;

  /// True once the user has correctly identified the site.
  final bool solved;

  /// Which clue was showing when the user solved it (1–5). Null until solved.
  final int? solvedAtClue;

  /// True when the user exhausted all 5 guesses without solving.
  final bool failed;

  DailyChallengeProgress copyWith({
    int? cluesRevealed,
    List<String>? guesses,
    bool? solved,
    int? solvedAtClue,
    bool? failed,
    int? reveals,
  }) {
    return DailyChallengeProgress(
      date: date,
      siteId: siteId,
      cluesRevealed: cluesRevealed ?? this.cluesRevealed,
      guesses: guesses ?? this.guesses,
      solved: solved ?? this.solved,
      solvedAtClue: solvedAtClue ?? this.solvedAtClue,
      failed: failed ?? this.failed,
      reveals: reveals ?? this.reveals,
    );
  }

  /// Splits a stored guess list from before M371, where each hand reveal was
  /// an empty `''` entry, into real guesses and a reveal count.
  static ({List<String> guesses, int reveals}) splitLegacyGuesses(
    List<String> stored,
  ) {
    final guesses = [
      for (final g in stored)
        if (g.trim().isNotEmpty) g,
    ];
    return (guesses: guesses, reveals: stored.length - guesses.length);
  }
}

/// Day one of the Heritage Daily: puzzle #1 was 31 May 2026.
final DateTime _kHeritageDayOne = DateTime.utc(2026, 5, 31);

/// The Heritage Daily number ("#204") for the LOCAL calendar day of [local]
/// (M371 H6), matching the puzzle the device fetches. Compared as calendar
/// days, so time zones and DST cannot shift it.
int heritagePuzzleNumber(DateTime local) =>
    DateTime.utc(local.year, local.month, local.day)
        .difference(_kHeritageDayOne)
        .inDays +
    1;
