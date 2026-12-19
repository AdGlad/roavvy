import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_models/shared_models.dart';

import '../../../core/heritage_flags.dart';
import '../../../core/providers.dart';
import '../../../core/ux_v3_flags.dart';
import '../../../data/db/roavvy_database.dart';
import '../../heritage_passport/passport_providers.dart'
    show passportDayRowsProvider;
import '../daily_challenge_notifier.dart';
import '../daily_challenge_service.dart';
import '../habit_streak_xp.dart';
import '../heritage_result.dart' show heritageAwardedXpProvider;

// Heritage Daily practice archive (M377, ADR-200, flag `heritage_v2`).
//
// Past days the user missed, played with the same game screen. Practice rows
// are stored with `practice = 1`: they become passport stamps and practice
// stats, but never the streak, the win rate or the daily star chart, and XP
// only inside the shared side-quest cap. A day finished as the daily is never
// offered again.

/// The practice day the game screen is playing, or null for today's daily.
/// Overridden only inside [PracticeChallengeScope] (practice_screen.dart).
final challengePracticeDateProvider = Provider<String?>((_) => null);

/// Reads past `daily_challenge/{date}` documents (tests override it).
final practiceChallengeServiceProvider = Provider<DailyChallengeService>(
  (_) => const DailyChallengeService(),
);

/// The local wall clock for "today" (tests pin it).
final practiceClockProvider = Provider<DateTime Function()>(
  (_) => DateTime.now,
);

String _todayKey(Ref ref) =>
    DateFormat('yyyy-MM-dd').format(ref.read(practiceClockProvider)());

/// What the device already holds about past days.
class PracticeLocalState {
  const PracticeLocalState({
    this.dailyPlayed = const {},
    this.practisedStars = const {},
    this.inProgress = const {},
  });

  /// Days finished as the daily: never practised.
  final Set<String> dailyPlayed;

  /// Days finished as practice, with their stars.
  final Map<String, int> practisedStars;

  /// Days started but not finished (practice, or a daily left unfinished on
  /// its own day, which never counted for the streak).
  final Set<String> inProgress;
}

/// Reads [PracticeLocalState] from the challenge tables.
Future<PracticeLocalState> loadPracticeLocalState(RoavvyDatabase db) async {
  final stats = await db.select(db.challengeStatsTable).get();
  final progress = await db.select(db.dailyChallengeProgressTable).get();
  final dailyPlayed = <String>{};
  final practised = <String, int>{};
  for (final r in stats) {
    if (r.practice == 0) {
      dailyPlayed.add(r.date);
    } else {
      practised[r.date] = HeritageScore.fromHistory(
        solved: r.solved == 1,
        cluesUsed: r.cluesUsed,
      );
    }
  }
  final inProgress = <String>{};
  for (final r in progress) {
    final finished = r.solved == 1 || r.failed == 1;
    if (finished) {
      // Older installs may lack the stats row for a finished daily.
      if (r.practice == 0 && !practised.containsKey(r.date)) {
        dailyPlayed.add(r.date);
      }
    } else if (!dailyPlayed.contains(r.date) &&
        !practised.containsKey(r.date)) {
      inProgress.add(r.date);
    }
  }
  return PracticeLocalState(
    dailyPlayed: dailyPlayed,
    practisedStars: practised,
    inProgress: inProgress,
  );
}

final practiceLocalStateProvider =
    FutureProvider.autoDispose<PracticeLocalState>(
      (ref) => loadPracticeLocalState(ref.watch(userDatabaseProvider)),
    );

// ── List ─────────────────────────────────────────────────────────────────────

/// Pages of past puzzles fetched from the server.
class PracticeListState {
  const PracticeListState({
    this.candidates = const [],
    this.pagesLoaded = 0,
    this.loading = false,
    this.hasMore = true,
    this.failed = false,
  });

  final List<PracticeCandidate> candidates;
  final int pagesLoaded;
  final bool loading;

  /// False once a page came back empty (no older puzzles).
  final bool hasMore;

  /// The last page could not be fetched (offline); retry with
  /// [PracticeListController.loadNextPage].
  final bool failed;

  PracticeListState copyWith({
    List<PracticeCandidate>? candidates,
    int? pagesLoaded,
    bool? loading,
    bool? hasMore,
    bool? failed,
  }) => PracticeListState(
    candidates: candidates ?? this.candidates,
    pagesLoaded: pagesLoaded ?? this.pagesLoaded,
    loading: loading ?? this.loading,
    hasMore: hasMore ?? this.hasMore,
    failed: failed ?? this.failed,
  );
}

