import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/heritage_flags.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/features/challenge/daily_challenge_stats.dart';
import 'package:mobile_flutter/features/journey/side_quests.dart';
import 'package:mobile_flutter/features/play/daily_quests.dart';
import 'package:mobile_flutter/features/play/play_hub_screen.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

DailyQuestsView _view({
  Set<QuestKind> done = const {},
  bool rewarded = false,
  int monthDays = 6,
  bool badge = false,
}) {
  const quests = [
    QuestKind.heritageChallenge,
    QuestKind.openMemory,
    QuestKind.shareCard,
  ];
  return DailyQuestsView(
    day: QuestDayState(
      date: '2026-12-19',
      quests: quests,
      rewarded: rewarded,
      rewardXp: rewarded ? 10 : 0,
    ),
    done: done,
    monthQuestDays: monthDays,
    monthBadgeEarned: badge,
    year: 2026,
    month: 12,
    memoryTrip: TripRecord(
      id: 't1',
      countryCode: 'JP',
      startedOn: DateTime.utc(2019, 4, 2),
      endedOn: DateTime.utc(2019, 4, 12),
      photoCount: 40,
      isManual: false,
    ),
  );
}

Future<void> _pump(
  WidgetTester tester, {
  required DailyQuestsView view,
  DailyChallengeProgress? progress,
  int? weekBest,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(420, 1400);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        // M374 renames the card with heritage_v2; pinned off here.
        heritageV2Provider.overrideWithValue(false),
        dailyQuestsProvider.overrideWith((ref) async => view),
        challengeAggregateProvider.overrideWith(
          (ref) async => const ChallengeAggregate(
            totalPlayed: 5,
            totalSolved: 4,
            currentStreak: 5,
            bestStreak: 5,
            avgGuesses: 1,
            avgClues: 2,
            habit: HabitStreakResult(
              current: 5,
              best: 5,
              freezesHeld: 1,
              freezeDays: [],
              strip: [],
              currentRunFreezeDays: [],
              playedToday: false,
            ),
          ),
        ),
        dailyChallengeProgressProvider.overrideWith((ref) async => progress),
        worldLeapWeekBestProvider.overrideWith((ref) async => weekBest),
        worldLeapBestProvider.overrideWith((ref) async => weekBest),
      ],
      child: const MaterialApp(home: PlayHubScreen()),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  testWidgets('renders header, games, quests and monthly badge', (
    tester,
  ) async {
    await _pump(tester, view: _view(), weekBest: 1200);
    expect(find.text('5 days'), findsOneWidget);
    expect(find.text('1'), findsOneWidget); // freezes
    expect(find.text("Today's Heritage site"), findsOneWidget);
    expect(find.text('5 clues · about 2 minutes'), findsOneWidget);
    expect(find.text('Best this week · 1,200'), findsOneWidget);
    expect(find.text("Play today's Heritage site"), findsOneWidget);
    expect(find.text('Open a memory: Japan 2019'), findsOneWidget);
    expect(find.text('Share any card'), findsOneWidget);
    expect(find.text('December badge · 6 of 10 quest days'), findsOneWidget);
    expect(find.byKey(const Key('play_hub_all_done')), findsNothing);
  });

  testWidgets('done states: Heritage played, quest ticked, all-done moment', (
    tester,
  ) async {
    await _pump(
      tester,
      view: _view(
        done: {
          QuestKind.heritageChallenge,
          QuestKind.openMemory,
          QuestKind.shareCard,
        },
        rewarded: true,
        monthDays: 10,
        badge: true,
      ),
      progress: const DailyChallengeProgress(
        date: '2026-12-19',
        siteId: 's',
        cluesRevealed: 3,
        guesses: [],
        solved: true,
      ),
    );
    expect(find.text('Solved today · new site tomorrow'), findsOneWidget);
    expect(
      find.byKey(const Key('play_hub_quest_done_heritageChallenge')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('play_hub_all_done')), findsOneWidget);
    expect(find.textContaining('+10 XP'), findsOneWidget);
    expect(find.text('December badge earned'), findsOneWidget);
  });

  testWidgets('one quest done shows its tick only', (tester) async {
    await _pump(tester, view: _view(done: {QuestKind.shareCard}));
    expect(
      find.byKey(const Key('play_hub_quest_done_shareCard')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('play_hub_quest_done_openMemory')),
      findsNothing,
    );
  });
}
