// M374 — Heritage Daily learning card, stats v2, one name, accessibility
// (heritage_v2): learning card (hook + fallback, plain-word criteria), star
// chart counts, grid shapes, naming strings, Semantics labels, large text
// layout, Calm haptic, flag off unchanged.

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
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
import 'package:mobile_flutter/features/challenge/challenge_stats_screen.dart';
import 'package:mobile_flutter/features/challenge/daily_challenge_notifier.dart';
import 'package:mobile_flutter/features/challenge/daily_challenge_screen.dart';
import 'package:mobile_flutter/features/challenge/daily_challenge_stats.dart';
import 'package:mobile_flutter/features/challenge/gentle_feedback.dart';
import 'package:mobile_flutter/features/challenge/heritage_coach_marks.dart';
import 'package:mobile_flutter/features/challenge/heritage_fair_guessing.dart';
import 'package:mobile_flutter/features/challenge/heritage_naming.dart';
import 'package:mobile_flutter/features/challenge/heritage_result.dart';
import 'package:mobile_flutter/features/challenge/heritage_stats_widgets.dart';
import 'package:mobile_flutter/features/heritage_passport/passport_providers.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SilentFeedback extends ChallengeFeedback {
  @override
  void softTone() {}
  @override
  void solveTone() {}
  @override
  void lightHaptic() {}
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

const _description =
    'Gray whales travel 10,000 km to calve in these lagoons. The bay is '
    'also home to many other species.';

