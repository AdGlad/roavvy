// M373 — Heritage Daily stars, tiered celebration and countdown
// (heritage_v2): copy per tier, one celebration per result per tier and
// mode through the CelebrationQueue, restored sheets stay quiet, countdown
// across time zones / DST, teaser fallback, star share text, flag off
// unchanged.

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/heritage_flags.dart';
import 'package:mobile_flutter/core/notification_service.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/core/ux_v3_flags.dart';
import 'package:mobile_flutter/data/daily_challenge_repository.dart';
import 'package:mobile_flutter/data/db/roavvy_database.dart';
import 'package:mobile_flutter/features/celebration/celebration_event.dart';
import 'package:mobile_flutter/features/celebration/celebration_mode.dart';
import 'package:mobile_flutter/features/celebration/celebration_queue.dart';
import 'package:mobile_flutter/features/celebration/celebration_rules.dart';
import 'package:mobile_flutter/features/challenge/daily_challenge_notifier.dart';
import 'package:mobile_flutter/features/challenge/daily_challenge_screen.dart';
import 'package:mobile_flutter/features/challenge/daily_challenge_stats.dart';
import 'package:mobile_flutter/features/challenge/gentle_feedback.dart';
import 'package:mobile_flutter/features/challenge/heritage_coach_marks.dart';
import 'package:mobile_flutter/features/challenge/heritage_fair_guessing.dart';
import 'package:mobile_flutter/features/challenge/heritage_result.dart';
import 'package:mobile_flutter/features/play/game_share_card.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SilentFeedback extends ChallengeFeedback {
  final calls = <String>[];
  @override
  void softTone() => calls.add('soft');
  @override
  void solveTone() => calls.add('solve');
  @override
  void lightHaptic() => calls.add('haptic');
  @override
  void clueTone(int clue) {}
}

class RecordingOutput implements HeritageCelebrationOutput {
  final calls = <String>[];
  @override
  void heavyHaptic() => calls.add('heavy');
  @override
  void mediumHaptic() => calls.add('medium');
  @override
  void lightHaptic() => calls.add('light');
  @override
  void celebrationSound() => calls.add('sound');
}

class FixedMode extends CelebrationModeNotifier {
  FixedMode(CelebrationMode m) : super(CelebrationModeStore()) {
    set(m);
  }
}

DailyChallenge _challenge({String? nextRegion = 'Africa'}) => DailyChallenge(
  siteId: '274',
  nextRegion: nextRegion,
  clues: const [
    ChallengeClue(type: 'geography', text: 'High in the mountains'),
    ChallengeClue(type: 'category', text: 'Cultural and natural'),
    ChallengeClue(type: 'historical', text: 'Built in the 15th century'),
    ChallengeClue(type: 'location', text: 'Near Cusco, Peru'),
    ChallengeClue(type: 'direct', text: 'The lost city of the Incas'),
  ],
);

const _machu = WorldHeritageSite(
  siteId: '274',
  name: 'Historic Sanctuary of Machu Picchu',
  latitude: -13.163,
  longitude: -72.545,
  countryCode: 'PE',
  inscriptionYear: 1983,
  category: 'mixed',
  region: 'Latin America and the Caribbean',
);

const _petra = WorldHeritageSite(
  siteId: '326',
  name: 'Petra',
  latitude: 30.33,
  longitude: 35.44,
  countryCode: 'JO',
  inscriptionYear: 1985,
  category: 'cultural',
  region: 'Arab States',
);

const _sites = [_machu, _petra];

DailyChallengeState _state({
  int cluesRevealed = 1,
  bool solved = false,
  String? nextRegion = 'Africa',
}) => DailyChallengeState(
  challenge: _challenge(nextRegion: nextRegion),
  progress: DailyChallengeProgress(
    date: '2026-12-19',
    siteId: '274',
    cluesRevealed: cluesRevealed,
    guesses: const [],
    solved: solved,
    solvedAtClue: solved ? cluesRevealed : null,
  ),
  site: _machu,
);

