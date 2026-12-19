// M362 "One status ladder": LevelTable is the single source for every level
// surface, and with ux_v3_progress no second ladder (persona, "Top X%",
// target-based rarity) shows in everyday UI. Flag off is unchanged.
import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/core/ux_v3_flags.dart';
import 'package:mobile_flutter/data/db/roavvy_database.dart';
import 'package:mobile_flutter/data/xp_repository.dart';
import 'package:mobile_flutter/features/challenge/daily_challenge_stats.dart';
import 'package:mobile_flutter/features/journey/model/journey_model.dart';
import 'package:mobile_flutter/features/journey/widgets/journey_header.dart';
import 'package:mobile_flutter/features/map/xp_level_bar.dart';
import 'package:mobile_flutter/features/scan/level_up_sheet.dart';
import 'package:mobile_flutter/features/stats/widgets/achievement_gallery.dart';
import 'package:mobile_flutter/features/stats/widgets/travel_progress_hero.dart';
import 'package:mobile_flutter/features/xp/level_style.dart';
import 'package:mobile_flutter/features/xp/xp_event.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('LevelTable is the single source', () {
    test('xp_event lists are views of LevelTable', () {
      expect(kLevelLabels, LevelTable.names);
      expect(kLevelEmojis, LevelTable.emojis);
      expect(kXpThresholds, LevelTable.thresholds);
      expect(XpState.zero.levelLabel, LevelTable.levels.first.name);
    });

    test('XpState levels and labels come from LevelTable', () {
      for (final l in LevelTable.levels) {
        for (final xp in [l.xpRequired, l.xpRequired + 1]) {
          final s = xpStateFromTotal(xp);
          expect(s.level, l.level);
          expect(s.levelLabel, l.name);
        }
        expect(levelEmojiForLabel(l.name), l.emoji);
      }
      final top = xpStateFromTotal(LevelTable.max.xpRequired + 500);
      expect(top.xpToNextLevel, 0);
      expect(top.progressFraction, 1.0);
    });

    test('Journey caption names the next level from LevelTable', () {
      for (final l in LevelTable.levels) {
        final caption = journeyXpCaption(
          JourneyXp(
            totalXp: l.xpRequired,
            level: l.level,
            levelLabel: l.name,
            progressFraction: 0,
            xpToNextLevel: l.level == LevelTable.count ? 0 : 10,
          ),
        );
        final next = LevelTable.next(l.level);
        expect(
          caption,
          next == null ? 'Top level reached' : '10 XP to ${next.name}',
        );
      }
    });

    testWidgets('level-up sheet shows the table emoji and name', (
      tester,
    ) async {
      for (final l in LevelTable.levels) {
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey(l.level),
            home: LevelUpSheet(levelLabel: l.name),
          ),
        );
        expect(find.text(l.emoji), findsOneWidget);
        expect(find.text("You're now a ${l.name}!"), findsOneWidget);
      }
    });
  });

  group('Map level chip', () {
    late RoavvyDatabase db;
    setUp(() => db = RoavvyDatabase(NativeDatabase.memory()));
    tearDown(() => db.close());

    Future<void> pumpBar(WidgetTester tester, UxV3Flags flags) async {
      final repo = XpRepository(db);
      await tester.runAsync(
        () => repo.award(
          XpEvent(
            id: 'seed',
            reason: XpReason.share,
            amount: 300,
            awardedAt: DateTime.utc(2026),
          ),
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            uxV3FlagsProvider.overrideWithValue(flags),
            xpRepositoryProvider.overrideWithValue(repo),
          ],
          child: const MaterialApp(home: Scaffold(body: XpLevelBar())),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }

    Color chipColour(WidgetTester tester) =>
        ((tester
                    .widget<Container>(find.byKey(const Key('xp_level_chip')))
                    .decoration
                as BoxDecoration?)!
            .color)!;

    testWidgets('flag on: colour, emoji and name from LevelTable', (
      tester,
    ) async {
      await pumpBar(tester, UxV3Flags.allOn);
      final nav = LevelTable.forLevel(3);
      expect(find.text('${nav.emoji} ${nav.name}'), findsOneWidget);
      expect(chipColour(tester), levelColour(3));
    });

    testWidgets('flag off: unchanged gold chip and plain label', (
      tester,
    ) async {
      await pumpBar(tester, UxV3Flags.off);
      expect(find.text('Navigator'), findsOneWidget);
      expect(chipColour(tester), const Color(0xFFFFD700));
    });
  });

  group('Journey level pill', () {
    Future<Color> pill(WidgetTester tester, {required bool ladder}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: JourneyCollapsedBar(
              xp: const JourneyXp(
                totalXp: 600,
                level: 4,
                levelLabel: 'Globetrotter',
                progressFraction: 0.2,
                xpToNextLevel: 400,
              ),
              ladder: ladder,
              onLevelsTap: () {},
              onShare: null,
            ),
          ),
        ),
      );
      return ((tester
                  .widget<Container>(
                    find.byKey(const Key('journey_level_pill')),
                  )
                  .decoration
              as BoxDecoration?)!
          .color)!;
    }

    testWidgets('flag on uses the LevelTable colour', (tester) async {
      expect(await pill(tester, ladder: true), levelColour(4));
      expect(find.text('400 XP to Pathfinder'), findsOneWidget);
    });

    testWidgets('flag off keeps gold', (tester) async {
      expect(await pill(tester, ladder: false), isNot(levelColour(4)));
    });
  });

  group('no second ladder on Stats', () {
    Future<void> pumpHero(WidgetTester tester, {int? xpLevel}) async {
      await tester.binding.setSurfaceSize(const Size(500, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: TravelProgressHero(
                  countryCount: 7,
                  unlockedIds: const {},
                  xpLevel: xpLevel,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
    }

    testWidgets('flag on: level chip, no persona, no Top X%', (tester) async {
      await pumpHero(tester, xpLevel: 3);
      expect(find.byKey(const Key('stats_level_chip')), findsOneWidget);
      expect(find.text('🗺️ Level 3 · Navigator'), findsOneWidget);
      expect(find.text('Frequent Flyer'), findsNothing);
      expect(find.textContaining('Top '), findsNothing);
    });

    testWidgets('flag off: persona and ranking unchanged', (tester) async {
      await pumpHero(tester);
      expect(find.byKey(const Key('stats_level_chip')), findsNothing);
      expect(find.text('Frequent Flyer'), findsOneWidget);
      expect(find.text('Top 40%'), findsOneWidget);
    });

    Future<void> pumpGallery(WidgetTester tester, UxV3Flags flags) async {
      final rare = kAchievements.firstWhere(
        (a) =>
            a.category == AchievementCategory.countries &&
            a.progressTarget >= 15 &&
            a.progressTarget < 50,
      );
      await tester.binding.setSurfaceSize(const Size(500, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            uxV3FlagsProvider.overrideWithValue(flags),
            challengeAggregateProvider.overrideWith(
              (ref) => Completer<ChallengeAggregate>().future,
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: AchievementGallery(
                unlockedById: {rare.id: DateTime(2026)},
                countryCount: rare.progressTarget,
                continentCount: 1,
                tripCount: 1,
                thisYearCount: 0,
                heritageCount: 0,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('flag on: no rarity badges', (tester) async {
      await pumpGallery(tester, UxV3Flags.allOn);
      expect(find.text('💙 Rare'), findsNothing);
      expect(find.text('💜 Epic'), findsNothing);
      expect(find.text('👑 Legendary'), findsNothing);
    });

    testWidgets('flag off: rarity badge unchanged', (tester) async {
      await pumpGallery(tester, UxV3Flags.off);
      expect(find.text('💙 Rare'), findsWidgets);
      // M363: no Badges entry with the flag off.
      expect(find.byKey(const Key('gallery-see-all-badges')), findsNothing);
    });

    testWidgets('M363 flag on: gallery "See all" entry to Badges', (
      tester,
    ) async {
      await pumpGallery(tester, UxV3Flags.allOn);
      expect(find.byKey(const Key('gallery-see-all-badges')), findsOneWidget);
    });
  });
}
