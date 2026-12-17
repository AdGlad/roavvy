import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/analytics/app_analytics.dart';
import 'package:mobile_flutter/core/env/app_env.dart';
import 'package:mobile_flutter/features/journey/journey_flags.dart';
import 'package:mobile_flutter/features/world_leap/application/world_leap_analytics_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingLogger implements IAnalyticsLogger {
  final events = <(String, Map<String, Object>)>[];

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {
    events.add((name, parameters));
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('JourneyAnalytics', () {
    test('event names and anonymous parameters', () async {
      final log = _RecordingLogger();
      final a = JourneyAnalytics(log);
      await a.journeyOpen();
      await a.journeyNodeTap('trip');
      await a.journeyShare();
      await a.journeyNextTap('countries_10');
      await a.celebrationShown('moment');
      await a.celebrationSkipped('beat');
      expect(log.events.map((e) => e.$1), [
        'journey_open',
        'journey_node_tap',
        'journey_share',
        'journey_next_tap',
        'celebration_shown',
        'celebration_skipped',
      ]);
      expect(log.events.map((e) => e.$2), [
        isEmpty,
        {'type': 'trip'},
        isEmpty,
        {'goal': 'countries_10'},
        {'tier': 'moment'},
        {'tier': 'beat'},
      ]);
    });
  });

  group('AppAnalytics consent', () {
    test('consent defaults to false', () async {
      expect(await AnalyticsConsentStore().load(), isFalse);
      final analytics = AppAnalytics(analytics: () => null);
      await analytics.applyStoredConsent();
      expect(analytics.isEnabled, isFalse);
    });

    test('setConsent persists and enables; revoking disables', () async {
      final analytics = AppAnalytics(analytics: () => null);
      await analytics.setConsent(true);
      expect(analytics.isEnabled, isTrue);
      expect(await AnalyticsConsentStore().load(), isTrue);

      final next = AppAnalytics(analytics: () => null);
      await next.applyStoredConsent();
      expect(next.isEnabled, isTrue);

      await next.setConsent(false);
      expect(next.isEnabled, isFalse);
      expect(await AnalyticsConsentStore().load(), isFalse);
    });

    test('logEvent without Firebase never throws', () async {
      final analytics = AppAnalytics(analytics: () => null);
      await analytics.logEvent('journey_open', const {});
      await analytics.setConsent(true);
      await analytics.logEvent('journey_open', const <String, Object>{
        'type': 'trip',
      });
    });
  });

  group('journeyFlagsProvider', () {
    test('defaults: on in dev, off in prod', () {
      expect(journeyV2Phase1Default(AppEnv.dev), isTrue);
      expect(journeyV2Phase1Default(AppEnv.prod), isFalse);
    });

    test('falls back to the environment default without Remote Config', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(
        container.read(journeyFlagsProvider).phase1,
        journeyV2Phase1Default(AppEnv.current),
      );
    });
  });
}
