import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:intl/intl.dart';
import 'package:shared_models/shared_models.dart';

/// Returns today's date as a `YYYY-MM-DD` string in the device's local timezone.
/// Using local time means the challenge resets at the user's local midnight,
/// matching the convention used by Wordle and similar daily games.
/// [now] (local wall-clock time) is injectable for tests.
String todayLocal([DateTime? now]) =>
    DateFormat('yyyy-MM-dd').format(now ?? DateTime.now());

/// Fetches the daily challenge document from Firestore.
///
/// Documents are keyed by local date (`YYYY-MM-DD`) so the challenge resets
/// at the user's local midnight.
///
/// Generation is handled entirely by [prefetch] / [forceRefresh]. [fetchToday]
/// only reads — if the document does not yet exist it throws immediately
/// rather than blocking on a slow Cloud Function call.
class DailyChallengeService {
  /// [firestore] may be injected for testing; defaults to the singleton instance.
  const DailyChallengeService({FirebaseFirestore? firestore})
    : _firestore = firestore;

  final FirebaseFirestore? _firestore;

  FirebaseFirestore get _fs => _firestore ?? FirebaseFirestore.instance;

  /// Reads `daily_challenge/{YYYY-MM-DD}` for today (local time).
  ///
  /// Returns immediately. Throws [DailyChallengeUnavailable] when the document
  /// is missing (generation still in progress) or on network errors.
  /// Callers should show a retry prompt; [prefetch] generates the doc in the
  /// background and the retry will succeed once it's written.
  Future<DailyChallenge> fetchToday() => fetchForDate(todayLocal());

  /// Reads `daily_challenge/{date}` for any [date] (`YYYY-MM-DD`). Used for
  /// today and, in the practice archive (M377), for past days: the rules let
  /// any signed-in user read every date's document. Throws
  /// [DailyChallengeUnavailable] when missing or unreachable.
  Future<DailyChallenge> fetchForDate(String date) async {
    try {
      final doc = await _fs
          .collection('daily_challenge')
          .doc(date)
          .get()
          .timeout(const Duration(seconds: 15));

      if (!doc.exists || doc.data() == null) {
        throw const DailyChallengeUnavailable();
      }
      return _parse(doc.data()!);
    } on TimeoutException {
      throw const DailyChallengeUnavailable();
    } on FirebaseException {
      throw const DailyChallengeUnavailable();
    }
  }

  /// M377: the puzzles from [from] (inclusive) to [toExclusive], by document
  /// id (local date keys sort as strings). Only the date and difficulty are
  /// returned, so the practice list never spoils a site. Throws
  /// [DailyChallengeUnavailable] on network errors.
  Future<List<PracticeCandidate>> listRange({
    required String from,
    required String toExclusive,
  }) async {
    try {
      final snap = await _fs
          .collection('daily_challenge')
          .where(FieldPath.documentId, isGreaterThanOrEqualTo: from)
          .where(FieldPath.documentId, isLessThan: toExclusive)
          .get()
          .timeout(const Duration(seconds: 15));
      final out = <PracticeCandidate>[];
      for (final doc in snap.docs) {
        final data = doc.data();
        if (data['siteId'] is! String) continue;
        final c = _parse(data);
        if (c.clues.isEmpty) continue;
        out.add(
          PracticeCandidate(
            date: doc.id,
            difficulty: c.difficulty,
            difficultyLevel: c.difficultyLevel,
          ),
        );
      }
      return out;
    } on TimeoutException {
      throw const DailyChallengeUnavailable();
    } on FirebaseException {
      throw const DailyChallengeUnavailable();
    }
  }

  /// Fire-and-forget: asks the Cloud Function to generate today's document in
  /// the background. Called on every app start so the document is ready before
  /// the user opens the challenge screen. Swallows all errors.
  void prefetch() {
    FirebaseFunctions.instance
        .httpsCallable(
          'getDailyChallenge',
          options: HttpsCallableOptions(timeout: const Duration(seconds: 90)),
        )
        .call({'date': todayLocal()})
        .ignore();
  }

  /// Calls the Cloud Function to force-regenerate today's challenge, then
  /// reads the result. Used by the manual refresh button.
  Future<DailyChallenge> forceRefresh() async {
    final date = todayLocal();
    try {
      await FirebaseFunctions.instance
          .httpsCallable(
            'getDailyChallenge',
            options: HttpsCallableOptions(timeout: const Duration(seconds: 90)),
          )
          .call({'date': date});
      return fetchToday();
    } on FirebaseException {
      throw const DailyChallengeUnavailable();
    }
  }

  /// M373: reads the M376 fields too (`difficultyLevel`, `hook`,
  /// `nextRegion`); all optional, so older documents still parse.
  static DailyChallenge _parse(Map<String, dynamic> data) =>
      DailyChallenge.fromFirestore(data);
}

/// Thrown when today's challenge document is missing or unreachable.
class DailyChallengeUnavailable implements Exception {
  const DailyChallengeUnavailable();

  @override
  String toString() => 'DailyChallengeUnavailable';
}
