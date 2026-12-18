import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/env/app_env.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/features/journey/journey_flags.dart';
import 'package:mobile_flutter/features/journey/year_in_travel_providers.dart';
import 'package:mobile_flutter/features/journey/year_in_travel_screen.dart';
import 'package:mobile_flutter/features/journey/year_recap_flags.dart';
import 'package:mobile_flutter/features/journey/year_recap_launcher.dart';
import 'package:shared_models/shared_models.dart';

/// Records every pushed route's settings.
class _Observer extends NavigatorObserver {
  final pushed = <RouteSettings>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      pushed.add(route.settings);

  List<YearRecapRouteArgs> get recaps => [
    for (final s in pushed)
      if (s.name == kYearRecapRouteName) s.arguments! as YearRecapRouteArgs,
  ];
}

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

/// Pumps through the route push and the first slide. Not pumpAndSettle: the
/// recap player auto-advances (M347) and would play to the end and close.
Future<void> _open(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Widget _app({
  required Widget Function(BuildContext context) builder,
  required _Observer observer,
  bool phase3 = true,
}) => ProviderScope(
  overrides: [
    journeyFlagsProvider.overrideWithValue(
      JourneyFlags(phase1: true, phase2: true, phase3: phase3),
    ),
    yearRecapV2Provider.overrideWithValue(true),
    tripListProvider.overrideWith((ref) async => _trips),
    journeyTripUnitGapDaysProvider.overrideWithValue(3),
    yearInTravelGlobeProvider.overrideWithValue(null),
    yearInTravelClockProvider.overrideWithValue(() => DateTime(2026, 12, 17)),
  ],
  child: MaterialApp(
    navigatorObservers: [observer],
    home: Scaffold(body: Builder(builder: builder)),
  ),
);

void main() {
  group('year_recap_v2 flag', () {
    test('defaults: on in dev, off in prod', () {
      expect(kYearRecapV2Key, 'year_recap_v2');
      expect(yearRecapV2Default(AppEnv.dev), isTrue);
      expect(yearRecapV2Default(AppEnv.prod), isFalse);
    });

    test('falls back to the environment default without Remote Config', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(
        container.read(yearRecapV2Provider),
        yearRecapV2Default(AppEnv.current),
      );
    });
  });

  group('openYearRecap', () {
    test('source names are the stable analytics names', () {
      expect(YearRecapSource.values.map((s) => s.analyticsName), [
        'map_banner',
        'stats_card',
        'journey_node',
        'notification',
        'archive',
      ]);
    });

    for (final source in YearRecapSource.values) {
      testWidgets('${source.analyticsName} opens Year in Travel for 2026', (
        tester,
      ) async {
        final observer = _Observer();
        await tester.pumpWidget(
          _app(
            observer: observer,
            builder:
                (context) => TextButton(
                  onPressed: () => openYearRecap(context, 2026, source),
                  child: const Text('go'),
                ),
          ),
        );
        await tester.tap(find.text('go'));
        await _open(tester);

        final screen = tester.widget<YearInTravelScreen>(
          find.byType(YearInTravelScreen),
        );
        expect(screen.year, 2026);
        expect(observer.recaps, [
          YearRecapRouteArgs(year: 2026, source: source),
        ]);
      });
    }

    testWidgets('works with journey_v2_phase3 off', (tester) async {
      final observer = _Observer();
      await tester.pumpWidget(
        _app(
          observer: observer,
          phase3: false,
          builder:
              (context) => TextButton(
                onPressed:
                    () => openYearRecap(
                      context,
                      2026,
                      YearRecapSource.mapBanner,
                    ),
                child: const Text('go'),
              ),
        ),
      );
      await tester.tap(find.text('go'));
      await _open(tester);
      expect(find.byType(YearInTravelScreen), findsOneWidget);
    });

    testWidgets('the Journey node opens it through the launcher', (
      tester,
    ) async {
      final observer = _Observer();
      await tester.pumpWidget(
        _app(observer: observer, builder: (_) => const YearInTravelEntryCard()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('year_in_travel_entry')));
      await _open(tester);
      expect(observer.recaps, [
        const YearRecapRouteArgs(
          year: 2026,
          source: YearRecapSource.journeyNode,
        ),
      ]);
    });
  });

  group('openYearRecapFromLaunch', () {
    testWidgets('a notification cold start opens the recap', (tester) async {
      final observer = _Observer();
      late BuildContext ctx;
      await tester.pumpWidget(
        _app(
          observer: observer,
          builder: (context) {
            ctx = context;
            return const SizedBox();
          },
        ),
      );
      final opened = await openYearRecapFromLaunch(
        ctx,
        launchYear: () async => 2026,
      );
      await _open(tester);
      expect(opened, isTrue);
      expect(observer.recaps, [
        const YearRecapRouteArgs(
          year: 2026,
          source: YearRecapSource.notification,
        ),
      ]);
      expect(find.byType(YearInTravelScreen), findsOneWidget);
    });

    testWidgets('no launch payload opens nothing', (tester) async {
      final observer = _Observer();
      late BuildContext ctx;
      await tester.pumpWidget(
        _app(
          observer: observer,
          builder: (context) {
            ctx = context;
            return const SizedBox();
          },
        ),
      );
      final opened = await openYearRecapFromLaunch(
        ctx,
        launchYear: () async => null,
      );
      await tester.pumpAndSettle();
      expect(opened, isFalse);
      expect(observer.recaps, isEmpty);
    });
  });
}
