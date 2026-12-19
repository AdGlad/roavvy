// M361 — gentle Heritage feedback on the challenge screen (ux_v3_habit).

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/app_tab.dart';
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
  final calls = <String>[];
  GentleCue? lastResult;

  @override
  void softTone() => calls.add('soft');

  @override
  void solveTone() => calls.add('solve');

  @override
  void lightHaptic() => calls.add('haptic');

  @override
  void result(GentleCue cue, {required bool solved}) {
    lastResult = cue;
    super.result(cue, solved: solved);
  }
}

class FixedMode extends CelebrationModeNotifier {
  FixedMode(CelebrationMode m) : super(CelebrationModeStore()) {
    set(m);
  }
}

const _challenge = DailyChallenge(
  siteId: '208',
  difficulty: 'medium',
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

DailyChallengeState _state({
  int cluesRevealed = 1,
  List<String> guesses = const [],
  bool solved = false,
  bool failed = false,
}) => DailyChallengeState(
  challenge: _challenge,
  progress: DailyChallengeProgress(
    date: '2026-06-03',
    siteId: '208',
    cluesRevealed: cluesRevealed,
    guesses: guesses,
    solved: solved,
    solvedAtClue: solved ? cluesRevealed : null,
    failed: failed,
  ),
  site: _site,
);

Widget _app(
  DailyChallengeState state, {
  required UxV3Flags flags,
  required ChallengeFeedback feedback,
  CelebrationMode mode = CelebrationMode.full,
  bool reduceMotion = false,
  bool pushed = false,
}) {
  final db = RoavvyDatabase(NativeDatabase.memory());
  final repo = DailyChallengeRepository(db);
  final stats = ChallengeStatsService(db);
  final screen = MediaQuery(
    data: MediaQueryData(
      size: const Size(400, 900),
      disableAnimations: reduceMotion,
    ),
    child: const DailyChallengeScreen(),
  );
  return ProviderScope(
    overrides: [
      uxV3FlagsProvider.overrideWithValue(flags),
      heritageV2Provider.overrideWithValue(false),
      roavvyDatabaseProvider.overrideWithValue(db),
      dailyChallengeRepositoryProvider.overrideWithValue(repo),
      challengeStatsServiceProvider.overrideWithValue(stats),
      allWhsSitesProvider.overrideWith((_) async => [_site, _redFort]),
      challengeFeedbackProvider.overrideWithValue(feedback),
      celebrationModeProvider.overrideWith((_) => FixedMode(mode)),
      dailyChallengeNotifierProvider.overrideWith(
        (ref) => DailyChallengeNotifier(
          initial: AsyncValue.data(state),
          repo: repo,
          allSites: const [_site, _redFort],
          statsService: stats,
        ),
      ),
    ],
    child: MaterialApp(
      home:
          pushed
              ? Builder(
                builder:
                    (context) => Scaffold(
                      body: Center(
                        child: TextButton(
                          onPressed:
                              () => Navigator.of(context).push(
                                MaterialPageRoute<void>(builder: (_) => screen),
                              ),
                          child: const Text('home'),
                        ),
                      ),
                    ),
              )
              : screen,
    ),
  );
}

Future<void> _guessRedFort(WidgetTester tester) async {
  await tester.enterText(find.byType(TextField), 'Red Fort');
  await tester.pumpAndSettle();
  await tester.tap(find.text('Red Fort Complex').last);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

/// Horizontal offset of the guess field (the old shake moves it).
double _fieldOffset(WidgetTester tester) {
  final transforms = tester.widgetList<Transform>(
    find.ancestor(of: find.byType(TextField), matching: find.byType(Transform)),
  );
  var x = 0.0;
  for (final t in transforms) {
    x += t.transform.getTranslation().x.abs();
  }
  return x;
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

  group('wrong guess with ux_v3_habit on', () {
    for (final (mode, expected) in [
      (CelebrationMode.full, ['soft', 'haptic']),
      (CelebrationMode.calm, ['haptic']),
      (CelebrationMode.off, <String>[]),
    ]) {
      testWidgets('${mode.name}: $expected, helpful line', (tester) async {
        await setSize(tester);
        final fb = RecordingFeedback();
        await tester.pumpWidget(
          _app(
            _state(),
            flags: const UxV3Flags(habit: true),
            feedback: fb,
            mode: mode,
          ),
        );
        await tester.pumpAndSettle();
        await _guessRedFort(tester);
        await tester.pumpAndSettle();

        expect(fb.calls, expected);
        expect(find.textContaining('So close: '), findsOneWidget);
        expect(find.textContaining('km south-east'), findsOneWidget);
        expect(find.textContaining('Travel '), findsNothing);
      });
    }

    testWidgets('no shake (Reduce Motion or not)', (tester) async {
      await setSize(tester);
      for (final reduce in [false, true]) {
        final fb = RecordingFeedback();
        await tester.pumpWidget(
          _app(
            _state(),
            flags: const UxV3Flags(habit: true),
            feedback: fb,
            reduceMotion: reduce,
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Red Fort');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Red Fort Complex').last);
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 40));
          expect(_fieldOffset(tester), 0);
        }
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  testWidgets('flag off: the old chip copy and the shake are unchanged', (
    tester,
  ) async {
    await setSize(tester);
    final fb = RecordingFeedback();
    await tester.pumpWidget(_app(_state(), flags: UxV3Flags.off, feedback: fb));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Red Fort');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Red Fort Complex').last);
    var shook = false;
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 40));
      if (_fieldOffset(tester) > 0.5) shook = true;
    }
    await tester.pumpAndSettle();
    expect(shook, isTrue);
    expect(fb.calls, isEmpty);
    expect(find.textContaining('Travel south-east'), findsOneWidget);
    expect(find.textContaining('So close'), findsNothing);
  });

  group('result with ux_v3_habit on', () {
    testWidgets('missed day: names the site, Learn more, Share, next step', (
      tester,
    ) async {
      await setSize(tester);
      final fb = RecordingFeedback();
      await tester.pumpWidget(
        _app(
          _state(failed: true, guesses: const ['a', 'b', 'c', 'd', 'e']),
          flags: const UxV3Flags(habit: true),
          feedback: fb,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(failedDayCopy('Taj Mahal')), findsOneWidget);
      expect(find.text('See India on your map'), findsOneWidget);
      expect(find.byKey(const Key('challenge-share')), findsOneWidget);
      expect(find.text('Learn more'), findsOneWidget);
      expect(find.textContaining('Better luck'), findsNothing);
      expect(find.text('Go to site on globe'), findsNothing);
    });

    testWidgets('Share opens the image card sheet with the text option', (
      tester,
    ) async {
      await setSize(tester);
      await tester.pumpWidget(
        _app(
          _state(solved: true, cluesRevealed: 2),
          flags: const UxV3Flags(habit: true),
          feedback: RecordingFeedback(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('challenge-share')));
      await tester.tap(find.byKey(const Key('challenge-share')));
      await tester.pumpAndSettle();
      expect(find.text('Share your Heritage day'), findsOneWidget);
      expect(find.byKey(const Key('game-share-image')), findsOneWidget);
      expect(find.byKey(const Key('game-share-text')), findsOneWidget);
      expect(find.text('Square 1:1'), findsOneWidget);
    });

    testWidgets('See on your map closes the game and opens the Map tab', (
      tester,
    ) async {
      await setSize(tester);
      final fb = RecordingFeedback();
      await tester.pumpWidget(
        _app(
          _state(solved: true, cluesRevealed: 2),
          flags: const UxV3Flags(habit: true),
          feedback: fb,
          pushed: true,
        ),
      );
      await tester.tap(find.text('home'));
      await tester.pumpAndSettle();
      expect(find.byType(DailyChallengeScreen), findsOneWidget);

      final btn = find.byKey(const Key('challenge-see-on-map'));
      await tester.ensureVisible(btn);
      await tester.tap(btn);
      await tester.pumpAndSettle();

      expect(find.byType(DailyChallengeScreen), findsNothing);
      expect(NotificationService.instance.pendingTab.value, AppTab.map);
    });

    testWidgets('solve on Full plays fanfare + haptic; Reduce Motion stills', (
      tester,
    ) async {
      await setSize(tester);
      // The overlay plays only for a game finished this session, so solve it.
      final fb = RecordingFeedback();
      await tester.pumpWidget(
        _app(
          _state(),
          flags: const UxV3Flags(habit: true),
          feedback: fb,
          reduceMotion: true,
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Taj');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Taj Mahal').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));

      expect(fb.calls, ['solve', 'haptic']);
      expect(fb.lastResult?.motion, isFalse);
      await tester.pump(const Duration(seconds: 4));
    });
  });
}
