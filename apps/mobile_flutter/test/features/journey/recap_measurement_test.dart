import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/analytics/app_analytics.dart';
import 'package:mobile_flutter/core/experiments/experiment_service.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/features/journey/journey_flags.dart';
import 'package:mobile_flutter/features/journey/recap/recap_analytics.dart';
import 'package:mobile_flutter/features/journey/recap/recap_player.dart';
import 'package:mobile_flutter/features/journey/recap/recap_script.dart';
import 'package:mobile_flutter/features/journey/year_in_travel_providers.dart';
import 'package:mobile_flutter/features/journey/year_in_travel_screen.dart';
import 'package:mobile_flutter/features/journey/year_recap_flags.dart';
import 'package:mobile_flutter/features/journey/year_recap_launcher.dart';
import 'package:mobile_flutter/features/world_leap/application/world_leap_analytics_service.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingLogger implements IAnalyticsLogger {
  final events = <(String, Map<String, Object>)>[];

  List<String> get names => [for (final e in events) e.$1];

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {
    events.add((name, parameters));
  }
}

class _MockFirebaseAnalytics extends Mock implements FirebaseAnalytics {}

const _s = Duration(seconds: 5);

/// Allowed parameter keys per event: the whole payload contract.
const _allowedKeys = {
  kEventRecapOpen: {'source', 'year_offset', 'so_far'},
  kEventRecapSlideView: {'index', 'kind', 'ms_viewed', 'skipped'},
  kEventRecapComplete: <String>{},
  kEventRecapShare: {'kind', 'persona'},
  kEventRecapGuess: {'delta'},
};

final _trips = [
  TripRecord(
    id: 'b',
    countryCode: 'ES',
    startedOn: DateTime(2026, 4, 1),
    endedOn: DateTime(2026, 4, 10),
    photoCount: 3,
    isManual: false,
  ),
];

List<Override> _overrides(_RecordingLogger log) => [
  journeyFlagsProvider.overrideWithValue(
    const JourneyFlags(phase1: true, phase2: true, phase3: true),
  ),
  yearRecapV2Provider.overrideWithValue(true),
  tripListProvider.overrideWith((ref) async => _trips),
  journeyTripUnitGapDaysProvider.overrideWithValue(3),
  recapWorldMapProvider.overrideWithValue(null),
  yearInTravelClockProvider.overrideWithValue(() => DateTime(2026, 12, 17)),
  recapAnalyticsProvider.overrideWithValue(RecapAnalytics(log)),
];

