import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../../data/daily_challenge_repository.dart';
import 'daily_challenge_service.dart';
import 'daily_challenge_stats.dart';
import 'guess_normalizer.dart';
import 'hot_cold_feedback.dart';

// ── Guess result ──────────────────────────────────────────────────────────────

/// Distance + directional feedback for a wrong guess. In-memory only.
class GuessResult {
  const GuessResult({
    required this.guess,
    required this.distanceKm,
    required this.direction,
    required this.hotColdLabel,
    required this.hotColdEmoji,
    required this.hotColdColor,
    this.rightCountry = false,
  });

  final String guess;
  final double distanceKm;

  /// Cardinal direction from guessed site to target, e.g. `'north-east'`.
  final String direction;
  final String hotColdLabel;
  final String hotColdEmoji;
  final Color hotColdColor;

  /// A different site in the answer's country (M372, ADR-200 §2). Partial
  /// credit only: not solved, and the guess still uses a slot.
  final bool rightCountry;
}

// ── State ─────────────────────────────────────────────────────────────────────

/// Loaded state for the Daily Heritage Challenge screen.
class DailyChallengeState {
  const DailyChallengeState({
    required this.challenge,
    required this.progress,
    required this.site,
    this.submitting = false,
    this.lastGuessResult,
  });

  /// The server-side clues document from Firestore (M133).
  final DailyChallenge challenge;

  /// Local progress for today (clues revealed, guesses, solved state).
  final DailyChallengeProgress progress;

  /// The resolved [WorldHeritageSite] for today's challenge.
  final WorldHeritageSite site;

  /// True while a guess is being persisted. Prevents double-submit.
  final bool submitting;

  /// Hot/cold result from the most recent wrong guess. Null until first guess,
  /// and null after a guess that can't be located (M371 H5).
  final GuessResult? lastGuessResult;

  /// Maximum number of wrong guesses allowed before game ends.
  static const int maxGuesses = 5;

  DailyChallengeState copyWith({
    DailyChallengeProgress? progress,
    bool? submitting,
    GuessResult? lastGuessResult,
    bool clearLastGuessResult = false,
  }) {
    return DailyChallengeState(
      challenge: challenge,
      progress: progress ?? this.progress,
      site: site,
      submitting: submitting ?? this.submitting,
      lastGuessResult:
          clearLastGuessResult ? null : lastGuessResult ?? this.lastGuessResult,
    );
  }
}

// ── Notifier ──────────────────────────────────────────────────────────────────

