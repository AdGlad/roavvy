import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/badges/badges_model.dart';
import 'package:mobile_flutter/features/journey/model/journey_model.dart';
import 'package:shared_models/shared_models.dart';

TripRecord _trip(String id, String cc, DateTime start) => TripRecord(
  id: id,
  countryCode: cc,
  startedOn: start,
  endedOn: start.add(const Duration(days: 3)),
  photoCount: 5,
  isManual: false,
);

void main() {
  final progress = AchievementProgress.fromCountryCodes([
    'FR',
    'DE',
    'ES',
    'IT',
  ], tripCount: 4);

  group('BadgesModel.build', () {
    test('every achievement is on the screen: shelf or locked', () {
      final m = BadgesModel.build(
        unlockedAt: {
          'countries_1': DateTime.utc(2024, 1, 1),
          'countries_3': DateTime.utc(2024, 6, 1),
        },
        progress: progress,
      );
      final ids = {
        for (final b in [...m.shelf, ...m.locked]) b.id,
      };
      expect(ids, {for (final a in kAchievements) a.id});
      expect(m.shelf.length + m.locked.length, kAchievements.length);
    });

    test('shelf is newest first; header counts every earned badge', () {
      final m = BadgesModel.build(
        unlockedAt: {
          'countries_1': DateTime.utc(2024, 1, 1),
          'countries_3': DateTime.utc(2024, 6, 1),
        },
        progress: progress,
        records: {
          PersonalRecordIds.longestTrip: PersonalRecord(
            id: PersonalRecordIds.longestTrip,
            value: 12,
            setAt: DateTime.utc(2023, 1, 1),
            tripIds: const ['t1'],
          ),
        },
        surprises: {
          SurpriseBadgeIds.islandHopper: SurpriseUnlock(
            badgeId: SurpriseBadgeIds.islandHopper,
            unlockedAt: DateTime.utc(2025, 2, 1),
            tripIds: const ['t2'],
          ),
        },
      );
      expect(m.shelf.map((b) => b.id), ['countries_3', 'countries_1']);
      expect(m.earnedCount, 4);
      expect(m.newest!.id, SurpriseBadgeIds.islandHopper);
      expect(m.records.single.description, '12 nights');
      expect(m.hiddenSurprisesLeft, kSurpriseBadges.length - 1);
    });

    test('monthly quest badges show among the surprises (M360)', () {
      final id = SurpriseBadgeIds.questMonth(2026, 12);
      final m = BadgesModel.build(
        unlockedAt: const {},
        progress: progress,
        surprises: SurpriseBadgeEngine.questMonthUnlocks({
          '2026-12': DateTime.utc(2026, 12, 20),
        }),
      );
      final entry = m.surprises.single;
      expect(entry.id, id);
      expect(entry.kind, BadgeKind.surprise);
      expect(entry.title, 'December Quester');
      expect(entry.description, contains('10 days in December 2026'));
      // It is not one of the hidden trip surprises.
      expect(m.hiddenSurprisesLeft, kSurpriseBadges.length);
      expect(surpriseBadgeFor(id)!.title, 'December Quester');
    });

    test('locked achievements carry progress and how to earn', () {
      final m = BadgesModel.build(unlockedAt: const {}, progress: progress);
      final five = m.byId('countries_5')!;
      expect(five.earned, isFalse);
      expect(five.current, 4);
      expect(five.remaining, 1);
      expect(howToEarn(five), contains('4 of 5 so far'));
      expect(m.nextUp().first.id, 'countries_5');
    });

    test('next badge in the series', () {
      final m = BadgesModel.build(
        unlockedAt: {'countries_1': DateTime.utc(2024)},
        progress: progress,
      );
      expect(m.nextInSeries(m.byId('countries_1')!)!.id, 'countries_3');
      expect(badgeSeries('continent_europe_3'), 'continent_europe');
      expect(badgeSeries('continents_all'), 'continents');
      expect(m.nextInSeries(m.byId('countries_195')!), isNull);
    });

    test('a beaten record has a new seen key', () {
      PersonalRecord r(num v) => PersonalRecord(
        id: PersonalRecordIds.longestTrip,
        value: v,
        setAt: DateTime.utc(2024),
      );
      final a = BadgesModel.build(
        unlockedAt: const {},
        progress: progress,
        records: {r(10).id: r(10)},
      );
      final b = BadgesModel.build(
        unlockedAt: const {},
        progress: progress,
        records: {r(14).id: r(14)},
      );
      expect(a.earnedSeenKeys, isNot(b.earnedSeenKeys));
    });
  });

  test('anchorTripIdFor finds the trip below a milestone', () {
    final t1 = _trip('t1', 'FR', DateTime.utc(2024, 5, 1));
    final t2 = _trip('t2', 'DE', DateTime.utc(2024, 6, 1));
    final a = kAchievements.firstWhere((a) => a.id == 'countries_1');
    final items = <JourneyItem>[
      JourneyTrip(trip: t2, isFirstVisit: true, runningUniqueCount: 2),
      JourneyMilestone(achievement: a),
      JourneyTrip(trip: t1, isFirstVisit: true, runningUniqueCount: 1),
    ];
    expect(anchorTripIdFor(items, 'countries_1'), 't1');
    expect(anchorTripIdFor(items, 'countries_3'), isNull);
  });
}