Future<void> _pumps(WidgetTester tester, [int n = 10]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('RecapAnalytics payloads', () {
    test('event names, enum/bucket params only, no PII', () async {
      final log = _RecordingLogger();
      final a = RecapAnalytics(log);
      await a.recapOpen(
        source: YearRecapSource.mapBanner,
        yearOffset: 1,
        soFar: false,
      );
      await a.slideView(
        index: 2,
        kind: RecapSlideKind.map,
        viewed: const Duration(milliseconds: 6400),
        skipped: true,
      );
      await a.recapComplete();
      await a.recapShare(kind: 'map', persona: TravellerPersona.deepDiver);
      await a.recapGuess(RecapGuessDelta.under);

      expect(log.names, [
        'recap_open',
        'recap_slide_view',
        'recap_complete',
        'recap_share',
        'recap_guess',
      ]);
      expect(log.events.map((e) => e.$2), [
        {'source': 'map_banner', 'year_offset': 1, 'so_far': 'false'},
        {'index': 2, 'kind': 'map', 'ms_viewed': '6_10s', 'skipped': 'true'},
        isEmpty,
        {'kind': 'map', 'persona': 'deep_diver'},
        {'delta': 'under'},
      ]);
      for (final (name, params) in log.events) {
        expect(_allowedKeys[name]!.containsAll(params.keys), isTrue);
        for (final v in params.values) {
          // Only strings and small numbers survive AppAnalytics anyway.
          expect(v is String || v is int, isTrue);
          if (v is int) expect(v, inInclusiveRange(0, 20));
          if (v is String) {
            expect(v, isNot(matches(RegExp(r'^[A-Z]{2}$')))); // no ISO codes
          }
        }
      }
    });

    test('numbers are clamped so they cannot carry counts', () async {
      final log = _RecordingLogger();
      final a = RecapAnalytics(log);
      await a.recapOpen(
        source: YearRecapSource.archive,
        yearOffset: 57,
        soFar: false,
      );
      await a.slideView(
        index: 99,
        kind: RecapSlideKind.intro,
        viewed: Duration.zero,
        skipped: false,
      );
      expect(log.events[0].$2['year_offset'], RecapAnalytics.kMaxYearOffset);
      expect(log.events[1].$2['index'], RecapAnalytics.kMaxIndex);
    });

    test('view buckets', () {
      String b(int ms) => recapViewBucket(Duration(milliseconds: ms));
      expect(b(0), 'lt_1s');
      expect(b(999), 'lt_1s');
      expect(b(1000), '1_3s');
      expect(b(4000), '3_6s');
      expect(b(6000), '6_10s');
      expect(b(10000), '10s_plus');
      expect(b(600000), '10s_plus');
    });

    test('guess delta buckets', () {
      expect(RecapGuessDelta.of(guess: 5, actual: 5), RecapGuessDelta.exact);
      expect(RecapGuessDelta.of(guess: 3, actual: 5), RecapGuessDelta.under);
      expect(RecapGuessDelta.of(guess: 9, actual: 5), RecapGuessDelta.over);
    });
  });

  group('consent', () {
    late _MockFirebaseAnalytics fa;

    setUp(() {
      fa = _MockFirebaseAnalytics();
      when(
        () => fa.setAnalyticsCollectionEnabled(any()),
      ).thenAnswer((_) async {});
      when(
        () => fa.logEvent(
          name: any(named: 'name'),
          parameters: any(named: 'parameters'),
        ),
      ).thenAnswer((_) async {});
    });

    test('recap events are off until consent, then sent', () async {
      final app = AppAnalytics(analytics: () => fa);
      await app.applyStoredConsent();
      final a = RecapAnalytics(app);
      await a.recapComplete();
      await a.recapGuess(RecapGuessDelta.exact);
      verifyNever(
        () => fa.logEvent(
          name: any(named: 'name'),
          parameters: any(named: 'parameters'),
        ),
      );

      await app.setConsent(true);
      await a.recapComplete();
      verify(
        () => fa.logEvent(
          name: 'recap_complete',
          parameters: any(named: 'parameters'),
        ),
      ).called(1);
    });

    test('the provider uses the consent-gated app logger', () {
      final c = ProviderContainer(
        overrides: [
          appAnalyticsProvider.overrideWithValue(
            AppAnalytics(analytics: () => fa),
          ),
        ],
      );
      addTearDown(c.dispose);
      expect(c.read(recapAnalyticsProvider), isA<RecapAnalytics>());
    });
  });

  group('recap experiments', () {
    test('unassigned: guess on, slide timing unchanged', () {
      const a = ExperimentAssignments();
      expect(a.recapGuess, RecapGuessVariant.on);
      expect(a.recapSlideMs, RecapSlideMsVariant.control);
      expect(a.recapSlideMs.slideMs, isNull);
      expect(kExperimentRemoteConfigDefaults[kExpRecapGuessKey], 'on');
      expect(kExperimentRemoteConfigDefaults[kExpRecapSlideMsKey], 'control');

      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(c.read(recapGuessEnabledProvider), isTrue);
      expect(c.read(recapTimingProvider), const RecapTiming());
    });

    test('parses assignments; unknown values fall back', () {
      final a =
          ExperimentService(
            getString:
                (k) =>
                    {
                      kExpRecapGuessKey: 'OFF ',
                      kExpRecapSlideMsKey: '6000',
                    }[k] ??
                    '',
          ).read();
      expect(a.recapGuess, RecapGuessVariant.off);
      expect(a.recapSlideMs, RecapSlideMsVariant.ms6000);
      expect(a.userProperties[kExpRecapGuessKey], 'off');
      expect(a.userProperties[kExpRecapSlideMsKey], '6000');

      final b = ExperimentAssignments.fromValues(
        recapGuess: 'maybe',
        recapSlideMs: '5000',
      );
      expect(b.recapGuess, RecapGuessVariant.on);
      expect(b.recapSlideMs, RecapSlideMsVariant.control);
    });

    for (final (variant, ms) in [
      (RecapSlideMsVariant.ms4000, 4000),
      (RecapSlideMsVariant.ms6000, 6000),
    ]) {
      test('slide timing variant ${variant.value} feeds the timing', () {
        final c = ProviderContainer(
          overrides: [
            experimentAssignmentsProvider.overrideWithValue(
              ExperimentAssignments(recapSlideMs: variant),
            ),
          ],
        );
        addTearDown(c.dispose);
        final t = c.read(recapTimingProvider);
        expect(t.slideMs, ms);
        expect(t.durationOf(RecapSlideKind.map).inMilliseconds, ms + 2000);
      });
    }

    test('guess off is exposed for M349', () {
      final c = ProviderContainer(
        overrides: [
          experimentAssignmentsProvider.overrideWithValue(
            const ExperimentAssignments(recapGuess: RecapGuessVariant.off),
          ),
        ],
      );
      addTearDown(c.dispose);
      expect(c.read(recapGuessEnabledProvider), isFalse);
    });
  });

  group('RecapPlayer measurement hooks', () {
    Widget host(
      List<RecapSlide> slides,
      List<(int, Duration, bool)> views,
      List<int> completes, {
      List<RecapSlideHandle>? handles,
    }) => MaterialApp(
      home: Scaffold(
        body: RecapPlayer(
          slides: slides,
          title: 'Test',
          onClose: () {},
          onSlideViewed: (i, d, skipped) => views.add((i, d, skipped)),
          onComplete: () => completes.add(1),
          slideBuilder: (context, i, handle) {
            handles?.add(handle);
            return Text('slide $i');
          },
        ),
      ),
    );

    testWidgets('auto-advance views are not skips; complete fires once', (
      tester,
    ) async {
      final views = <(int, Duration, bool)>[];
      final completes = <int>[];
      await tester.pumpWidget(
        host(
          const [
            RecapSlide(kind: RecapSlideKind.intro, duration: _s),
            RecapSlide(kind: RecapSlideKind.map, duration: _s),
          ],
          views,
          completes,
        ),
      );
      await tester.pump(const Duration(milliseconds: 5100));
      expect(views.map((v) => (v.$1, v.$3)), [(0, false)]);
      expect(completes, [1]); // reached the last slide
      // The last slide waits for Done (M348): its view ends when the user
      // leaves, and a finished slide is not a skip.
      await tester.pump(const Duration(milliseconds: 5100));
      expect(views.map((v) => (v.$1, v.$3)), [(0, false)]);
      await tester.tap(find.text('Done'));
      await tester.pump();
      expect(views.map((v) => (v.$1, v.$3)), [(0, false), (1, false)]);
      expect(completes, [1]);
    });

    testWidgets('tapping Next early is a skip; going back is not', (
      tester,
    ) async {
      final views = <(int, Duration, bool)>[];
      final completes = <int>[];
      await tester.pumpWidget(
        host(
          const [
            RecapSlide(kind: RecapSlideKind.intro, duration: _s),
            RecapSlide(kind: RecapSlideKind.records, duration: _s),
            RecapSlide(kind: RecapSlideKind.map, duration: _s),
          ],
          views,
          completes,
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byKey(const Key('yit_next')));
      await tester.pump(const Duration(milliseconds: 400));
      final state = tester.state<RecapPlayerState>(find.byType(RecapPlayer));
      state.back();
      await tester.pump(const Duration(milliseconds: 100));
      expect(views.map((v) => (v.$1, v.$3)), [(0, true), (1, false)]);
      expect(completes, isEmpty);
    });

    testWidgets('interactive slide: answered is not a skip, Skip is', (
      tester,
    ) async {
      final views = <(int, Duration, bool)>[];
      final handles = <RecapSlideHandle>[];
      const slides = [
        RecapSlide(
          kind: RecapSlideKind.guess,
          duration: _s,
          waitsForInput: true,
        ),
        RecapSlide(
          kind: RecapSlideKind.guess,
          duration: _s,
          waitsForInput: true,
        ),
        RecapSlide(kind: RecapSlideKind.map, duration: _s),
      ];
      await tester.pumpWidget(host(slides, views, [], handles: handles));
      handles.last.complete();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Skip'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(views.map((v) => (v.$1, v.$3)), [(0, false), (1, true)]);
    });

    testWidgets('closing early reports the open slide as skipped', (
      tester,
    ) async {
      final views = <(int, Duration, bool)>[];
      await tester.pumpWidget(
        host(
          const [
            RecapSlide(kind: RecapSlideKind.intro, duration: _s),
            RecapSlide(kind: RecapSlideKind.map, duration: _s),
          ],
          views,
          [],
        ),
      );
      await tester.tap(find.byKey(const Key('yit_close')));
      await tester.pump();
      await tester.pumpWidget(const SizedBox()); // dispose: no double report
      expect(views.map((v) => (v.$1, v.$3)), [(0, true)]);
    });
  });

  group('wiring', () {
    testWidgets('the launcher emits recap_open with its source', (
      tester,
    ) async {
      for (final source in YearRecapSource.values) {
        final log = _RecordingLogger();
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: _overrides(log),
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder:
                      (context) => TextButton(
                        onPressed: () => openYearRecap(context, 2025, source),
                        child: const Text('go'),
                      ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('go'));
        await _pumps(tester, 3);
        expect(log.events.first.$1, 'recap_open');
        expect(log.events.first.$2, {
          'source': source.analyticsName,
          'year_offset': 1,
          'so_far': 'false',
        });
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('the current year is so_far', (tester) async {
      final log = _RecordingLogger();
      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(log),
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder:
                    (context) => TextButton(
                      onPressed:
                          () => openYearRecap(
                            context,
                            2026,
                            YearRecapSource.journeyNode,
                          ),
                      child: const Text('go'),
                    ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('go'));
      await _pumps(tester, 3);
      expect(log.events.first.$2, {
        'source': 'journey_node',
        'year_offset': 0,
        'so_far': 'true',
      });
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the screen logs slide views and shares', (tester) async {
      final log = _RecordingLogger();
      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(log),
          child: MaterialApp(
            home: YearInTravelScreen(
              year: 2026,
              export: (_, _) async => ['a.png'],
              send: (_, _, _) async {},
            ),
          ),
        ),
      );
      await _pumps(tester);
      await tester.tap(find.byKey(const Key('yit_share')));
      await _pumps(tester, 2);
      await tester.tap(find.byKey(const Key('yit_share_all')));
      await _pumps(tester, 2);
      await tester.tap(find.byKey(const Key('yit_next')));
      await _pumps(tester, 2);

      final shares = [
        for (final e in log.events)
          if (e.$1 == 'recap_share') e.$2,
      ];
      expect(shares.length, 2);
      expect(shares.first['kind'], 'intro');
      expect(shares.last['kind'], 'all');
      for (final s in shares) {
        expect(
          TravellerPersona.values.map((p) => p.id),
          contains(s['persona']),
        );
      }
      final view = log.events.firstWhere((e) => e.$1 == 'recap_slide_view');
      expect(view.$2['index'], 0);
      expect(view.$2['kind'], 'intro');
      await tester.pumpWidget(const SizedBox());
    });
  });
}
