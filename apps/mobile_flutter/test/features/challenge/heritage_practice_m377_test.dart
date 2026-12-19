// M377 — Heritage Daily practice archive (heritage_v2): missed-day listing,
// practice never touches the streak, stars + passport stamp added, XP inside
// the side-quest cap, days played as the daily excluded, flag off unchanged,
// and the v18 schema migration.

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/heritage_flags.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/core/ux_v3_flags.dart';
import 'package:mobile_flutter/data/daily_challenge_repository.dart';
import 'package:mobile_flutter/data/db/roavvy_database.dart';
import 'package:mobile_flutter/data/xp_repository.dart';
import 'package:mobile_flutter/features/celebration/celebration_mode.dart';
import 'package:mobile_flutter/features/celebration/celebration_queue.dart';
import 'package:mobile_flutter/features/celebration/celebration_rules.dart';
import 'package:mobile_flutter/features/challenge/gentle_feedback.dart';
import 'package:mobile_flutter/features/challenge/heritage_coach_marks.dart';
import 'package:mobile_flutter/features/challenge/heritage_fair_guessing.dart';
import 'package:mobile_flutter/features/challenge/heritage_result.dart';
import 'package:mobile_flutter/features/challenge/daily_challenge_notifier.dart';
import 'package:mobile_flutter/features/challenge/daily_challenge_service.dart';
import 'package:mobile_flutter/features/challenge/daily_challenge_stats.dart';
import 'package:mobile_flutter/features/challenge/habit_streak_xp.dart';
import 'package:mobile_flutter/features/challenge/practice/practice_providers.dart';
import 'package:mobile_flutter/features/challenge/practice/practice_screen.dart';
import 'package:mobile_flutter/features/heritage_passport/passport_providers.dart';
import 'package:mobile_flutter/features/stats/widgets/daily_challenge_card.dart';
import 'package:mobile_flutter/features/xp/xp_event.dart';
import 'package:mobile_flutter/features/xp/xp_notifier.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SilentFeedback extends ChallengeFeedback {
  @override
  void softTone() {}
  @override
  void solveTone() {}
  @override
  void lightHaptic() {}
  @override
  void clueTone(int clue) {}
}

class _QuietOutput implements HeritageCelebrationOutput {
  @override
  void heavyHaptic() {}
  @override
  void mediumHaptic() {}
  @override
  void lightHaptic() {}
  @override
  void celebrationSound() {}
}

class _FixedMode extends CelebrationModeNotifier {
  _FixedMode() : super(CelebrationModeStore()) {
    set(CelebrationMode.calm);
  }
}

const _today = '2026-12-19';
DateTime _clock() => DateTime(2026, 12, 19, 9);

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

const _sites = [_petra, _machu];

Map<String, dynamic> _doc(String siteId, {Object difficulty = 'easy'}) => {
  'siteId': siteId,
  'difficulty': difficulty,
  'clues': [
    for (var i = 1; i <= 5; i++) {'type': 'geography', 'text': 'Clue $i'},
  ],
};

DailyChallenge _challenge(String siteId) =>
    DailyChallenge.fromFirestore(_doc(siteId));

Future<void> _daily(
  ChallengeStatsService stats,
  String date, {
  bool solved = true,
}) => stats.record(
  date: date,
  siteId: '326',
  solved: solved,
  guessesUsed: 0,
  cluesUsed: 2,
);

