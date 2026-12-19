import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/features/journey/data/season_goal_store.dart';
import 'package:mobile_flutter/features/journey/seasons_providers.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

TripRecord _trip(String id, String country, DateTime start) => TripRecord(
  id: id,
  countryCode: country,
  startedOn: start,
  endedOn: start.add(const Duration(days: 2)),
  photoCount: 3,
  isManual: false,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('SeasonGoalStore', () {
    test('no goal by default; seasons shown by default', () async {
      final store = SeasonGoalStore();
      expect(await store.loadGoal(), isNull);
      expect(await store.seasonsHidden(), isFalse);
    });

    test('set, replace and clear goal', () async {
      final store = SeasonGoalStore();
      await store.setGoal(const SeasonGoal(year: 2027, targetNewCountries: 3));
      expect(
        await store.loadGoal(),
        const SeasonGoal(year: 2027, targetNewCountries: 3),
      );
      await store.setGoal(const SeasonGoal(year: 2027, targetNewCountries: 5));
      expect((await store.loadGoal())!.targetNewCountries, 5);
      await store.clearGoal();
      expect(await store.loadGoal(), isNull);
    });

    test('invalid stored target reads as no goal', () async {
      SharedPreferences.setMockInitialValues({
        SeasonGoalStore.kGoalYearKey: 2027,
        SeasonGoalStore.kGoalTargetKey: 0,
      });
      expect(await SeasonGoalStore().loadGoal(), isNull);
    });

    test('seasonsHidden toggles', () async {
      final store = SeasonGoalStore();
      await store.setSeasonsHidden(true);
      expect(await store.seasonsHidden(), isTrue);
      await store.setSeasonsHidden(false);
      expect(await store.seasonsHidden(), isFalse);
    });
  });

  group('providers', () {
    ProviderContainer container(List<TripRecord> trips) {
      final c = ProviderContainer(
        overrides: [
          tripListProvider.overrideWith((_) async => trips),
          seasonRegionVisitsProvider.overrideWith(
            (_) async => const <RegionVisit>[],
          ),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('travelSeasonsProvider computes from tripListProvider', () async {
      final y = DateTime.now().year;
      final c = container([
        _trip('a', 'FR', DateTime.utc(y - 2, 3, 1)),
        _trip('b', 'ES', DateTime.utc(y - 1, 3, 1)),
      ]);
      final s = await c.read(travelSeasonsProvider.future);
      expect(s.years.first.year, y - 2);
      expect(s.bestRun, 2);
    });

    test('goal progress is null without a goal, computed with one', () async {
      final y = DateTime.now().year;
      final c = container([_trip('a', 'FR', DateTime.utc(y - 1, 3, 1))]);
      expect(await c.read(seasonGoalProgressProvider.future), isNull);

      await c
          .read(seasonGoalStoreProvider)
          .setGoal(SeasonGoal(year: y - 1, targetNewCountries: 2));
      c.invalidate(seasonGoalProvider);
      final p = await c.read(seasonGoalProgressProvider.future);
      expect(p!.newCountries, 1);
      expect(p.isYearOver, isTrue);
      expect(SeasonsCopy.goalResult(p), 'You reached 1 of 2. Set a new goal?');
    });
  });
}