Widget _app(
  DailyChallengeState state, {
  required RecordingOutput output,
  bool heritageV2 = true,
  CelebrationMode mode = CelebrationMode.full,
  bool reduceMotion = false,
  ({String date, int xp})? awardedXp,
  SilentFeedback? feedback,
}) {
  final db = RoavvyDatabase(NativeDatabase.memory());
  final repo = DailyChallengeRepository(db);
  final stats = ChallengeStatsService(db);
  return ProviderScope(
    overrides: [
      uxV3FlagsProvider.overrideWithValue(UxV3Flags.off),
      heritageV2Provider.overrideWithValue(heritageV2),
      roavvyDatabaseProvider.overrideWithValue(db),
      dailyChallengeRepositoryProvider.overrideWithValue(repo),
      challengeStatsServiceProvider.overrideWithValue(stats),
      allWhsSitesProvider.overrideWith((_) async => _sites),
      whsAliasesProvider.overrideWith((_) async => const {}),
      challengeFeedbackProvider.overrideWithValue(feedback ?? SilentFeedback()),
      celebrationModeProvider.overrideWith((_) => FixedMode(mode)),
      celebrationQueueProvider.overrideWithValue(
        CelebrationQueue(
          rules: () => const CelebrationTierRules(),
          mode: () => mode,
        ),
      ),
      heritageCelebrationOutputProvider.overrideWithValue(output),
      heritageClockProvider.overrideWithValue(
        () => DateTime(2026, 12, 19, 14, 48),
      ),
      heritageAwardedXpProvider.overrideWith((_) => awardedXp),
      dailyChallengeNotifierProvider.overrideWith(
        (ref) => DailyChallengeNotifier(
          initial: AsyncValue.data(state),
          repo: repo,
          allSites: _sites,
          statsService: stats,
          freeReveals: heritageV2,
        ),
      ),
    ],
    child: MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(400, 900),
          disableAnimations: reduceMotion,
        ),
        child: const DailyChallengeScreen(),
      ),
    ),
  );
}

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);
  setUp(() {
    SharedPreferences.setMockInitialValues({HeritageCoachMarkStore.key: true});
    NotificationService.instance.pendingTab.value = null;
  });

  Future<void> setSize(WidgetTester tester) async {
    // M375: the passport stamp section sits above the countdown; a taller
    // surface keeps the countdown inside the lazily built sheet.
    await tester.binding.setSurfaceSize(const Size(400, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  Future<void> solve(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField), 'Historic Sanctuary');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Historic Sanctuary of Machu Picchu').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
  }

  // ── Copy ───────────────────────────────────────────────────────────────────

  group('copy per tier', () {
    test('headlines and sublines', () {
      expect(
        heritageResultHeadline(stars: 3, cluesSeen: 2, siteName: 'Petra'),
        'Expert eye! Solved on clue 2',
      );
      expect(
        heritageResultHeadline(stars: 2, cluesSeen: 4, siteName: 'Petra'),
        'Nicely done!',
      );
      expect(
        heritageResultHeadline(stars: 1, cluesSeen: 5, siteName: 'Petra'),
        'Solved!',
      );
      expect(
        heritageResultHeadline(stars: 0, cluesSeen: 5, siteName: 'Petra'),
        "Today's site was Petra. It still counts for your streak.",
      );
      expect(heritageResultSubline(stars: 3, cluesSeen: 2), isNull);
      expect(heritageResultSubline(stars: 2, cluesSeen: 3), 'Solved on clue 3');
      expect(heritageResultSubline(stars: 0, cluesSeen: 5), isNull);
    });

    test('closing beat labels hide when there is nothing to say', () {
      expect(heritageXpLabel(10), '+10 XP');
      expect(heritageXpLabel(0), isNull);
      expect(heritageStreakLabel(null), isNull);
      expect(heritageStreakLabel(HabitStreakResult.empty), isNull);
      const played = HabitStreakResult(
        current: 5,
        best: 5,
        freezesHeld: 0,
        freezeDays: [],
        strip: [],
        currentRunFreezeDays: [],
        playedToday: true,
      );
      expect(heritageStreakLabel(played), 'Streak +1 · 5 days');
    });
  });

  // ── Countdown ──────────────────────────────────────────────────────────────

  group('countdown to local midnight', () {
    Duration Function(DateTime) fixed(Duration d) => (_) => d;

    test('device zone', () {
      expect(
        nextSiteLabel(timeToNextLocalMidnight(DateTime(2026, 12, 19, 14, 48))),
        'Next site in 9h 12m',
      );
    });

    test('Sydney (+11) and Los Angeles (-8) at 14:48 local', () {
      expect(
        timeToNextLocalMidnight(
          DateTime.utc(2026, 12, 19, 3, 48),
          utcOffsetAt: fixed(const Duration(hours: 11)),
        ),
        const Duration(hours: 9, minutes: 12),
      );
      expect(
        timeToNextLocalMidnight(
          DateTime.utc(2026, 12, 19, 22, 48),
          utcOffsetAt: fixed(const Duration(hours: -8)),
        ),
        const Duration(hours: 9, minutes: 12),
      );
    });

    test('London spring forward: a 23-hour day', () {
      final switchAt = DateTime.utc(2026, 3, 29, 1);
      Duration offset(DateTime t) =>
          t.isBefore(switchAt) ? Duration.zero : const Duration(hours: 1);
      expect(
        timeToNextLocalMidnight(
          DateTime.utc(2026, 3, 29, 0, 30),
          utcOffsetAt: offset,
        ),
        const Duration(hours: 22, minutes: 30),
      );
    });

    test('London fall back: a 25-hour day', () {
      final switchAt = DateTime.utc(2026, 10, 25, 1);
      Duration offset(DateTime t) =>
          t.isBefore(switchAt) ? const Duration(hours: 1) : Duration.zero;
      expect(
        timeToNextLocalMidnight(
          DateTime.utc(2026, 10, 24, 23, 30),
          utcOffsetAt: offset,
        ),
        const Duration(hours: 24, minutes: 30),
      );
    });

    test('label rounds minutes up', () {
      expect(
        nextSiteLabel(const Duration(hours: 9, minutes: 11, seconds: 30)),
        'Next site in 9h 12m',
      );
      expect(nextSiteLabel(const Duration(minutes: 45)), 'Next site in 45m');
      expect(nextSiteLabel(const Duration(seconds: 5)), 'Next site in 1m');
      expect(nextSiteLabel(Duration.zero), 'Next site is ready');
    });

    test('teaser from nextRegion, hidden when missing', () {
      expect(tomorrowTeaser('Africa'), 'Tomorrow: somewhere in Africa');
      expect(
        tomorrowTeaser('Arab States'),
        'Tomorrow: somewhere in the Arab States',
      );
      expect(tomorrowTeaser(null), isNull);
      expect(tomorrowTeaser('  '), isNull);
    });
  });

  // ── Queue + presenter ──────────────────────────────────────────────────────

  group('queue plans by stars', () {
    CelebrationSequence plan(int stars, CelebrationMode mode) =>
        planCelebrations(
          [CelebrationEvent.heritageResult(stars: stars, cluesSeen: 2)],
          rules: const CelebrationTierRules(),
          mode: mode,
        );

    test('3★ moment, 1–2★ beat, miss nothing, Off nothing', () {
      expect(
        plan(3, CelebrationMode.full).moments.single.kind,
        CelebrationMomentKind.heritageExpert,
      );
      expect(plan(3, CelebrationMode.full).beats, isEmpty);
      expect(plan(2, CelebrationMode.full).beats, hasLength(1));
      expect(plan(1, CelebrationMode.calm).beats, hasLength(1));
      expect(plan(0, CelebrationMode.full).hasCelebrations, isFalse);
      expect(plan(3, CelebrationMode.off).hasCelebrations, isFalse);
    });

    test('milestone-only variant keeps the Heritage tier', () {
      final seq = planCelebrations([
        CelebrationEvent.heritageResult(stars: 3, cluesSeen: 1),
        CelebrationEvent.heritageResult(stars: 2, cluesSeen: 3),
      ], rules: const CelebrationTierRules(milestoneOnly: true));
      expect(seq.moments, hasLength(1));
      expect(seq.beats, hasLength(1));
    });
  });

  group('presenter per tier and mode', () {
    for (final (stars, mode, reduce, calls, confetti) in [
      (3, CelebrationMode.full, false, ['heavy', 'sound'], ['large']),
      (3, CelebrationMode.full, true, ['heavy', 'sound'], <String>[]),
      (3, CelebrationMode.calm, false, ['heavy'], <String>[]),
      (3, CelebrationMode.off, false, <String>[], <String>[]),
      (2, CelebrationMode.full, false, ['medium'], ['small']),
      (2, CelebrationMode.full, true, ['medium'], <String>[]),
      (2, CelebrationMode.calm, false, ['medium'], <String>[]),
      (1, CelebrationMode.full, false, ['light'], <String>[]),
      (1, CelebrationMode.calm, false, ['light'], <String>[]),
      (1, CelebrationMode.off, false, <String>[], <String>[]),
      (0, CelebrationMode.full, false, <String>[], <String>[]),
    ]) {
      test('$stars★ ${mode.name}${reduce ? ' + Reduce Motion' : ''}: '
          '$calls $confetti', () async {
        final out = RecordingOutput();
        final shots = <String>[];
        await celebrateHeritageResult(
          queue: CelebrationQueue(
            rules: () => const CelebrationTierRules(),
            mode: () => mode,
          ),
          presenter: HeritageCelebrationPresenter(
            output: out,
            mode: mode,
            reduceMotion: reduce,
            onConfetti: (s) => shots.add(s.name),
          ),
          stars: stars,
          cluesSeen: 2,
        );
        expect(out.calls, calls);
        expect(shots, confetti);
      });
    }
  });

  // ── Share ──────────────────────────────────────────────────────────────────

  group('share uses stars and stays spoiler-free', () {
    test('text', () {
      final t = heritageShareText(
        challengeNumber: 203,
        date: DateTime(2026, 12, 19),
        clueCount: 3,
        streakDays: 4,
        stars: 2,
      );
      expect(t, contains('★★☆ · 3/5 clues'));
      expect(t, isNot(contains('⬛')));
      expect(t, isNot(contains('Machu')));
      final miss = heritageShareText(
        challengeNumber: 203,
        date: DateTime(2026, 12, 19),
        clueCount: 5,
        stars: 0,
      );
      expect(miss, contains('☆☆☆ · played'));
    });

    test('without stars the M371 grid is unchanged', () {
      final t = heritageShareText(
        challengeNumber: 1,
        date: DateTime(2026, 12, 19),
        clueCount: 2,
      );
      expect(t, contains('⬛⬛⬜⬜⬜'));
    });

    test('card data carries stars, never the site', () {
      const d = HeritageCardData(
        challengeNumber: 203,
        dateLabel: '19 December 2026',
        solved: true,
        cluesUsed: 2,
        stars: 3,
      );
      expect(d.starsLabel, '3 of 3 stars');
      expect(d.cardTexts.join(' '), isNot(contains('Machu')));
    });
  });

  // ── Result sheet ───────────────────────────────────────────────────────────

  group('result sheet with heritage_v2', () {
    testWidgets('3★ in Full: stars, copy, one moment, countdown + teaser', (
      tester,
    ) async {
      await setSize(tester);
      final out = RecordingOutput();
      await tester.pumpWidget(_app(_state(), output: out));
      await tester.pumpAndSettle();
      await solve(tester);
      await settle(tester);
      expect(find.byKey(const Key('heritage-star-filled')), findsNWidgets(3));
      expect(find.text('Expert eye! Solved on clue 1'), findsOneWidget);
      expect(find.text('✅ Solved!'), findsNothing);
      expect(out.calls, ['heavy', 'sound']);
      expect(find.text('Next site in 9h 12m'), findsOneWidget);
      expect(find.text('Tomorrow: somewhere in Africa'), findsOneWidget);
      // Rebuilds never celebrate again.
      await settle(tester);
      expect(out.calls, ['heavy', 'sound']);
    });

    for (final (clues, stars, calls, copy) in [
      (3, 2, ['medium'], 'Nicely done!'),
      (5, 1, ['light'], 'Solved!'),
    ]) {
      testWidgets('$stars★: $copy, $calls', (tester) async {
        await setSize(tester);
        final out = RecordingOutput();
        await tester.pumpWidget(
          _app(_state(cluesRevealed: clues), output: out),
        );
        await tester.pumpAndSettle();
        await solve(tester);
        await settle(tester);
        expect(
          find.byKey(const Key('heritage-star-filled')),
          findsNWidgets(stars),
        );
        expect(find.text(copy), findsOneWidget);
        expect(find.text('Solved on clue $clues'), findsOneWidget);
        expect(out.calls, calls);
      });
    }

    for (final (mode, calls) in [
      (CelebrationMode.calm, ['heavy']),
      (CelebrationMode.off, <String>[]),
    ]) {
      testWidgets('3★ in ${mode.name}: $calls', (tester) async {
        await setSize(tester);
        final out = RecordingOutput();
        await tester.pumpWidget(_app(_state(), output: out, mode: mode));
        await tester.pumpAndSettle();
        await solve(tester);
        await settle(tester);
        expect(out.calls, calls);
      });
    }

    testWidgets('miss: calm copy, no stars, no failure sound', (tester) async {
      await setSize(tester);
      final out = RecordingOutput();
      final fb = SilentFeedback();
      await tester.pumpWidget(
        _app(_state(cluesRevealed: 5), output: out, feedback: fb),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reveal Answer'));
      await settle(tester);
      expect(
        find.text(
          "Today's site was Historic Sanctuary of Machu Picchu. "
          'It still counts for your streak.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('heritage-stars')), findsNothing);
      expect(out.calls, isEmpty);
      expect(fb.calls, isEmpty);
    });

    testWidgets('restored sheet does not celebrate again', (tester) async {
      await setSize(tester);
      final out = RecordingOutput();
      await tester.pumpWidget(
        _app(_state(cluesRevealed: 2, solved: true), output: out),
      );
      await settle(tester);
      expect(find.byKey(const Key('heritage-star-filled')), findsNWidgets(3));
      expect(out.calls, isEmpty);
    });

    testWidgets('teaser hidden when nextRegion is missing', (tester) async {
      await setSize(tester);
      await tester.pumpWidget(
        _app(
          _state(cluesRevealed: 2, solved: true, nextRegion: null),
          output: RecordingOutput(),
        ),
      );
      await settle(tester);
      expect(find.text('Next site in 9h 12m'), findsOneWidget);
      expect(find.byKey(const Key('heritage-teaser')), findsNothing);
    });

    testWidgets('closing beat shows the real XP; 0 XP hides it', (
      tester,
    ) async {
      await setSize(tester);
      await tester.pumpWidget(
        _app(
          _state(cluesRevealed: 2, solved: true),
          output: RecordingOutput(),
          awardedXp: (date: '2026-12-19', xp: 10),
        ),
      );
      await settle(tester);
      expect(find.text('+10 XP'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        _app(
          _state(cluesRevealed: 2, solved: true),
          output: RecordingOutput(),
          awardedXp: (date: '2026-12-19', xp: 0),
        ),
      );
      await settle(tester);
      expect(find.byKey(const Key('heritage-xp')), findsNothing);
    });
  });

  group('flag off', () {
    testWidgets('M372 sheet unchanged: no stars, countdown or celebration', (
      tester,
    ) async {
      await setSize(tester);
      final out = RecordingOutput();
      await tester.pumpWidget(_app(_state(), output: out, heritageV2: false));
      await tester.pumpAndSettle();
      await solve(tester);
      await settle(tester);
      expect(find.text('✅ Solved!'), findsOneWidget);
      expect(find.byKey(const Key('heritage-stars')), findsNothing);
      expect(find.byKey(const Key('heritage-countdown')), findsNothing);
      expect(out.calls, isEmpty);
    });
  });
}
