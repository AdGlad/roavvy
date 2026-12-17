import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/celebration/rewards_seen_store.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

PersonalRecord _longest(num nights) => PersonalRecord(
  id: PersonalRecordIds.longestTrip,
  value: nights,
  setAt: DateTime.utc(2026, 3),
);

SurpriseUnlock _badge(String id) =>
    SurpriseUnlock(badgeId: id, unlockedAt: DateTime.utc(2026, 3), tripIds: []);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'first run seeds everything as celebrated and returns nothing',
    () async {
      final store = RewardsSeenStore();
      final diff = await store.takeNew(
        records: {PersonalRecordIds.longestTrip: _longest(10)},
        surprises: {
          SurpriseBadgeIds.islandHopper: _badge(SurpriseBadgeIds.islandHopper),
        },
      );
      expect(diff.isEmpty, isTrue);

      // Same rewards again: still nothing.
      final again = await store.takeNew(
        records: {PersonalRecordIds.longestTrip: _longest(10)},
        surprises: {
          SurpriseBadgeIds.islandHopper: _badge(SurpriseBadgeIds.islandHopper),
        },
      );
      expect(again.isEmpty, isTrue);
    },
  );

  test('after seeding, a beaten record and a new badge are new once', () async {
    final store = RewardsSeenStore();
    await store.takeNew(
      records: {PersonalRecordIds.longestTrip: _longest(10)},
      surprises: const {},
    );
    final current = {PersonalRecordIds.longestTrip: _longest(14)};
    final badges = {
      SurpriseBadgeIds.newYearAbroad: _badge(SurpriseBadgeIds.newYearAbroad),
    };
    final diff = await store.takeNew(records: current, surprises: badges);
    expect(diff.newRecords.single.value, 14);
    expect(diff.newSurprises.single.badgeId, SurpriseBadgeIds.newYearAbroad);

    final again = await store.takeNew(records: current, surprises: badges);
    expect(again.isEmpty, isTrue);
  });

  test('a tie or a worse value is adopted silently', () async {
    final store = RewardsSeenStore();
    await store.takeNew(
      records: {PersonalRecordIds.longestTrip: _longest(10)},
      surprises: const {},
    );
    final worse = await store.takeNew(
      records: {PersonalRecordIds.longestTrip: _longest(7)},
      surprises: const {},
    );
    expect(worse.isEmpty, isTrue);
  });

  test('XP keys are once per record value and once per badge', () {
    expect(recordXpKey(_longest(14)), 'record:record_longest_trip:14');
    expect(
      surpriseXpKey('surprise_island_hopper'),
      'surprise:surprise_island_hopper',
    );
  });
}
