import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/analytics/app_analytics.dart';
import 'package:mobile_flutter/core/analytics/trip_cycle.dart';
import 'package:mobile_flutter/core/experiments/experiment_service.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockFirebaseAnalytics extends Mock implements FirebaseAnalytics {}

class _Clock {
  _Clock(this.now);
  DateTime now;
  void advance(Duration d) => now = now.add(d);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('TripCycleTracker transitions', () {
    late _Clock clock;
    late TripCycleTracker tracker;

    setUp(() {
      clock = _Clock(DateTime(2026, 1, 1, 9));
      tracker = TripCycleTracker(clock: () => clock.now);
    });

    test('first open is new; current after the new window', () async {
      expect((await tracker.recordOpen()).state, TripCycleState.newUser);
      clock.advance(const Duration(days: 6));
      expect((await tracker.recordOpen()).state, TripCycleState.newUser);
      clock.advance(const Duration(days: 2));
      expect((await tracker.recordOpen()).state, TripCycleState.current);
    });

    test(
      'back after >30 days is dormant until a scan finds something',
      () async {
        await tracker.recordOpen();
        clock.advance(const Duration(days: 10));
        await tracker.recordOpen();
        clock.advance(const Duration(days: 31));
        expect(
          (await tracker.recordOpen()).state,
          TripCycleState.dormantBetweenTrips,
        );
        // A scan with nothing new keeps them dormant.
        expect(
          await tracker.recordScan(foundNew: false),
          TripCycleState.dormantBetweenTrips,
        );
        clock.advance(const Duration(hours: 2));
        expect(
          await tracker.recordScan(foundNew: true),
          TripCycleState.reactivatedAfterTrip,
        );
        // Reactivated lasts 30 days, then current.
        clock.advance(const Duration(days: 29));
        expect(
          (await tracker.recordOpen()).state,
          TripCycleState.reactivatedAfterTrip,
        );
        clock.advance(const Duration(days: 2));
        expect((await tracker.recordOpen()).state, TripCycleState.current);
      },
    );

    test('dormant expires after 30 days of regular use', () async {
      await tracker.recordOpen();
      clock.advance(const Duration(days: 40));
      expect(
        (await tracker.recordOpen()).state,
        TripCycleState.dormantBetweenTrips,
      );
      clock.advance(const Duration(days: 20));
      await tracker.recordOpen();
      clock.advance(const Duration(days: 11));
      expect((await tracker.recordOpen()).state, TripCycleState.current);
    });

    test(
      'new finds >30 days after the last ones reactivate a regular user',
      () async {
        await tracker.recordOpen();
        clock.advance(const Duration(days: 8));
        expect(
          await tracker.recordScan(foundNew: true),
          TripCycleState.current,
        );
        for (var i = 0; i < 4; i++) {
          clock.advance(const Duration(days: 10));
          await tracker.recordOpen();
        }
        expect(
          await tracker.recordScan(foundNew: true),
          TripCycleState.reactivatedAfterTrip,
        );
      },
    );

    test('app_return_after_scan: once per scan, 1 h to 7 days later', () async {
      await tracker.recordOpen();
      await tracker.recordScan(foundNew: true);
      clock.advance(const Duration(minutes: 20));
      expect((await tracker.recordOpen()).returnDays, isNull);
      clock.advance(const Duration(days: 2));
      expect((await tracker.recordOpen()).returnDays, 2);
      clock.advance(const Duration(hours: 3));
      expect((await tracker.recordOpen()).returnDays, isNull);

      await tracker.recordScan(foundNew: false);
      clock.advance(const Duration(days: 8));
      expect((await tracker.recordOpen()).returnDays, isNull);
    });

    test('an existing user is seeded from AppOpenTracker, not new', () async {
      final last = clock.now.subtract(const Duration(days: 45));
      SharedPreferences.setMockInitialValues({
        TripCycleTracker.kLegacyLastOpenSeconds:
            last.millisecondsSinceEpoch ~/ 1000,
      });
      expect(
        (await tracker.recordOpen()).state,
        TripCycleState.dormantBetweenTrips,
      );
      final recent = TripCycleTracker(
        clock: () => clock.now.add(const Duration(days: 1)),
      );
      expect(
        (await recent.recordOpen()).state,
        TripCycleState.dormantBetweenTrips,
      );
    });

    test('pure state function priorities', () {
      final now = DateTime(2026, 6, 1);
      expect(
        tripCycleStateAt(const TripCycleSnapshot(), now),
        TripCycleState.newUser,
      );
      expect(
        tripCycleStateAt(
          TripCycleSnapshot(
            firstOpen: DateTime(2025),
            reactivatedAt: now.subtract(const Duration(days: 1)),
            lapsedReturnAt: now.subtract(const Duration(days: 1)),
          ),
          now,
        ),
        TripCycleState.reactivatedAfterTrip,
      );
    });
  });

