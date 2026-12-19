// M372 — First-run tips and fair guessing (heritage_v2): coach marks once +
// replay, alias/typo search, right-country chip, free reveals; flag off keeps
// the M371 behaviour.

import 'dart:io';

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
import 'package:mobile_flutter/features/celebration/celebration_mode.dart';
import 'package:mobile_flutter/features/challenge/daily_challenge_notifier.dart';
import 'package:mobile_flutter/features/challenge/daily_challenge_screen.dart';
import 'package:mobile_flutter/features/challenge/daily_challenge_stats.dart';
import 'package:mobile_flutter/features/challenge/gentle_feedback.dart';
import 'package:mobile_flutter/features/challenge/heritage_coach_marks.dart';
import 'package:mobile_flutter/features/challenge/heritage_fair_guessing.dart';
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

class FixedMode extends CelebrationModeNotifier {
  FixedMode(CelebrationMode m) : super(CelebrationModeStore()) {
    set(m);
  }
}

const _challenge = DailyChallenge(
  siteId: '274',
  clues: [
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

// ~75 km south-east of Machu Picchu, same country.
const _cuzco = WorldHeritageSite(
  siteId: '273',
  name: 'City of Cuzco',
  latitude: -13.516,
  longitude: -71.978,
  countryCode: 'PE',
  inscriptionYear: 1983,
  category: 'cultural',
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

const _sites = [_machu, _cuzco, _petra];

DailyChallengeState _state({int cluesRevealed = 1, bool solved = false}) =>
    DailyChallengeState(
      challenge: _challenge,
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
  bool heritageV2 = true,
  bool reduceMotion = false,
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
      whsAliasesProvider.overrideWith(
        (_) async => {
          '274': ['Machu Picchu'],
          '273': ['Cusco'],
        },
      ),
      challengeFeedbackProvider.overrideWithValue(SilentFeedback()),
      celebrationModeProvider.overrideWith(
        (_) => FixedMode(CelebrationMode.full),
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

  Future<void> setSize(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  DailyChallengeProgress progressOf(WidgetTester tester) =>
      ProviderScope.containerOf(
        tester.element(find.byType(DailyChallengeScreen)),
      ).read(dailyChallengeNotifierProvider).valueOrNull!.progress;

  Future<void> skipTips(WidgetTester tester) async {
    await tester.tap(find.text('Skip tips'));
    await tester.pumpAndSettle();
  }

  group('coach marks', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      NotificationService.instance.pendingTab.value = null;
    });

    testWidgets('show on first play, step through 3 tips, never again', (
      tester,
    ) async {
      await setSize(tester);
      await tester.pumpWidget(_app(_state()));
      await tester.pumpAndSettle();
      expect(find.text('Clue 1 of 5 — clues get easier'), findsOneWidget);
      expect(find.text('Tip 1 of 3'), findsOneWidget);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Type any World Heritage site'), findsOneWidget);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Wrong guesses show how far away you are and unlock the next clue',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Got it'));
      await tester.pumpAndSettle();
      expect(find.byType(HeritageCoachMarks), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(HeritageCoachMarkStore.key), isTrue);

      // A new session: not shown again.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_app(_state()));
      await tester.pumpAndSettle();
      expect(find.byType(HeritageCoachMarks), findsNothing);
    });

    testWidgets('skippable, and "?" replays them', (tester) async {
      await setSize(tester);
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_app(_state()));
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel('Tip 1 of 3. Clue 1 of 5 — clues get easier'),
        findsOneWidget,
      );
      await skipTips(tester);
      expect(find.byType(HeritageCoachMarks), findsNothing);
      await tester.tap(find.byTooltip('How to play'));
      await tester.pumpAndSettle();
      expect(find.text('Clue 1 of 5 — clues get easier'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('not shown when the game is already over', (tester) async {
      await setSize(tester);
      await tester.pumpWidget(_app(_state(solved: true)));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(HeritageCoachMarks), findsNothing);
      expect(find.byTooltip('How to play'), findsNothing);
      await tester.pump(const Duration(seconds: 4));
    });
  });

  group('fair guessing (flag on)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({
        HeritageCoachMarkStore.key: true,
      });
      NotificationService.instance.pendingTab.value = null;
    });

    testWidgets('alias search shows "alias · official name" and solves', (
      tester,
    ) async {
      await setSize(tester);
      await tester.pumpWidget(_app(_state()));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'machu pichu');
      await tester.pumpAndSettle();
      final label = 'Machu Picchu · Historic Sanctuary of Machu Picchu';
      expect(find.text(label), findsOneWidget);
      await tester.tap(find.text(label));
      await tester.pump();
      expect(progressOf(tester).solved, isTrue);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('a wrong site in the right country shows the teal chip', (
      tester,
    ) async {
      await setSize(tester);
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_app(_state()));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Cusco');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cusco · City of Cuzco'));
      await tester.pumpAndSettle();
      expect(progressOf(tester).solved, isFalse);
      expect(progressOf(tester).guesses, ['City of Cuzco']);
      expect(find.byType(RightCountryChip), findsOneWidget);
      expect(find.textContaining('Right country!'), findsOneWidget);
      expect(find.text('4 guesses left'), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          RegExp(r'^Right country, \d+ kilometres away\. Not solved yet\.$'),
        ),
        findsOneWidget,
      );

      // Another country: no chip.
      await tester.enterText(find.byType(TextField), 'Petra');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Petra').last);
      await tester.pumpAndSettle();
      expect(find.byType(RightCountryChip), findsNothing);
      handle.dispose();
    });

    testWidgets('reveals are free and recorded; Reveal Clue stays to clue 5', (
      tester,
    ) async {
      await setSize(tester);
      await tester.pumpWidget(_app(_state()));
      await tester.pumpAndSettle();
      for (var i = 0; i < 4; i++) {
        expect(find.text('5 guesses left'), findsOneWidget);
        await tester.tap(find.textContaining('Reveal Clue'));
        await tester.pumpAndSettle();
      }
      expect(progressOf(tester).reveals, 4);
      expect(progressOf(tester).cluesRevealed, 5);
      expect(progressOf(tester).failed, isFalse);
      expect(find.text('5 guesses left'), findsOneWidget);
      // At clue 5 the player can still guess, or give up.
      expect(find.text('Reveal Answer'), findsOneWidget);
      await tester.tap(find.text('Reveal Answer'));
      await tester.pump();
      expect(progressOf(tester).failed, isTrue);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('the game still ends after 5 wrong guesses', (tester) async {
      await setSize(tester);
      await tester.pumpWidget(_app(_state()));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Reveal Clue'));
      await tester.pumpAndSettle();
      late DailyChallengeProgress p;
      for (var i = 0; i < 5; i++) {
        await tester.enterText(find.byType(TextField), 'Petra');
        await tester.pumpAndSettle();
        p = progressOf(tester);
        await tester.tap(find.text('Petra').last);
        await tester.pumpAndSettle();
      }
      expect(p.guesses.length, 4); // read before the 5th guess
      final container = ProviderScope.containerOf(
        tester.element(find.byType(DailyChallengeScreen)),
      );
      final end = container.read(dailyChallengeNotifierProvider).value!;
      expect(end.progress.failed, isTrue);
      expect(end.progress.guesses.length, 5);
      expect(end.progress.reveals, 1);
    });
  });

  group('flag off', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      NotificationService.instance.pendingTab.value = null;
    });

    testWidgets('no tips, no "?", no chip, no aliases; reveals use a guess', (
      tester,
    ) async {
      await setSize(tester);
      await tester.pumpWidget(_app(_state(), heritageV2: false));
      await tester.pumpAndSettle();
      expect(find.byType(HeritageCoachMarks), findsNothing);
      expect(find.byTooltip('How to play'), findsNothing);

      await tester.enterText(find.byType(TextField), 'Machu Picchu');
      await tester.pumpAndSettle();
      expect(find.textContaining(' · '), findsNothing);
      // Aliases don't exist with the flag off.
      await tester.enterText(find.byType(TextField), 'Cusco');
      await tester.pumpAndSettle();
      expect(find.textContaining('Cuzco'), findsNothing);

      await tester.enterText(find.byType(TextField), 'Cuzco');
      await tester.pumpAndSettle();
      await tester.tap(find.text('City of Cuzco').last);
      await tester.pumpAndSettle();
      expect(find.byType(RightCountryChip), findsNothing);
      expect(find.text('4 guesses left'), findsOneWidget);

      await tester.tap(find.textContaining('Reveal Clue'));
      await tester.pumpAndSettle();
      expect(find.text('3 guesses left'), findsOneWidget);
    });
  });

  group('bundled alias table', () {
    final sitesJson = File('assets/geodata/whs_sites.json').readAsStringSync();
    final sites = parseWhsSitesJson(sitesJson);
    // Both sources, as whsAliasesProvider merges them: `aliases` inside
    // whs_sites.json (M376) and the M372 curated/derived file.
    final aliases = parseWhsAliases(
      sitesJson: sitesJson,
      aliasesJson: File('assets/geodata/whs_aliases.json').readAsStringSync(),
    );
    final index = HeritageSearchIndex(sites, aliases: aliases);
    String? top(String q) => index.search(q).firstOrNull?.site.siteId;

    for (final (query, id) in [
      ('Machu Picchu', '274'),
      ('machu pichu', '274'),
      ('Colosseum', '91'),
      ('Uluru', '447'),
      ('Ayers Rock', '447'),
      ('Galapagos', '1'),
      ('Pyramids of Giza', '86'),
      ('Angkor Wat', '668'),
      ('Forbidden City', '439'),
      ('Victoria Falls', '509'),
      ('Genbaku Dome', '775'),
      ('Petra', '326'),
      ('Taj Mahal', '252'),
      ('Sagrada Familia', '320'),
      ('Chichen Itza', '483'),
      ('Göreme', '357'),
      ('Goreme', '357'),
      // From whs_sites.json `aliases` (M376).
      ('Minaret of Jam', '211'),
      ('Buddhas of Bamiyan', '208'),
      ('Budj Bim', '1577'),
    ]) {
      test('"$query" finds $id first', () => expect(top(query), id));
    }

    test('loads hundreds of aliases', () {
      expect(aliases.length, greaterThan(400));
      expect(aliases['274'], contains('Machu Picchu'));
    });
  });
}
