import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/journey/recap/recap_notifications.dart';
import 'package:mobile_flutter/features/journey/recap/recap_season.dart';
import 'package:shared_models/shared_models.dart';

TripRecord _trip(String id, String cc, DateTime start, [int nights = 3]) =>
    TripRecord(
      id: id,
      countryCode: cc,
      startedOn: start,
      endedOn: DateTime(start.year, start.month, start.day + nights),
      photoCount: 1,
      isManual: false,
    );

class _Call {
  _Call(this.soFar, this.year, this.at, this.title, this.body);
  final bool soFar;
  final int year;
  final DateTime? at;
  final String title;
  final String body;
}

void main() {
  final trips = [
    _trip('a', 'FR', DateTime(2023, 5, 1)),
    _trip('b', 'ES', DateTime(2025, 4, 1)),
    _trip('c', 'IT', DateTime(2026, 7, 1)),
  ];

  group('promotion window', () {
    test('1 December to 31 January only', () {
      expect(recapPromotionActive(DateTime(2026, 11, 30, 23)), isFalse);
      expect(recapPromotionActive(DateTime(2026, 12, 1)), isTrue);
      expect(recapPromotionActive(DateTime(2027, 1, 31, 23, 59)), isTrue);
      expect(recapPromotionActive(DateTime(2027, 2, 1)), isFalse);
      expect(recapSoFar(DateTime(2026, 12, 5)), isTrue);
      expect(recapSoFar(DateTime(2027, 1, 5)), isFalse);
    });

    test('Stats card year: last year in January, this year otherwise', () {
      expect(recapStatsYear(DateTime(2027, 1, 10)), 2026);
      expect(recapStatsYear(DateTime(2026, 12, 10)), 2026);
      expect(recapStatsYear(DateTime(2027, 2, 1)), 2027);
      expect(recapStatsYear(DateTime(2027, 6, 1)), 2027);
    });
  });

  group('archive', () {
    test('every past year with a trip plus the current year, newest first', () {
      expect(recapArchiveYears(trips, DateTime(2027, 3, 1)), [
        2027,
        2026,
        2025,
        2023,
      ]);
      expect(recapArchiveYears(const [], DateTime(2027, 3, 1)), [2027]);
    });

    test('undated trips do not add a year', () {
      final undated = TripRecord(
        id: 'x',
        countryCode: 'DE',
        startedOn: DateTime(1970),
        endedOn: DateTime(1970),
        photoCount: 0,
        isManual: true,
      );
      expect(recapArchiveYears([undated], DateTime(2026, 3, 1)), [2026]);
    });

    test('next-goal year is never a year already over', () {
      expect(recapNextGoalYear(2026, DateTime(2026, 12, 18)), 2027);
      expect(recapNextGoalYear(2026, DateTime(2027, 1, 5)), 2027);
      expect(recapNextGoalYear(2023, DateTime(2026, 6, 1)), 2026);
      expect(recapNextGoalYear(2025, DateTime(2026, 12, 1)), 2027);
    });
  });

  group('notification plan', () {
    test('so far: 1 December at 09:00 local', () {
      final plan = RecapNotificationPlan.of(DateTime(2026, 6, 1), trips);
      expect(plan.soFar!.at, DateTime(2026, 12, 1, 9));
      expect(plan.soFar!.at.isUtc, isFalse);
      expect(plan.soFar!.year, 2026);
      expect(plan.soFar!.title, 'Your 2026 in Travel… so far');
      expect(plan.updated, isNull);
    });

    test('no so-far once 1 December 09:00 has passed', () {
      expect(
        RecapNotificationPlan.of(DateTime(2026, 12, 1, 10), trips).soFar,
        isNull,
      );
    });

    test('1 January update only when December added a trip', () {
      final quiet = RecapNotificationPlan.of(DateTime(2026, 12, 20), trips);
      expect(quiet.updated, isNull);

      final dec = [...trips, _trip('d', 'PT', DateTime(2026, 12, 10))];
      final busy = RecapNotificationPlan.of(DateTime(2026, 12, 20), dec);
      expect(busy.updated!.at, DateTime(2027, 1, 1, 9));
      expect(busy.updated!.year, 2026);
      expect(busy.updated!.body, 'Updated with your December trips.');

      // Still planned early on 1 January, before it fires.
      expect(
        RecapNotificationPlan.of(DateTime(2027, 1, 1, 7), dec).updated,
        isNotNull,
      );
    });

    test('1 January update when December added a country', () {
      final plan = RecapNotificationPlan.of(
        DateTime(2026, 12, 20),
        trips,
        firstSeen: [DateTime(2026, 12, 3)],
      );
      expect(plan.updated, isNotNull);
    });

    test('nothing in February (promotions over); nothing without trips', () {
      final dec = [...trips, _trip('d', 'PT', DateTime(2026, 12, 10))];
      final feb = RecapNotificationPlan.of(DateTime(2027, 2, 2), dec);
      expect(feb.updated, isNull);
      // February only plans the next December.
      expect(feb.soFar!.at, DateTime(2027, 12, 1, 9));
      final none = RecapNotificationPlan.of(DateTime(2026, 6, 1), const []);
      expect(none.soFar, isNull);
      expect(none.updated, isNull);
    });
  });

  group('RecapNotificationScheduler', () {
    late List<_Call> calls;
    RecapNotificationScheduler scheduler(DateTime now, {bool? enabled}) =>
        RecapNotificationScheduler(
          sink:
              ({
                required bool soFar,
                required int year,
                required DateTime? at,
                String title = '',
                String body = '',
              }) async => calls.add(_Call(soFar, year, at, title, body)),
          notificationsEnabled: () async => enabled,
          now: () => now,
        );

    setUp(() => calls = []);

    test('schedules both slots at local time', () async {
      final dec = [...trips, _trip('d', 'PT', DateTime(2026, 12, 2))];
      await scheduler(DateTime(2026, 11, 20), enabled: true).refresh(dec);
      expect(calls.length, 2);
      expect(calls[0].soFar, isTrue);
      expect(calls[0].at, DateTime(2026, 12, 1, 9));
      // In November December has not added anything yet.
      expect(calls[1].soFar, isFalse);
      expect(calls[1].at, isNull);

      calls.clear();
      await scheduler(DateTime(2026, 12, 5), enabled: true).refresh(dec);
      expect(calls[0].at, isNull);
      expect(calls[1].at, DateTime(2027, 1, 1, 9));
      expect(calls[1].year, 2026);
    });

    test('notifications off: cancels both, schedules nothing', () async {
      final dec = [...trips, _trip('d', 'PT', DateTime(2026, 12, 2))];
      await scheduler(DateTime(2026, 12, 5), enabled: false).refresh(dec);
      expect(calls.length, 2);
      expect(calls.every((c) => c.at == null), isTrue);
    });

    test('unknown permission still plans (the OS decides)', () async {
      await scheduler(DateTime(2026, 6, 1)).refresh(trips);
      expect(calls.first.at, DateTime(2026, 12, 1, 9));
    });
  });
}