/// Drives the [DailyChallengeScreen]. Initial state is provided by the
/// provider after composing the three async dependencies (challenge,
/// progress, sites). Mutations persist via [DailyChallengeRepository].
class DailyChallengeNotifier
    extends StateNotifier<AsyncValue<DailyChallengeState>> {
  DailyChallengeNotifier({
    required AsyncValue<DailyChallengeState> initial,
    required DailyChallengeRepository repo,
    required List<WorldHeritageSite> allSites,
    required ChallengeStatsService statsService,
    Future<void> Function()? onGameEnded,
    this.freeReveals = false,
    this.practice = false,
  }) : _repo = repo,
       _allSites = allSites,
       _stats = statsService,
       _onGameEnded = onGameEnded,
       super(initial);

  final DailyChallengeRepository _repo;
  final List<WorldHeritageSite> _allSites;
  final ChallengeStatsService _stats;

  /// M372 (`heritage_v2`): hand reveals are free. They are still counted in
  /// [DailyChallengeProgress.reveals] (for M373 stars) but never use one of
  /// the five guesses, so only wrong guesses (or giving up) end the game.
  final bool freeReveals;

  /// M377 (`heritage_v2`): a past day played from the practice archive.
  /// Rows are saved and recorded as practice, so the streak never sees them.
  final bool practice;

  /// Saves [progress], marked as practice in practice mode.
  Future<void> _save(DailyChallengeProgress progress) =>
      _repo.save(progress, practice: practice);

  /// Guesses left of [DailyChallengeState.maxGuesses] under the active rules.
  int guessesLeft(DailyChallengeProgress progress) =>
      DailyChallengeState.maxGuesses -
      progress.slotsUsedWith(freeReveals: freeReveals);

  /// Runs after today's game ends (solved or failed) and is recorded; the
  /// provider uses it to cancel the streak reminder (M355 B2).
  final Future<void> Function()? _onGameEnded;

  /// Records a finished game, then notifies [_onGameEnded].
  Future<void> _record({
    required String date,
    required String siteId,
    required bool solved,
    required int guessesUsed,
    required int cluesUsed,
  }) async {
    await _stats.record(
      date: date,
      siteId: siteId,
      solved: solved,
      guessesUsed: guessesUsed,
      cluesUsed: cluesUsed,
      practice: practice,
    );
    await _onGameEnded?.call();
  }

  /// Updates state when the underlying async providers change (e.g. loading →
  /// data). Called from the provider when `initial` changes.
  void update(AsyncValue<DailyChallengeState> next) {
    // Don't regress data → loading (happens when provider rebuilds).
    if (state is AsyncData && next is AsyncLoading) return;
    state = next;
  }

  // ── Actions ────────────────────────────────────────────────────────────────

  /// Immediately ends the game as failed — triggered by "Reveal Answer" button.
  Future<void> revealAnswer() async {
    final current = state.valueOrNull;
    if (current == null || current.progress.solved || current.progress.failed) {
      return;
    }
    final updated = current.progress.copyWith(failed: true);
    await _save(updated);
    await _record(
      date: updated.date,
      siteId: updated.siteId,
      solved: false,
      guessesUsed: updated.guesses.length,
      cluesUsed: updated.cluesRevealed,
    );
    if (mounted) {
      state = AsyncValue.data(
        current.copyWith(progress: updated, submitting: false),
      );
    }
  }

  /// Reveals the next clue. No-op if already at clue 5 or solved/failed.
  ///
  /// [costGuess] — when true (default), the reveal uses one of the five slots
  /// and is counted in [DailyChallengeProgress.reveals] (never as a guess,
  /// M371 H3). Pass false when the reveal is triggered automatically after a
  /// wrong guess (that guess already cost a slot). With [freeReveals] a hand
  /// reveal is still counted in `reveals` but never uses a slot (M372).
  Future<void> revealNextClue({bool costGuess = true}) async {
    final current = state.valueOrNull;
    if (current == null || current.progress.solved || current.progress.failed) {
      return;
    }
    if (current.progress.cluesRevealed >= 5) return;

    final updated = current.progress.copyWith(
      cluesRevealed: current.progress.cluesRevealed + 1,
      reveals: current.progress.reveals + (costGuess ? 1 : 0),
    );
    // If spending the last guess slot on a reveal, fail the game. With free
    // reveals (M372) a reveal never uses a slot.
    final slotsExhausted =
        costGuess &&
        !freeReveals &&
        updated.slotsUsed >= DailyChallengeState.maxGuesses;
    final finalProgress =
        slotsExhausted ? updated.copyWith(failed: true) : updated;
    if (slotsExhausted) {
      await _record(
        date: finalProgress.date,
        siteId: finalProgress.siteId,
        solved: false,
        guessesUsed: finalProgress.guesses.length,
        cluesUsed: finalProgress.cluesRevealed,
      );
    }
    state = AsyncValue.data(current.copyWith(progress: finalProgress));
    await _save(finalProgress);
  }

  /// Submits [input] (an official site name from autocomplete) as a guess.
  /// Returns true if correct.
  ///
  /// [siteId] is the id of the autocomplete pick: the guess is correct only
  /// when it equals the answer's id (M371 H1). Without it, only an exact
  /// name match counts.
  ///
  /// No-op if already solved, failed, or submitting.
  /// On the 5th wrong guess, sets `failed = true` and triggers the result overlay.
  Future<bool> submitGuess(String input, {String? siteId}) async {
    final current = state.valueOrNull;
    if (current == null ||
        current.progress.solved ||
        current.progress.failed ||
        current.submitting) {
      return false;
    }

    state = AsyncValue.data(current.copyWith(submitting: true));

    final isCorrect = isCorrectGuess(
      input: input,
      pickedSiteId: siteId,
      answerSiteId: current.site.siteId,
      answerName: current.site.name,
    );

    if (isCorrect) {
      final updated = current.progress.copyWith(
        solved: true,
        solvedAtClue: current.progress.cluesRevealed,
      );
      await _save(updated);
      await _record(
        date: updated.date,
        siteId: updated.siteId,
        solved: true,
        guessesUsed: updated.guesses.length,
        cluesUsed: updated.cluesRevealed,
      );
      if (mounted) {
        state = AsyncValue.data(
          current.copyWith(
            progress: updated,
            submitting: false,
            clearLastGuessResult: true,
          ),
        );
      }
      return true;
    }

    // Wrong guess — compute hot/cold feedback.
    final guessResult = _buildGuessResult(input, siteId, current.site);
    final newGuesses = [...current.progress.guesses, input.trim()];
    final withGuess = current.progress.copyWith(guesses: newGuesses);
    final exhausted =
        withGuess.slotsUsedWith(freeReveals: freeReveals) >=
        DailyChallengeState.maxGuesses;
    final updated = withGuess.copyWith(failed: exhausted);
    await _save(updated);
    if (exhausted) {
      await _record(
        date: updated.date,
        siteId: updated.siteId,
        solved: false,
        guessesUsed: updated.guesses.length,
        cluesUsed: updated.cluesRevealed,
      );
    }
    if (mounted) {
      state = AsyncValue.data(
        current.copyWith(
          progress: updated,
          submitting: false,
          lastGuessResult: guessResult,
          // H5: no hot/cold chip when the guess can't be located.
          clearLastGuessResult: guessResult == null,
        ),
      );
    }
    return false;
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  /// Builds a [GuessResult] by finding the guessed site in [_allSites] (by
  /// [siteId], else by exact name) and computing distance + bearing to the
  /// challenge [target]. Null when the guess can't be located (M371 H5):
  /// falling back to the target used to show "0 km, On fire".
  GuessResult? _buildGuessResult(
    String input,
    String? siteId,
    WorldHeritageSite target,
  ) {
    final normalised = normalizeForGuess(input);
    final guessedSite =
        (siteId != null
            ? _allSites.where((s) => s.siteId == siteId).firstOrNull
            : null) ??
        (normalised.isEmpty
            ? null
            : _allSites
                .where((s) => normalizeForGuess(s.name) == normalised)
                .firstOrNull);
    if (guessedSite == null) return null;
    final km = distanceKm(
      guessedSite.latitude,
      guessedSite.longitude,
      target.latitude,
      target.longitude,
    );
    final bearing = bearingDeg(
      guessedSite.latitude,
      guessedSite.longitude,
      target.latitude,
      target.longitude,
    );
    final direction = cardinalDirection(bearing);
    final rating = hotColdRating(km);
    final rightCountry = isRightCountryGuess(
      guessSiteId: guessedSite.siteId,
      guessCountryCodes: countryCodesOfSite(guessedSite.siteId, _allSites),
      answerSiteId: target.siteId,
      answerCountryCodes: {
        target.countryCode,
        ...countryCodesOfSite(target.siteId, _allSites),
      },
    );
    return GuessResult(
      guess: input.trim(),
      distanceKm: km,
      direction: direction,
      hotColdLabel: rating.label,
      hotColdEmoji: rating.emoji,
      hotColdColor: rating.color,
      rightCountry: rightCountry,
    );
  }
}

// ── Helper: build initial state from resolved deps ────────────────────────────

/// Constructs a [DailyChallengeState] from the three resolved async values.
///
/// Throws [StateError] if the site referenced by [challenge.siteId] is not
/// present in [allSites] (indicates a data integrity issue).
DailyChallengeState buildInitialChallengeState({
  required DailyChallenge challenge,
  required DailyChallengeProgress? savedProgress,
  required List<WorldHeritageSite> allSites,
  String? date,
}) {
  final site = allSites.where((s) => s.siteId == challenge.siteId).firstOrNull;
  if (site == null) {
    throw StateError(
      'WHS site ${challenge.siteId} not found in bundled dataset',
    );
  }
  // M377: a practice day plays the puzzle of its own (past) date.
  final today = date ?? todayLocal();
  // Discard saved progress if the siteId changed (e.g. challenge was corrected
  // server-side). Using stale progress for a different site would show the
  // challenge as already solved / partially played when it is actually fresh.
  final validProgress =
      (savedProgress != null && savedProgress.siteId == challenge.siteId)
          ? savedProgress
          : null;
  final progress =
      validProgress ??
      DailyChallengeProgress(
        date: today,
        siteId: challenge.siteId,
        cluesRevealed: 1,
        guesses: const [],
        solved: false,
      );
  return DailyChallengeState(
    challenge: challenge,
    progress: progress,
    site: site,
  );
}