  group('JourneyExperimentTelemetry', () {
    late _MockFirebaseAnalytics fa;
    late AppAnalytics analytics;
    late _Clock clock;
    late JourneyExperimentTelemetry telemetry;
    bool? notifications;

    setUp(() {
      fa = _MockFirebaseAnalytics();
      when(
        () => fa.setAnalyticsCollectionEnabled(any()),
      ).thenAnswer((_) async {});
      when(
        () => fa.setUserProperty(
          name: any(named: 'name'),
          value: any(named: 'value'),
        ),
      ).thenAnswer((_) async {});
      when(
        () => fa.logEvent(
          name: any(named: 'name'),
          parameters: any(named: 'parameters'),
        ),
      ).thenAnswer((_) async {});
      analytics = AppAnalytics(analytics: () => fa);
      clock = _Clock(DateTime(2026, 1, 1, 9));
      notifications = true;
      telemetry = JourneyExperimentTelemetry(
        analytics: analytics,
        tracker: TripCycleTracker(clock: () => clock.now),
        assignments:
            () => const ExperimentAssignments(
              nextGoalRanking: NextGoalRanking.closestFirst,
            ),
        notificationsEnabled: () async => notifications,
      );
    });

    test('consent off: nothing is sent', () async {
      await analytics.applyStoredConsent();
      await telemetry.onAppOpen();
      await telemetry.onScanCompleted(foundNew: true);
      clock.advance(const Duration(days: 1));
      notifications = false;
      await telemetry.onAppOpen();
      verifyNever(
        () => fa.setUserProperty(
          name: any(named: 'name'),
          value: any(named: 'value'),
        ),
      );
      verifyNever(
        () => fa.logEvent(
          name: any(named: 'name'),
          parameters: any(named: 'parameters'),
        ),
      );
    });

    test('consent on: properties and events', () async {
      await analytics.setConsent(true);
      await telemetry.onAppOpen();
      verify(
        () => fa.setUserProperty(name: 'trip_cycle_state', value: 'new'),
      ).called(1);
      verify(
        () => fa.setUserProperty(
          name: 'exp_next_goal_ranking',
          value: 'closest_first',
        ),
      ).called(1);
      verify(
        () => fa.setUserProperty(
          name: 'exp_celebration_tiers',
          value: 'beats_and_moments',
        ),
      ).called(1);
      verify(
        () => fa.setUserProperty(name: 'exp_quokka', value: 'on'),
      ).called(1);
      verify(
        () => fa.setUserProperty(name: 'notif_enabled', value: 'on'),
      ).called(1);

      await telemetry.onScanCompleted(foundNew: true);
      verify(
        () => fa.logEvent(name: 'scan_completed', parameters: {'found_new': 1}),
      ).called(1);

      clock.advance(const Duration(days: 3));
      notifications = false;
      await telemetry.onAppOpen();
      verify(
        () =>
            fa.logEvent(name: 'app_return_after_scan', parameters: {'days': 3}),
      ).called(1);
      verify(
        () => fa.logEvent(
          name: 'notification_opt_out',
          parameters: <String, Object>{},
        ),
      ).called(1);
    });

    test('granting consent sets the properties at once', () async {
      await telemetry.onAppOpen(); // consent off: recorded locally only
      await analytics.setConsent(true);
      await telemetry.onConsentGranted();
      verify(
        () => fa.setUserProperty(name: 'trip_cycle_state', value: 'new'),
      ).called(1);
    });
  });
}
