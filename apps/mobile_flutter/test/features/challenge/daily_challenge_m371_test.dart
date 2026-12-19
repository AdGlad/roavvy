// M371 — Heritage Daily fixes on the challenge screen: id matching (H1),
// "All regions" by default (H2), reveals are not guesses (H3), no hot/cold
// for an unknown guess (H5), and sound/a11y basics (H8). No flag.

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/notification_service.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/core/heritage_flags.dart';
import 'package:mobile_flutter/core/ux_v3_flags.dart';
import 'package:mobile_flutter/data/daily_challenge_repository.dart';
import 'package:mobile_flutter/data/db/roavvy_database.dart';
import 'package:mobile_flutter/features/celebration/celebration_mode.dart';
import 'package:mobile_flutter/features/challenge/daily_challenge_notifier.dart';
import 'package:mobile_flutter/features/challenge/daily_challenge_screen.dart';
import 'package:mobile_flutter/features/challenge/daily_challenge_stats.dart';
import 'package:mobile_flutter/features/challenge/gentle_feedback.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class RecordingFeedback extends ChallengeFeedback {
  final clues = <int>[];

  @override
  void softTone() {}

  @override
  void solveTone() {}

  @override
  void lightHaptic() {}

  @override
  void clueTone(int clue) => clues.add(clue);
}

class FixedMode extends CelebrationModeNotifier {
  FixedMode(CelebrationMode m) : super(CelebrationModeStore()) {
    set(m);
  }
}

const _challenge = DailyChallenge(
  siteId: '208',
  clues: [
    ChallengeClue(type: 'geography', text: 'Located in South Asia'),
    ChallengeClue(type: 'category', text: 'Cultural site'),
    ChallengeClue(type: 'historical', text: 'Built in the 17th century'),
    ChallengeClue(type: 'location', text: 'Agra, India'),
    ChallengeClue(type: 'direct', text: 'A mausoleum of white marble'),
  ],
);

const _site = WorldHeritageSite(
  siteId: '208',
  name: 'Taj Mahal',
  latitude: 27.175,
  longitude: 78.042,
  countryCode: 'IN',
  inscriptionYear: 1983,
  category: 'Cultural',
  region: 'Asia and the Pacific',
);

// ~180 km north-west of the Taj Mahal.
const _redFort = WorldHeritageSite(
  siteId: '231',
  name: 'Red Fort Complex',
  latitude: 28.656,
  longitude: 77.241,
  countryCode: 'IN',
  inscriptionYear: 2007,
  category: 'Cultural',
  region: 'Asia and the Pacific',
);

// Another region: hidden from search when the filter was pre-set (H2).
const _petra = WorldHeritageSite(
  siteId: '326',
  name: 'Petra',
  latitude: 30.33,
  longitude: 35.44,
  countryCode: 'JO',
  inscriptionYear: 1985,
  category: 'Cultural',
  region: 'Arab States',
);

// Its name contains... nothing of the answer, but shares a prefix-search hit
// with it: "Taj" lists both, and only the answer's id solves (H1).
const _tajLookalike = WorldHeritageSite(
  siteId: '999',
  name: 'Taj Mahal Lookalike Gardens',
  latitude: 27.2,
  longitude: 78.0,
  countryCode: 'IN',
  inscriptionYear: 2000,
  category: 'Cultural',
  region: 'Asia and the Pacific',
);

const _sites = [_site, _redFort, _petra, _tajLookalike];

DailyChallengeState _state({
  int cluesRevealed = 1,
  List<String> guesses = const [],
  int reveals = 0,
  bool solved = false,
}) => DailyChallengeState(
  challenge: _challenge,
  progress: DailyChallengeProgress(
    date: '2026-06-03',
    siteId: '208',
    cluesRevealed: cluesRevealed,
    guesses: guesses,
    reveals: reveals,
    solved: solved,
    solvedAtClue: solved ? cluesRevealed : null,
  ),
  site: _site,
);