List<Override> _overrides(
  RoavvyDatabase db,
  FakeFirebaseFirestore fs, {
  bool flag = true,
  bool habit = false,
}) => [
  heritageV2Provider.overrideWithValue(flag),
  uxV3FlagsProvider.overrideWithValue(
    habit ? const UxV3Flags(habit: true) : UxV3Flags.off,
  ),
  roavvyDatabaseProvider.overrideWithValue(db),
  challengeStatsServiceProvider.overrideWithValue(
    ChallengeStatsService(db, clock: _clock),
  ),
  allWhsSitesProvider.overrideWith((_) async => _sites),
  practiceChallengeServiceProvider.overrideWithValue(
    DailyChallengeService(firestore: fs),
  ),
  practiceClockProvider.overrideWithValue(_clock),
  effectiveVisitsProvider.overrideWith((_) async => const []),
  tripListProvider.overrideWith((_) async => const []),
  visitedHeritageProvider.overrideWith((_) async => const []),
];

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  late RoavvyDatabase db;
  late ChallengeStatsService stats;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = RoavvyDatabase(NativeDatabase.memory());
    stats = ChallengeStatsService(db, clock: _clock);
  });
  tearDown(() => db.close());

  group('stats: practice is counted apart', () {
    test('practice rows never touch the streak or the win rate', () async {
      await _daily(stats, '2026-12-18');
      await _daily(stats, '2026-12-19', solved: false);
      final before = await stats.loadAggregate(habit: true);

      // Practice fills the days before the run, solved.
      for (final d in ['2026-12-17', '2026-12-16', '2026-12-15']) {
        await stats.record(
          date: d,
          siteId: '274',
          solved: true,
          guessesUsed: 0,
          cluesUsed: 2,
          practice: true,
        );
      }
      final after = await stats.loadAggregate(habit: true);
      expect(after.currentStreak, before.currentStreak);
      expect(after.bestStreak, before.bestStreak);
      expect(after.habit!.current, before.habit!.current);
      expect(after.totalPlayed, 2);
      expect(after.totalSolved, 1);
      expect(after.stars.days, 2);
      expect(after.practicePlayed, 3);
      expect(after.practiceSolved, 3);
      expect(after.practiceStars, 9);

      // The solved-day (flag off) streak ignores practice too.
      final legacy = await stats.loadAggregate();
      expect(legacy.currentStreak, 0);
      expect(legacy.bestStreak, 1);
    });

    test('daily-only reads leave practice out', () async {
      await stats.record(
        date: '2026-12-10',
        siteId: '274',
        solved: true,
        guessesUsed: 0,
        cluesUsed: 1,
        practice: true,
      );
      expect(await stats.hasPlayed('2026-12-10'), isFalse);
      expect(await stats.last30Days(), isEmpty);
      expect(await stats.heritageDayRows(), isEmpty);
    });
  });

  group('playing a practice day', () {
    Future<DailyChallengeNotifier> practiceNotifier(String date) async {
      final repo = DailyChallengeRepository(db);
      final state = buildInitialChallengeState(
        challenge: _challenge('274'),
        savedProgress: await repo.loadToday(date),
        allSites: _sites,
        date: date,
      );
      return DailyChallengeNotifier(
        initial: AsyncValue.data(state),
        repo: repo,
        allSites: _sites,
        statsService: stats,
        freeReveals: true,
        practice: true,
      );
    }

    test('stars stored, stamp added, streak untouched', () async {
      await _daily(stats, '2026-12-18');
      final streakBefore = (await stats.loadAggregate(habit: true)).habit!;

      final n = await practiceNotifier('2026-12-10');
      expect(n.state.value!.progress.date, '2026-12-10');
      await n.revealNextClue(); // clue 2, free
      expect(await n.submitGuess(_machu.name, siteId: _machu.siteId), isTrue);

      final progress = await db.select(db.dailyChallengeProgressTable).get();
      expect(progress.single.date, '2026-12-10');
      expect(progress.single.practice, 1);
      final rows = await db.select(db.challengeStatsTable).get();
      final row = rows.firstWhere((r) => r.date == '2026-12-10');
      expect(row.practice, 1);
      expect(row.solved, 1);
      expect(
        HeritageScore.fromHistory(solved: true, cluesUsed: row.cluesUsed),
        3,
      );

      final agg = await stats.loadAggregate(habit: true);
      expect(agg.habit!.current, streakBefore.current);
      expect(agg.totalPlayed, 1);
      expect(agg.practiceStars, 3);

      final c = ProviderContainer(
        overrides: _overrides(db, FakeFirebaseFirestore()),
      );
      addTearDown(c.dispose);
      final passport = await c.read(heritagePassportProvider.future);
      final stamp = passport!.stamps.firstWhere((s) => s.date == '2026-12-10');
      expect(stamp.siteId, '274');
      expect(stamp.stars, 3);
      expect(stamp.practice, isTrue);
      expect(passport.stamps, hasLength(2));
    });

    test('practice XP stays inside the shared side-quest cap', () async {
      final xp = XpNotifier(XpRepository(db));
      await Future<void>.delayed(Duration.zero);
      final practiceStore = HeritagePlayXpStore(
        key: HeritagePlayXpStore.kPracticeRewardedDaysKey,
        keepDays: 400,
      );
      final at = DateTime(2026, 12, 19, 10);
      // Today's daily already earned 10 and another side quest 10.
      expect(
        await rewardHeritagePlayDay(
          store: HeritagePlayXpStore(),
          xp: xp,
          date: _today,
          at: at,
        ),
        10,
      );
      await xp.awardCapped(reason: XpReason.sideQuest, source: 'wl', at: at);

      Future<int> practise(String d) => rewardHeritagePlayDay(
        store: practiceStore,
        xp: xp,
        date: d,
        at: at,
        source: 'heritage_practice',
      );
      expect(await practise('2026-12-10'), 10); // 30/30
      expect(await practise('2026-12-11'), 0); // capped
      expect(await practise('2026-12-10'), 0); // never twice
    });

    test(
      'a practice day never pushes today out of the daily XP list',
      () async {
        final xp = XpNotifier(XpRepository(db));
        await Future<void>.delayed(Duration.zero);
        final daily = HeritagePlayXpStore();
        await rewardHeritagePlayDay(store: daily, xp: xp, date: _today);
        final practice = HeritagePlayXpStore(
          key: HeritagePlayXpStore.kPracticeRewardedDaysKey,
        );
        for (var i = 1; i <= 20; i++) {
          await practice.markRewarded('2026-11-${'$i'.padLeft(2, '0')}');
        }
        expect(await daily.markRewarded(_today), isFalse);
      },
    );
  });

  group('missed-day listing', () {
    late FakeFirebaseFirestore fs;

    setUp(() async {
      fs = FakeFirebaseFirestore();
      final col = fs.collection('daily_challenge');
      await col.doc('2026-12-20').set(_doc('274')); // future
      await col.doc('2026-12-19').set(_doc('274')); // today
      await col.doc('2026-12-18').set(_doc('326')); // played as daily
      await col.doc('2026-12-17').set(_doc('274', difficulty: 4));
      await col.doc('2026-12-16').set(_doc('326', difficulty: 'hard'));
      await col.doc('2026-11-01').set(_doc('326')); // page 1
    });

    test('service lists a range by date with difficulty only', () async {
      final list = await DailyChallengeService(
        firestore: fs,
      ).listRange(from: '2026-12-16', toExclusive: '2026-12-19');
      expect(list.map((c) => c.date).toSet(), {
        '2026-12-16',
        '2026-12-17',
        '2026-12-18',
      });
      final c17 = list.firstWhere((c) => c.date == '2026-12-17');
      expect(c17.difficultyLevel, 4);
      expect(c17.difficulty, 'hard');
    });

    test('last 30 first, then older pages; daily days excluded', () async {
      await _daily(stats, '2026-12-18');
      // An unfinished practice day shows as in progress.
      await DailyChallengeRepository(db).save(
        const DailyChallengeProgress(
          date: '2026-12-16',
          siteId: '326',
          cluesRevealed: 2,
          guesses: [],
          solved: false,
        ),
        practice: true,
      );
      final c = ProviderContainer(overrides: _overrides(db, fs));
      addTearDown(c.dispose);
      c.listen(practiceDaysProvider, (_, __) {});
      await c.read(practiceLocalStateProvider.future);
      await pumpEventQueue();

      var days = c.read(practiceDaysProvider)!;
      expect(days.map((d) => d.date), ['2026-12-17', '2026-12-16']);
      expect(days.first.status, PracticeStatus.open);
      expect(days.last.status, PracticeStatus.inProgress);
      expect(c.read(practiceListControllerProvider).hasMore, isTrue);

      final ctrl = c.read(practiceListControllerProvider.notifier);
      await ctrl.loadNextPage(); // page 1: Oct 20 – Nov 18
      days = c.read(practiceDaysProvider)!;
      expect(days.last.date, '2026-11-01');
      await ctrl.loadNextPage(); // page 2: empty -> no more
      expect(c.read(practiceListControllerProvider).hasMore, isFalse);
    });

    test('a day played as the daily cannot be opened as practice', () async {
      await _daily(stats, '2026-12-18');
      final c = ProviderContainer(overrides: _overrides(db, fs));
      addTearDown(c.dispose);
      c.listen(practiceInitProvider('2026-12-18'), (_, __) {});
      c.listen(practiceInitProvider(_today), (_, __) {});
      await expectLater(
        c.read(practiceInitProvider('2026-12-18').future),
        throwsA(isA<PracticeDayUnavailable>()),
      );
      await expectLater(
        c.read(practiceInitProvider(_today).future),
        throwsA(isA<PracticeDayUnavailable>()),
      );
      c.listen(practiceInitProvider('2026-12-17'), (_, __) {});
      final s = await c.read(practiceInitProvider('2026-12-17').future);
      expect(s.progress.date, '2026-12-17');
      expect(s.site.siteId, '274');
    });

    testWidgets('list shows date and difficulty only, no site names', (
      tester,
    ) async {
      await tester.runAsync(() => _daily(stats, '2026-12-18'));
      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(db, fs),
          child: const MaterialApp(home: PracticeScreen()),
        ),
      );
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(find.byKey(const Key('practice-day-2026-12-17')), findsOneWidget);
      expect(find.byKey(const Key('practice-day-2026-12-16')), findsOneWidget);
      expect(find.byKey(const Key('practice-day-2026-12-18')), findsNothing);
      expect(find.text(practiceDateLabel('2026-12-17')), findsOneWidget);
      expect(find.text('Hard'), findsNWidgets(2));
      expect(find.textContaining('Petra'), findsNothing);
      expect(find.textContaining('Machu'), findsNothing);
      expect(find.textContaining('never changes your streak'), findsOneWidget);
      expect(find.byKey(const Key('practice-load-older')), findsOneWidget);
    });
  });

  testWidgets('the game screen plays a practice day: no streak, no share, '
      'no countdown, stamp + Practice note', (tester) async {
    SharedPreferences.setMockInitialValues({HeritageCoachMarkStore.key: true});
    await tester.binding.setSurfaceSize(const Size(400, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final fs = FakeFirebaseFirestore();
    await tester.runAsync(() async {
      await fs.collection('daily_challenge').doc('2026-12-17').set(_doc('274'));
      await _daily(stats, '2026-12-18');
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ..._overrides(db, fs, habit: true),
          dailyChallengeRepositoryProvider.overrideWithValue(
            DailyChallengeRepository(db),
          ),
          whsAliasesProvider.overrideWith((_) async => const {}),
          challengeFeedbackProvider.overrideWithValue(_SilentFeedback()),
          celebrationModeProvider.overrideWith((_) => _FixedMode()),
          celebrationQueueProvider.overrideWithValue(
            CelebrationQueue(
              rules: () => const CelebrationTierRules(),
              mode: () => CelebrationMode.calm,
            ),
          ),
          heritageCelebrationOutputProvider.overrideWithValue(_QuietOutput()),
          heritageClockProvider.overrideWithValue(() => _clock()),
          heritagePracticeXpStoreProvider.overrideWithValue(
            HeritagePlayXpStore(
              key: HeritagePlayXpStore.kPracticeRewardedDaysKey,
            ),
          ),
        ],
        child: const MaterialApp(
          home: PracticeChallengeScope(date: '2026-12-17'),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Practice'), findsOneWidget);
    expect(find.text('17 December 2026'), findsOneWidget);
    expect(find.byTooltip('Refresh challenge'), findsNothing);
    expect(find.text('Clue 1'), findsWidgets);

    await tester.enterText(find.byType(TextField), 'Historic Sanctuary');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Historic Sanctuary of Machu Picchu').last);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.byKey(const Key('heritage-practice-note')), findsOneWidget);
    expect(find.byKey(const Key('challenge-share')), findsNothing);
    expect(find.byKey(const Key('heritage-countdown')), findsNothing);
    expect(find.byKey(const Key('heritage-streak')), findsNothing);

    await tester.pumpWidget(const SizedBox());
    final rows = await tester.runAsync(
      () => db.select(db.challengeStatsTable).get(),
    );
    final row = rows!.firstWhere((r) => r.date == '2026-12-17');
    expect(row.practice, 1);
    expect(row.solved, 1);
    final agg = await tester.runAsync(() => stats.loadAggregate(habit: true));
    expect(agg!.totalPlayed, 1);
    expect(agg.practicePlayed, 1);
  });

  group('flag off unchanged', () {
    testWidgets('no practice entry points', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(db, FakeFirebaseFirestore(), flag: false),
          child: MaterialApp(
            home: Scaffold(
              appBar: AppBar(actions: const [PracticeEntryButton()]),
              body: const PracticeStatsCard(),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('heritage-practice-entry')), findsNothing);
      expect(find.byKey(const Key('heritage-practice-stats')), findsNothing);
      expect(find.text('Practice'), findsNothing);
    });

    testWidgets('flag on shows them', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(db, FakeFirebaseFirestore()),
          child: MaterialApp(
            home: Scaffold(
              appBar: AppBar(actions: const [PracticeEntryButton()]),
              body: const PracticeStatsCard(),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('heritage-practice-entry')), findsOneWidget);
      expect(find.byKey(const Key('heritage-practice-stats')), findsOneWidget);
    });

    for (final flag in [true, false]) {
      testWidgets('Stats-tab card name follows the flag ($flag)', (
        tester,
      ) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [heritageV2Provider.overrideWithValue(flag)],
            child: const MaterialApp(
              home: Scaffold(
                body: DailyChallengeCard(
                  aggregate: ChallengeAggregate(
                    totalPlayed: 1,
                    totalSolved: 1,
                    currentStreak: 1,
                    bestStreak: 1,
                    avgGuesses: 0,
                    avgClues: 2,
                  ),
                ),
              ),
            ),
          ),
        );
        expect(
          find.text('Heritage Daily'),
          flag ? findsOneWidget : findsNothing,
        );
        expect(
          find.text('Daily Challenge'),
          flag ? findsNothing : findsOneWidget,
        );
      });
    }

    test('rows saved without practice stay daily rows', () async {
      await DailyChallengeRepository(db).save(
        const DailyChallengeProgress(
          date: _today,
          siteId: '326',
          cluesRevealed: 1,
          guesses: [],
          solved: false,
        ),
      );
      await _daily(stats, _today);
      expect(
        (await db.select(db.dailyChallengeProgressTable).get()).single.practice,
        0,
      );
      expect(
        (await db.select(db.challengeStatsTable).get()).single.practice,
        0,
      );
      expect(await stats.hasPlayed(_today), isTrue);
    });
  });

  group('schema v18 migration', () {
    const statsV17 = '''
      CREATE TABLE challenge_stats_table (
        date TEXT NOT NULL PRIMARY KEY,
        site_id TEXT NOT NULL,
        solved INTEGER NOT NULL DEFAULT 0,
        guesses_used INTEGER NOT NULL DEFAULT 0,
        clues_used INTEGER NOT NULL DEFAULT 1,
        duration_secs INTEGER NOT NULL DEFAULT 0)''';

    test('v17 -> v18 adds practice = 0 to existing rows', () async {
      final old = RoavvyDatabase(
        NativeDatabase.memory(
          setup: (raw) {
            raw.execute('''
              CREATE TABLE daily_challenge_progress_table (
                date TEXT NOT NULL PRIMARY KEY,
                site_id TEXT NOT NULL,
                clues_revealed INTEGER NOT NULL DEFAULT 1,
                guesses TEXT NOT NULL DEFAULT '[]',
                solved INTEGER NOT NULL DEFAULT 0,
                solved_at_clue INTEGER NULL,
                failed INTEGER NOT NULL DEFAULT 0,
                reveals INTEGER NOT NULL DEFAULT 0)''');
            raw.execute(statsV17);
            raw.execute(
              "INSERT INTO daily_challenge_progress_table (date, site_id) "
              "VALUES ('2026-12-18', '326')",
            );
            raw.execute(
              "INSERT INTO challenge_stats_table (date, site_id, solved) "
              "VALUES ('2026-12-18', '326', 1)",
            );
            raw.execute('PRAGMA user_version = 17');
          },
        ),
      );
      addTearDown(old.close);
      final p = await old.select(old.dailyChallengeProgressTable).get();
      expect(p.single.practice, 0);
      final s = await old.select(old.challengeStatsTable).get();
      expect(s.single.practice, 0);
      await old
          .into(old.challengeStatsTable)
          .insert(
            ChallengeStatsTableCompanion.insert(
              date: '2026-12-01',
              siteId: '274',
              practice: const Value(1),
            ),
          );
      expect(
        (await ChallengeStatsService(old, clock: _clock).loadAggregate())
            .practicePlayed,
        1,
      );
    });

    test('v16 -> v18 runs the v17 reveal step with the new column', () async {
      final old = RoavvyDatabase(
        NativeDatabase.memory(
          setup: (raw) {
            raw.execute('''
              CREATE TABLE daily_challenge_progress_table (
                date TEXT NOT NULL PRIMARY KEY,
                site_id TEXT NOT NULL,
                clues_revealed INTEGER NOT NULL DEFAULT 1,
                guesses TEXT NOT NULL DEFAULT '[]',
                solved INTEGER NOT NULL DEFAULT 0,
                solved_at_clue INTEGER NULL,
                failed INTEGER NOT NULL DEFAULT 0)''');
            raw.execute(statsV17);
            raw.execute('''
              CREATE TABLE photo_gps_cache (x INTEGER)''');
            raw.execute(
              "INSERT INTO daily_challenge_progress_table "
              "(date, site_id, guesses) VALUES ('2026-12-18', '326', "
              "'[\"\",\"Petra\"]')",
            );
            raw.execute('PRAGMA user_version = 16');
          },
        ),
      );
      addTearDown(old.close);
      final p = await old.select(old.dailyChallengeProgressTable).get();
      expect(p.single.reveals, 1);
      expect(p.single.guesses, '["Petra"]');
      expect(p.single.practice, 0);
    });
  });
}
