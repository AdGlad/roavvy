import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/heritage_flags.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/core/ux_v3_flags.dart';
import 'package:mobile_flutter/data/achievement_repository.dart';
import 'package:mobile_flutter/data/db/roavvy_database.dart';
import 'package:mobile_flutter/data/heritage_repository.dart';
import 'package:mobile_flutter/data/region_repository.dart';
import 'package:mobile_flutter/data/trip_repository.dart';
import 'package:mobile_flutter/data/visit_repository.dart';
import 'package:mobile_flutter/data/xp_repository.dart';
import 'package:mobile_flutter/features/badges/badges_screen.dart';
import 'package:mobile_flutter/features/challenge/daily_challenge_stats.dart';
import 'package:mobile_flutter/features/journey/seasons_providers.dart';
import 'package:mobile_flutter/features/journey/year_recap_flags.dart';
import 'package:mobile_flutter/features/stats/stats_screen.dart';
import 'package:mobile_flutter/features/stats/stats_story.dart';
import 'package:mobile_flutter/features/stats/widgets/achievement_timeline.dart';
import 'package:mobile_flutter/features/stats/widgets/next_achievements_carousel.dart';
import 'package:shared_models/shared_models.dart';

final _year = DateTime.now().year;

Future<void> _pump(
  WidgetTester tester, {
  required UxV3Flags flags,
  SeasonGoalProgress? goal,
}) async {
  await tester.binding.setSurfaceSize(const Size(800, 4000));
  addTearDown(() async => tester.binding.setSurfaceSize(null));
  final db = RoavvyDatabase(NativeDatabase.memory());
  final visits = VisitRepository(db);
  await visits.saveAdded(
    UserAddedCountry(countryCode: 'JP', addedAt: DateTime.utc(2024)),
  );
  await visits.saveAdded(
    UserAddedCountry(countryCode: 'FR', addedAt: DateTime.utc(2024)),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        // M377: pin heritage_v2 off; the card says "Heritage Daily" with it.
        heritageV2Provider.overrideWithValue(false),
        roavvyDatabaseProvider.overrideWithValue(db),
        visitRepositoryProvider.overrideWithValue(visits),
        achievementRepositoryProvider.overrideWithValue(
          AchievementRepository(db),
        ),
        regionRepositoryProvider.overrideWithValue(RegionRepository(db)),
        tripRepositoryProvider.overrideWithValue(TripRepository(db)),
        heritageRepositoryProvider.overrideWithValue(HeritageRepository(db)),
        xpRepositoryProvider.overrideWithValue(XpRepository(db)),
        polygonsProvider.overrideWithValue(const []),
        uxV3FlagsProvider.overrideWithValue(flags),
        yearRecapV2Provider.overrideWithValue(false),
        thisYearCountryCountProvider.overrideWith((ref) async => 2),
        challengeAggregateProvider.overrideWith(
          (ref) async => const ChallengeAggregate(
            totalPlayed: 4,
            totalSolved: 3,
            currentStreak: 2,
            bestStreak: 3,
            avgGuesses: 1.5,
            avgClues: 2.0,
          ),
        ),
        seasonGoalProgressProvider.overrideWith((ref) async => goal),
      ],
      child: const MaterialApp(home: Scaffold(body: StatsScreen())),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(seconds: 2));
}

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  const on = UxV3Flags(progress: true);

  testWidgets('flag on: header → records → badges → this year → details', (
    tester,
  ) async {
    await _pump(tester, flags: on);
    final tops = [
      for (final s in StatsStorySection.values)
        tester.getTopLeft(find.byKey(statsStorySectionKey(s))).dy,
    ];
    for (var i = 1; i < tops.length; i++) {
      expect(tops[i], greaterThan(tops[i - 1]), reason: 'section $i order');
    }
    expect(find.byKey(const Key('stats_level_chip')), findsOneWidget);
  });

  testWidgets('flag on: country count, Daily Challenge, next goal once', (
    tester,
  ) async {
    await _pump(tester, flags: on);
    // Country count: the header ring only (no Countries card, no "2 / 195").
    expect(find.text('Countries'), findsNothing);
    expect(find.textContaining('/ 195'), findsNothing);
    expect(find.textContaining('% of the world'), findsOneWidget);
    // Next goal: the header line only.
    expect(find.textContaining('to unlock "'), findsOneWidget);
    expect(find.byType(NextAchievementsCarousel), findsNothing);
    expect(find.byType(AchievementTimeline), findsNothing);
    // Daily Challenge: its own card in Records; not in the UNESCO tab.
    expect(find.text('Daily Challenge'), findsOneWidget);
    await tester.tap(find.text('🏛️ UNESCO'));
    await tester.pumpAndSettle();
    expect(find.text('Daily Challenge'), findsOneWidget);
  });

  testWidgets('flag on: the badges preview opens the Badges screen', (
    tester,
  ) async {
    await _pump(tester, flags: on);
    final seeAll = find.descendant(
      of: find.byKey(statsStorySectionKey(StatsStorySection.badges)),
      matching: find.byKey(const Key('gallery-see-all-badges')),
    );
    expect(seeAll, findsOneWidget);
    await tester.tap(seeAll);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(BadgesScreen), findsOneWidget);
  });

  testWidgets('flag on: the year card uses the season goal', (tester) async {
    await _pump(
      tester,
      flags: on,
      goal: SeasonGoalProgress(
        goal: SeasonGoal(year: _year, targetNewCountries: 3),
        newCountries: 1,
        isYearOver: false,
      ),
    );
    expect(
      find.text('2 more new countries to reach your goal of 3'),
      findsOneWidget,
    );
    expect(find.textContaining('5-country goal'), findsNothing);
  });

  testWidgets('flag on, no season goal: no target on the year card', (
    tester,
  ) async {
    await _pump(tester, flags: on);
    expect(find.byKey(const Key('year_card_goal_text')), findsNothing);
    expect(find.textContaining('goal'), findsNothing);
  });

  testWidgets('flag off: legacy Stats unchanged', (tester) async {
    await _pump(tester, flags: UxV3Flags.off);
    expect(
      find.byKey(statsStorySectionKey(StatsStorySection.header)),
      findsNothing,
    );
    expect(find.text('Countries'), findsWidgets);
    expect(find.byType(NextAchievementsCarousel), findsOneWidget);
    expect(find.textContaining('5-country goal'), findsOneWidget);
    expect(find.text('2 / 195  ·  1.0%'), findsOneWidget);
  });
}
