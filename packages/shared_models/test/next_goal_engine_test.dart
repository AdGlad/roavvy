import 'package:shared_models/shared_models.dart';
import 'package:test/test.dart';

Achievement _a(String id) => kAchievements.firstWhere((a) => a.id == id);

void main() {
  group('AchievementProgress', () {
    test('derives continent, scoped and region counts from codes', () {
      final p = AchievementProgress.fromCountryCodes(
        ['fr', 'IT', 'ES', 'JP', 'FR'],
        tripCount: 4,
        heritageCount: 3,
        heritageByCategory: const {'natural': 1},
      );
      expect(p.countryCount, 4);
      expect(p.continentCount, 2);
      expect(p.current(_a('countries_5')), 4);
      expect(p.current(_a('continents_3')), 2);
      expect(p.current(_a('continent_europe_5')), 3);
      expect(p.current(_a('continent_asia_3')), 1);
      expect(p.current(_a('trips_5')), 4);
      expect(p.current(_a('passport_10')), 4);
      expect(p.current(_a('whs_5')), 3);
      expect(p.current(_a('whs_natural_1')), 1);
      expect(p.current(_a('whs_cultural_1')), 0);
      expect(p.remaining(_a('countries_5')), 1);
      expect(p.fraction(_a('countries_5')), closeTo(0.8, 1e-9));
    });

    test('region scope counts sub-region countries', () {
      final p = AchievementProgress.fromCountryCodes(['IT', 'GR', 'TH']);
      expect(
        p.current(_a('region_mediterranean')),
        greaterThanOrEqualTo(2),
      );
      expect(p.current(_a('region_southeast_asia')), 1);
    });
  });

  group('NextGoalEngine.rank', () {
    test('no data: every badge is a candidate at 0%, closest first', () {
      final goals = NextGoalEngine.rank(
        achievements: kAchievements,
        unlocked: const {},
        progress: AchievementProgress.empty,
      );
      expect(goals, isNotEmpty);
      expect(goals.every((g) => g.progress == 0), isTrue);
      expect(goals.first.remaining, 1);
      expect(goals.any((g) => g.kind == NextGoalKind.level), isFalse);
    });

    test('one away from a badge ranks that badge first', () {
      final p = AchievementProgress.fromCountryCodes(
        ['FR', 'IT', 'ES', 'PT'],
        tripCount: 4,
      );
      final goals = NextGoalEngine.rank(
        achievements: kAchievements,
        unlocked: const {'countries_1', 'countries_3', 'trips_1', 'trips_3'},
        progress: p,
      );
      // countries_5 (4/5) and trips_5 (4/5) both score 0.8 × 0.6.
      expect(goals.first.id, 'countries_5');
      expect(goals.first.remaining, 1);
      expect(goals.map((g) => g.id), isNot(contains('countries_1')));
    });

    test('level goal beats a far badge', () {
      final p = AchievementProgress.fromCountryCodes(['FR']);
      final goals = NextGoalEngine.rank(
        achievements: [_a('countries_50')],
        unlocked: const {},
        progress: p,
        level: const LevelGoalInput(
          nextLevel: 5,
          nextLevelLabel: 'Pathfinder',
          xpToNextLevel: 120,
          progressFraction: 0.76,
        ),
      );
      expect(goals.first.kind, NextGoalKind.level);
      expect(goals.first.id, 'level_5');
      expect(goals.first.remaining, 120);
      expect(goals.first.needsTravel, isFalse);
    });

    test('closestFirst (M343) ranks by progress alone', () {
      // The reachable-first case below, re-ranked: countries_5 at 80% now
      // beats whs_5 at 60% because needing a trip no longer weighs less.
      final p = AchievementProgress.fromCountryCodes(
        ['FR', 'IT', 'ES', 'PT'],
        heritageCount: 3,
      );
      final goals = NextGoalEngine.rank(
        achievements: [_a('countries_5'), _a('whs_5')],
        unlocked: const {},
        progress: p,
        ranking: NextGoalRanking.closestFirst,
      );
      expect(goals.map((g) => g.id), ['countries_5', 'whs_5']);
      expect(goals.first.score, closeTo(0.8, 1e-9));
    });

    test('reachableFirst is the default ranking', () {
      final p = AchievementProgress.fromCountryCodes(
        ['FR', 'IT', 'ES', 'PT'],
        heritageCount: 3,
      );
      final explicit = NextGoalEngine.rank(
        achievements: [_a('countries_5'), _a('whs_5')],
        unlocked: const {},
        progress: p,
        ranking: NextGoalRanking.reachableFirst,
      );
      final implicit = NextGoalEngine.rank(
        achievements: [_a('countries_5'), _a('whs_5')],
        unlocked: const {},
        progress: p,
      );
      expect(implicit.map((g) => g.id), explicit.map((g) => g.id));
      expect(implicit.first.id, 'whs_5');
    });

    test('a goal that needs travel loses to a reachable one', () {
      // countries_5 at 80% needs travel → 0.48; whs_5 at 60% does not → 0.6.
      final p = AchievementProgress.fromCountryCodes(
        ['FR', 'IT', 'ES', 'PT'],
        heritageCount: 3,
      );
      final goals = NextGoalEngine.rank(
        achievements: [_a('countries_5'), _a('whs_5')],
        unlocked: const {},
        progress: p,
      );
      expect(goals.map((g) => g.id), ['whs_5', 'countries_5']);
      expect(goals.last.needsTravel, isTrue);
    });

    test('ties break on the smallest remaining amount', () {
      // trips_10 and continent_europe_10 are both 5/10 (score 0.3, 5 left);
      // countries_10 is 6/10 so ranks first; the tie keeps catalogue order.
      final p = AchievementProgress.fromCountryCodes(
        ['FR', 'IT', 'ES', 'PT', 'DE', 'JP'],
        tripCount: 5,
      );
      final goals = NextGoalEngine.rank(
        achievements: [
          _a('continent_europe_10'),
          _a('trips_10'),
          _a('countries_10'),
        ],
        unlocked: const {},
        progress: p,
      );
      expect(goals.map((g) => g.id), [
        'countries_10',
        'continent_europe_10',
        'trips_10',
      ]);
    });

    test('impossible goals and max level are excluded', () {
      final goals = NextGoalEngine.rank(
        achievements: kAchievements,
        unlocked: const {},
        progress: AchievementProgress.empty,
        level: const LevelGoalInput(
          nextLevel: 9,
          nextLevelLabel: '',
          xpToNextLevel: 0,
          progressFraction: 1,
        ),
      );
      expect(goals.any((g) => g.kind == NextGoalKind.level), isFalse);
      for (final g in goals) {
        final c = AchievementProgress.ceiling(g.achievement!);
        if (c != null) expect(g.target, lessThanOrEqualTo(c));
      }
    });
  });
}