/// Loads the last 30 days first, then older pages of 30 on request.
class PracticeListController extends StateNotifier<PracticeListState> {
  PracticeListController({
    required DailyChallengeService service,
    required String today,
  }) : _service = service,
       _today = today,
       super(const PracticeListState());

  final DailyChallengeService _service;
  final String _today;

  /// Fetches the next page. No-op while loading or when nothing is older.
  Future<void> loadNextPage() async {
    if (state.loading || !state.hasMore) return;
    state = state.copyWith(loading: true, failed: false);
    final range = HeritagePractice.pageRange(_today, state.pagesLoaded);
    try {
      final page = await _service.listRange(
        from: range.from,
        toExclusive: range.toExclusive,
      );
      if (!mounted) return;
      state = state.copyWith(
        candidates: [...state.candidates, ...page],
        pagesLoaded: state.pagesLoaded + 1,
        loading: false,
        hasMore: page.isNotEmpty,
      );
    } catch (_) {
      if (!mounted) return;
      state = state.copyWith(loading: false, failed: true);
    }
  }
}

final practiceListControllerProvider = StateNotifierProvider.autoDispose<
  PracticeListController,
  PracticeListState
>(
  (ref) => PracticeListController(
    service: ref.watch(practiceChallengeServiceProvider),
    today: _todayKey(ref),
  )..loadNextPage(),
);

/// The practice list (missed days, newest first), or null while the local
/// rows load.
final practiceDaysProvider = Provider.autoDispose<List<PracticeDay>?>((ref) {
  final list = ref.watch(practiceListControllerProvider);
  final local = ref.watch(practiceLocalStateProvider).valueOrNull;
  if (local == null) return null;
  return HeritagePractice.missedDays(
    candidates: list.candidates,
    today: _todayKey(ref),
    dailyPlayed: local.dailyPlayed,
    practisedStars: local.practisedStars,
    inProgress: local.inProgress,
  );
});

// ── Game ─────────────────────────────────────────────────────────────────────

/// Thrown when a day cannot be practised (today, or already played as the
/// daily).
class PracticeDayUnavailable implements Exception {
  const PracticeDayUnavailable(this.date);

  final String date;

  @override
  String toString() => 'PracticeDayUnavailable($date)';
}

/// The practice game's starting state for [date].
final practiceInitProvider = FutureProvider.autoDispose
    .family<DailyChallengeState, String>((ref, date) async {
      final local = await loadPracticeLocalState(
        ref.watch(userDatabaseProvider),
      );
      final practised = local.practisedStars.containsKey(date);
      if (!practised &&
          !HeritagePractice.canPractise(
            date: date,
            today: _todayKey(ref),
            dailyPlayed: local.dailyPlayed,
          )) {
        throw PracticeDayUnavailable(date);
      }
      final challenge = await ref
          .read(practiceChallengeServiceProvider)
          .fetchForDate(date);
      final sites = await ref.watch(allWhsSitesProvider.future);
      final progress = await ref
          .read(dailyChallengeRepositoryProvider)
          .loadToday(date);
      return buildInitialChallengeState(
        challenge: challenge,
        savedProgress: progress,
        allSites: sites,
        date: date,
      );
    });

/// The game notifier for practising [date]: same rules as the daily, rows
/// saved as practice, no streak, no reminder, no daily quest. XP (with
/// `ux_v3_habit`, like the daily) is +10 once per practice day inside the
/// shared 30/day side-quest cap.
DailyChallengeNotifier createPracticeChallengeNotifier(Ref ref, String date) {
  final notifier = DailyChallengeNotifier(
    initial: ref.watch(practiceInitProvider(date)),
    repo: ref.watch(dailyChallengeRepositoryProvider),
    allSites: ref.watch(allWhsSitesProvider).valueOrNull ?? const [],
    statsService: ref.watch(challengeStatsServiceProvider),
    freeReveals: ref.read(heritageV2Provider),
    practice: true,
    onGameEnded: () async {
      if (ref.read(uxV3FlagsProvider).habit) {
        final xp = await rewardHeritagePlayDay(
          store: ref.read(heritagePracticeXpStoreProvider),
          xp: ref.read(xpNotifierProvider.notifier),
          date: date,
          source: 'heritage_practice',
        );
        ref.read(heritageAwardedXpProvider.notifier).state = (
          date: date,
          xp: xp,
        );
      }
      ref.invalidate(challengeAggregateProvider);
      ref.invalidate(passportDayRowsProvider);
      ref.invalidate(practiceLocalStateProvider);
    },
  );
  ref.listen(practiceInitProvider(date), (_, next) => notifier.update(next));
  return notifier;
}