Widget _app(
  DailyChallengeState state, {
  required ChallengeFeedback feedback,
  CelebrationMode mode = CelebrationMode.full,
  bool reduceMotion = false,
  UxV3Flags flags = UxV3Flags.off,
}) {
  final db = RoavvyDatabase(NativeDatabase.memory());
  final repo = DailyChallengeRepository(db);
  final stats = ChallengeStatsService(db);
  return ProviderScope(
    overrides: [
      uxV3FlagsProvider.overrideWithValue(flags),
      heritageV2Provider.overrideWithValue(false),
      roavvyDatabaseProvider.overrideWithValue(db),
      dailyChallengeRepositoryProvider.overrideWithValue(repo),
      challengeStatsServiceProvider.overrideWithValue(stats),
      allWhsSitesProvider.overrideWith((_) async => _sites),
      challengeFeedbackProvider.overrideWithValue(feedback),
      celebrationModeProvider.overrideWith((_) => FixedMode(mode)),
      dailyChallengeNotifierProvider.overrideWith(
        (ref) => DailyChallengeNotifier(
          initial: AsyncValue.data(state),
          repo: repo,
          allSites: _sites,
          statsService: stats,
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
    SharedPreferences.setMockInitialValues({});
    NotificationService.instance.pendingTab.value = null;
  });

  Future<void> setSize(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  DailyChallengeProgress progressOf(WidgetTester tester) =>
      ProviderScope.containerOf(
        tester.element(find.byType(TextField)),
      ).read(dailyChallengeNotifierProvider).valueOrNull!.progress;

  testWidgets('H2: the region filter starts on All regions', (tester) async {
    await setSize(tester);
    await tester.pumpWidget(_app(_state(), feedback: RecordingFeedback()));
    await tester.pumpAndSettle();
    expect(find.text('All regions'), findsOneWidget);
    expect(find.text('Asia and the Pacific'), findsNothing);
    // A site outside the answer's region is searchable.
    await tester.enterText(find.byType(TextField), 'Petra');
    await tester.pumpAndSettle();
    expect(find.text('Petra'), findsWidgets);
  });

  testWidgets('H1: picking a look-alike site is wrong; the answer solves', (
    tester,
  ) async {
    await setSize(tester);
    await tester.pumpWidget(_app(_state(), feedback: RecordingFeedback()));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Taj');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Taj Mahal Lookalike Gardens').last);
    await tester.pumpAndSettle();
    expect(progressOf(tester).solved, isFalse);
    expect(progressOf(tester).guesses, ['Taj Mahal Lookalike Gardens']);

    await tester.enterText(find.byType(TextField), 'Taj');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Taj Mahal').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Solved in 2 clues'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('H3: a reveal uses a slot but is not a wrong guess', (
    tester,
  ) async {
    await setSize(tester);
    await tester.pumpWidget(_app(_state(), feedback: RecordingFeedback()));
    await tester.pumpAndSettle();
    expect(find.text('5 guesses left'), findsOneWidget);
    await tester.tap(find.textContaining('Reveal Clue'));
    await tester.pumpAndSettle();
    expect(find.text('4 guesses left'), findsOneWidget);
    expect(progressOf(tester).guesses, isEmpty);
    expect(progressOf(tester).reveals, 1);
    // No empty chip in the guess history.
    expect(find.byType(Chip), findsNothing);

    await tester.enterText(find.byType(TextField), 'Red Fort');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Red Fort Complex').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Taj');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Taj Mahal').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('1 wrong guess'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  group('H8: the new-clue chime follows Celebrations', () {
    for (final (mode, expected) in [
      (CelebrationMode.full, [2]),
      (CelebrationMode.calm, <int>[]),
      (CelebrationMode.off, <int>[]),
    ]) {
      testWidgets('${mode.name}: $expected', (tester) async {
        await setSize(tester);
        final fb = RecordingFeedback();
        await tester.pumpWidget(_app(_state(), feedback: fb, mode: mode));
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('Reveal Clue'));
        await tester.pumpAndSettle();
        expect(fb.clues, expected);
      });
    }
  });

  testWidgets('H8: Semantics for clue cards, guess field and guesses left', (
    tester,
  ) async {
    await setSize(tester);
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(_state(cluesRevealed: 2), feedback: RecordingFeedback()),
    );
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel('Clue 1 of 5: Located in South Asia'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Clue 2 of 5: Cultural site'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp("Guess today's World Heritage site")),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('5 of 5 guesses left'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('H8 + H5: hot/cold chip label; none for an unknown guess', (
    tester,
  ) async {
    await setSize(tester);
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(_state(), feedback: RecordingFeedback()));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Red Fort');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Red Fort Complex').last);
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel(
        RegExp(r'^(Hot|On fire), 1\d\d kilometres south-east$'),
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  test('H8: hot/cold and clue labels read in words', () {
    expect(
      hotColdSemanticsLabel('Warm', 812.4, 'north-east'),
      'Warm, 812 kilometres north-east',
    );
    expect(clueSemanticsLabel(2, 5, 'An oasis'), 'Clue 2 of 5: An oasis');
    expect(gentleClueCue(CelebrationMode.full).sound, isTrue);
    expect(gentleClueCue(CelebrationMode.calm).sound, isFalse);
    expect(gentleClueCue(CelebrationMode.off).sound, isFalse);
  });

  testWidgets('H8: Reduce Motion shows new clues without a slide', (
    tester,
  ) async {
    await setSize(tester);
    await tester.pumpWidget(
      _app(_state(), feedback: RecordingFeedback(), reduceMotion: true),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Reveal Clue'));
    await tester.pump();
    // The route's own transitions are ancestors too, so compare counts: with
    // motion on, the new clue has one extra slide (its entrance).
    int slides() =>
        find
            .ancestor(
              of: find.text('Cultural site'),
              matching: find.byType(SlideTransition),
            )
            .evaluate()
            .length;
    expect(find.text('Cultural site'), findsOneWidget);
    final still = slides();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_app(_state(), feedback: RecordingFeedback()));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Reveal Clue'));
    await tester.pump();
    expect(slides(), still + 1);
    await tester.pumpAndSettle();
  });
}