const _site = WorldHeritageSite(
  siteId: '554',
  name: 'Whale Sanctuary of El Vizcaino',
  latitude: 27.75,
  longitude: -114.25,
  countryCode: 'MX',
  inscriptionYear: 1993,
  category: 'natural',
  region: 'Latin America and the Caribbean',
  criteria: ['x', 'vii'],
  shortDescription: _description,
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

const _sites = [_site, _petra];

DailyChallenge _challenge({String? hook}) => DailyChallenge(
  siteId: '554',
  hook: hook,
  nextRegion: 'Africa',
  clues: const [
    ChallengeClue(
      type: 'natural',
      text:
          'Every winter, giants of the sea arrive here after a very long '
          'journey to give birth in warm, shallow, salty water.',
    ),
    ChallengeClue(type: 'geography', text: 'A desert peninsula'),
    ChallengeClue(type: 'historical', text: 'Protected since 1988'),
    ChallengeClue(type: 'location', text: 'Baja California, Mexico'),
    ChallengeClue(type: 'direct', text: 'El Vizcaino'),
  ],
);

DailyChallengeState _state({
  bool solved = false,
  int cluesRevealed = 1,
  List<String> guesses = const [],
  String? hook,
}) => DailyChallengeState(
  challenge: _challenge(hook: hook),
  progress: DailyChallengeProgress(
    date: '2026-12-19',
    siteId: '554',
    cluesRevealed: cluesRevealed,
    guesses: guesses,
    solved: solved,
    solvedAtClue: solved ? cluesRevealed : null,
  ),
  site: _site,
);

Widget _app(
  DailyChallengeState state, {
  bool heritageV2 = true,
  RecordingOutput? output,
  double textScale = 1.0,
  Size size = const Size(400, 900),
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
      challengeFeedbackProvider.overrideWithValue(SilentFeedback()),
      celebrationModeProvider.overrideWith(
        (_) => FixedMode(CelebrationMode.off),
      ),
      celebrationQueueProvider.overrideWithValue(
        CelebrationQueue(
          rules: () => const CelebrationTierRules(),
          mode: () => CelebrationMode.off,
        ),
      ),
      heritageCelebrationOutputProvider.overrideWithValue(
        output ?? RecordingOutput(),
      ),
      heritageClockProvider.overrideWithValue(
        () => DateTime(2026, 12, 19, 14, 48),
      ),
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
      home: Builder(
        builder:
            (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(size: size, textScaler: TextScaler.linear(textScale)),
              child: const DailyChallengeScreen(),
            ),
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

  Future<void> setSize(
    WidgetTester tester, [
    Size s = const Size(400, 900),
  ]) async {
    await tester.binding.setSurfaceSize(s);
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  // ── Learning card ──────────────────────────────────────────────────────────

  group('learning card', () {
    testWidgets('hook, plain-word criteria, facts, Learn more', (tester) async {
      await setSize(tester);
      await tester.pumpWidget(
        _app(_state(solved: true, cluesRevealed: 2, hook: 'Whales sing here.')),
      );
      await settle(tester);

      expect(find.byKey(const Key('heritage-learning-card')), findsOneWidget);
      expect(find.text('Whales sing here.'), findsOneWidget);
      expect(find.text("Why it's World Heritage"), findsOneWidget);
      // (vii) before (x), whatever the stored order.
      final vii = tester.getTopLeft(find.text('Exceptional natural beauty'));
      final x = tester.getTopLeft(
        find.text('A vital home for rare plants and wildlife'),
      );
      expect(vii.dy, lessThan(x.dy));
      expect(find.textContaining('Criterion'), findsNothing);
      expect(find.text('1993'), findsOneWidget);
      expect(find.byKey(const Key('challenge-learn-more')), findsOneWidget);
    });

    testWidgets('no hook: first sentence of the description', (tester) async {
      await setSize(tester);
      await tester.pumpWidget(_app(_state(solved: true, cluesRevealed: 2)));
      await settle(tester);
      expect(
        find.descendant(
          of: find.byKey(const Key('heritage-memorable-line')),
          matching: find.text(
            'Gray whales travel 10,000 km to calve in these lagoons.',
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('flag off: criterion chips, no learning card', (tester) async {
      await setSize(tester);
      await tester.pumpWidget(
        _app(_state(solved: true, cluesRevealed: 2), heritageV2: false),
      );
      await settle(tester);
      expect(find.byKey(const Key('heritage-learning-card')), findsNothing);
      expect(find.text('Criterion x · Criterion vii'), findsOneWidget);
      expect(find.text("Why it's World Heritage"), findsNothing);
      expect(find.text('Daily Challenge'), findsOneWidget);
    });
  });

  // ── Semantics ──────────────────────────────────────────────────────────────

  group('semantics', () {
    testWidgets('stars, countdown and learning card read well', (tester) async {
      await setSize(tester);
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(_state(solved: true, cluesRevealed: 2, hook: 'Whales sing.')),
      );
      await settle(tester);
      expect(find.bySemanticsLabel('3 of 3 stars'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Did you know? Whales sing.'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp(r'^Photo of|^Learn more about')),
        findsWidgets,
      );
      await tester.dragUntilVisible(
        find.byKey(const Key('heritage-countdown')),
        find.byType(ListView).last,
        const Offset(0, -300),
      );
      expect(
        find.bySemanticsLabel('Next site in 9 hours 12 minutes'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('game screen: clue, guesses and title', (tester) async {
      await setSize(tester);
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(_state(cluesRevealed: 2, guesses: const ['Petra'])),
      );
      await settle(tester);
      expect(find.text('Heritage Daily'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^Clue 2 of 5')), findsOneWidget);
      expect(find.bySemanticsLabel('Your guesses: Petra'), findsOneWidget);
      handle.dispose();
    });

    test('countdown and grid labels', () {
      expect(
        nextSiteSemanticsLabel(const Duration(hours: 1)),
        'Next site in 1 hour',
      );
      expect(
        nextSiteSemanticsLabel(const Duration(minutes: 1)),
        'Next site in 1 minute',
      );
      expect(nextSiteSemanticsLabel(Duration.zero), 'Next site is ready');
      expect(heritageGridCellLabel('2026-12-19', null), '19 Dec, not played');
      expect(
        heritageGridCellLabel('2026-12-19', (
          date: '2026-12-19',
          siteId: '1',
          solved: true,
          cluesUsed: 3,
        )),
        '19 Dec, 2 of 3 stars',
      );
      expect(
        heritageGridCellLabel('2026-12-19', (
          date: '2026-12-19',
          siteId: '1',
          solved: false,
          cluesUsed: 5,
        )),
        '19 Dec, played, not solved',
      );
    });
  });

  // ── Large text ─────────────────────────────────────────────────────────────

  group('largest text size', () {
    test('guess row grows with the text', () {
      expect(guessRowHeight(TextScaler.noScaling), 44);
      expect(guessRowHeight(const TextScaler.linear(3)), greaterThan(70));
    });

    testWidgets('game screen lays out without overflow', (tester) async {
      await setSize(tester, const Size(375, 812));
      await tester.pumpWidget(
        _app(
          _state(cluesRevealed: 3, guesses: const ['Petra', 'Petra']),
          textScale: 3.0,
          size: const Size(375, 812),
        ),
      );
      await settle(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('result sheet lays out without overflow', (tester) async {
      await setSize(tester, const Size(375, 812));
      await tester.pumpWidget(
        _app(
          _state(solved: true, cluesRevealed: 2, hook: 'Whales sing here.'),
          textScale: 3.0,
          size: const Size(375, 812),
        ),
      );
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('heritage-learning-card')), findsOneWidget);
    });
  });

  // ── Calm haptic ────────────────────────────────────────────────────────────

  group('3★ haptic by mode', () {
    for (final (mode, calls) in [
      (CelebrationMode.full, ['heavy', 'sound']),
      (CelebrationMode.calm, ['light']),
      (CelebrationMode.off, <String>[]),
    ]) {
      test('${mode.name}: $calls', () async {
        final out = RecordingOutput();
        await celebrateHeritageResult(
          queue: CelebrationQueue(
            rules: () => const CelebrationTierRules(),
            mode: () => mode,
          ),
          presenter: HeritageCelebrationPresenter(
            output: out,
            mode: mode,
            reduceMotion: true,
            onConfetti: (_) {},
          ),
          stars: 3,
          cluesSeen: 1,
        );
        expect(out.calls, calls);
      });
    }

    test('the event is a heritage result', () {
      expect(
        CelebrationEvent.heritageResult(stars: 3, cluesSeen: 1).type,
        CelebrationEventType.heritageResult,
      );
    });
  });

  // ── Naming ─────────────────────────────────────────────────────────────────

  group('one name', () {
    test('Heritage Daily with the flag, old copy without', () {
      expect(heritageGameName(v2: true), 'Heritage Daily');
      expect(heritageGameName(v2: false), 'Daily Challenge');
      expect(heritagePlayHubTitle(v2: true), 'Heritage Daily');
      expect(heritagePlayHubTitle(v2: false), "Today's Heritage site");
      expect(heritageSideQuestName(v2: true), 'Heritage Daily');
      expect(heritageSideQuestName(v2: false), 'Heritage Challenge');
      expect(heritageStatsTitle(v2: true), 'Heritage Daily stats');
      expect(heritageStatsTitle(v2: false), 'Your Stats');
      expect(heritageShareSheetTitle(v2: true), 'Share your Heritage Daily');
      expect(
        heritageStreakReminderBody(v2: true),
        "Play today's Heritage Daily before midnight.",
      );
      expect(
        heritageStreakReminderBody(v2: false),
        "Play today's Daily Challenge before midnight.",
      );
    });

    test('share text says Heritage Daily with stars only', () {
      final v2 = heritageShareText(
        challengeNumber: 203,
        date: DateTime(2026, 12, 19),
        clueCount: 2,
        stars: 3,
      );
      expect(v2, startsWith('Roavvy · Heritage Daily #203 — 19 December 2026'));
      final old = heritageShareText(
        challengeNumber: 203,
        date: DateTime(2026, 12, 19),
        clueCount: 2,
      );
      expect(old, startsWith('Roavvy Daily #203'));
    });
  });

  // ── Stats v2 ───────────────────────────────────────────────────────────────

  group('stats v2', () {
    String day(int ago) {
      final n = DateTime.now();
      return DateFormat(
        'yyyy-MM-dd',
      ).format(DateTime(n.year, n.month, n.day - ago));
    }

    final rows = <HeritageDayRow>[
      (date: day(0), siteId: '554', solved: true, cluesUsed: 1), // 3★
      (date: day(1), siteId: '554', solved: true, cluesUsed: 2), // 3★
      (date: day(2), siteId: '326', solved: true, cluesUsed: 4), // 2★
      (date: day(3), siteId: '326', solved: true, cluesUsed: 5), // 1★
      (date: day(4), siteId: '326', solved: false, cluesUsed: 5), // miss
    ];

    const habit = HabitStreakResult(
      current: 5,
      best: 5,
      freezesHeld: 0,
      freezeDays: [],
      strip: [],
      currentRunFreezeDays: [],
      playedToday: true,
    );

    Widget stats({required bool v2, int? passport, bool withHabit = true}) =>
        ProviderScope(
          overrides: [
            heritageV2Provider.overrideWithValue(v2),
            challengeAggregateProvider.overrideWith(
              (_) async => ChallengeAggregate(
                totalPlayed: 5,
                totalSolved: 4,
                currentStreak: 5,
                bestStreak: 5,
                avgGuesses: 1,
                avgClues: 3,
                habit: withHabit ? habit : null,
                stars: HeritageStats.distribution(rows),
              ),
            ),
            challengeLast30Provider.overrideWith(
              (_) async => [
                for (final r in rows)
                  (date: r.date, solved: r.solved, guessesUsed: 0),
              ],
            ),
            heritageDayRowsProvider.overrideWith((_) async => rows),
            allWhsSitesProvider.overrideWith((_) async => _sites),
            passportCountProvider.overrideWithValue(passport),
          ],
          child: const MaterialApp(home: ChallengeStatsScreen()),
        );

    testWidgets('chart counts, best region, average clue, grid shapes', (
      tester,
    ) async {
      await setSize(tester, const Size(400, 1400));
      await tester.pumpWidget(stats(v2: true));
      await tester.pumpAndSettle();

      expect(find.text('Heritage Daily stats'), findsOneWidget);
      expect(find.text('Days played'), findsOneWidget);
      expect(find.text('Current Streak'), findsNothing);
      String count(int s) =>
          tester.widget<Text>(find.byKey(Key('heritage-star-count-$s'))).data!;
      expect([count(3), count(2), count(1), count(0)], ['2', '1', '1', '1']);
      expect(find.text('Latin America and the Caribbean'), findsOneWidget);
      expect(find.text('Clue 3.0'), findsOneWidget); // (1+2+4+5)/4
      expect(find.byKey(const Key('heritage-passport-count')), findsNothing);
      // Shapes, not colour: star icons per day, a dash for a miss.
      expect(find.byKey(const Key('grid-stars-3')), findsNWidgets(2));
      expect(find.byKey(const Key('grid-stars-2')), findsOneWidget);
      expect(find.byKey(const Key('grid-stars-1')), findsOneWidget);
      expect(find.byKey(const Key('grid-missed')), findsOneWidget);
      expect(find.byKey(const Key('grid-empty')), findsNWidgets(25));
      expect(
        find.descendant(
          of: find.byKey(const Key('grid-stars-3')).first,
          matching: find.byIcon(Icons.star_rounded),
        ),
        findsNWidgets(3),
      );
    });

    testWidgets('chart bars have Semantics labels', (tester) async {
      await setSize(tester, const Size(400, 1400));
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(stats(v2: true));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('3 stars: 2 days'), findsOneWidget);
      expect(find.bySemanticsLabel('Missed: 1 day'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Best region: Latin America and the Caribbean'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('passport count from the M375 passport', (tester) async {
      await setSize(tester, const Size(400, 1400));
      await tester.pumpWidget(stats(v2: true, passport: 7));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('heritage-passport-count')), findsOneWidget);
      expect(find.text('7'), findsOneWidget);
    });

    testWidgets('without the habit streak it stays "Current Streak"', (
      tester,
    ) async {
      await setSize(tester, const Size(400, 1400));
      await tester.pumpWidget(stats(v2: true, withHabit: false));
      await tester.pumpAndSettle();
      expect(find.text('Current Streak'), findsOneWidget);
    });

    testWidgets('flag off: old stats unchanged', (tester) async {
      await setSize(tester, const Size(400, 1400));
      await tester.pumpWidget(stats(v2: false));
      await tester.pumpAndSettle();
      expect(find.text('Your Stats'), findsOneWidget);
      expect(find.text('Current Streak'), findsOneWidget);
      expect(find.text('Last 30 Days'), findsOneWidget);
      expect(find.byKey(const Key('heritage-star-chart')), findsNothing);
      expect(find.text('Avg Clues'), findsOneWidget);
    });

    testWidgets('stats at the largest text size: no overflow', (tester) async {
      await setSize(tester, const Size(375, 812));
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(375, 812),
            textScaler: TextScaler.linear(3),
          ),
          child: stats(v2: true, passport: 3),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
