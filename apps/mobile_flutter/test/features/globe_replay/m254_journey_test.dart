import 'package:flutter/scheduler.dart' show TickerProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_flutter/core/commerce/commerce_flag.dart';
import 'package:mobile_flutter/core/ux_v3_flags.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/globe_replay/journey_result.dart';
import 'package:mobile_flutter/features/globe_replay/live_scan_replay_controller.dart';
import 'package:mobile_flutter/features/globe_replay/replay_data_source.dart';
import 'package:mobile_flutter/features/globe_replay/travel_replay_controller.dart';
import 'package:mobile_flutter/features/globe_replay/travel_replay_engine.dart';
import 'package:mobile_flutter/features/scan/live_scan_replay_data_source.dart';

/// M254 — the scan and replay on the home globe: the result's words, the
/// live stats line, and skipping that never loses an arrival.
CountryDiscoveredEvent _leg(
  String from,
  String to,
  int day, {
  bool first = true,
}) => CountryDiscoveredEvent(
  fromCode: from,
  toCode: to,
  date: DateTime(2024, 1, day),
  isFirstVisit: first,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const TickerProvider vsync = TestVSync();

  group('the result panel says what happened', () {
    final eighteen = [for (var i = 0; i < 18; i++) 'C$i'];

    test('first scan: the actual count', () {
      final r = JourneyResult(
        kind: JourneyResultKind.firstScan,
        totalCodes: eighteen,
      );
      expect(r.headline, '18 countries in your camera roll');
      expect(r.hasMap, isTrue);
      expect(r.shirtCodes, eighteen);
    });

    test('a later scan leads with the change', () {
      final r = JourneyResult(
        kind: JourneyResultKind.newCountries,
        totalCodes: eighteen,
        newCodes: const ['JP', 'KR'],
      );
      expect(r.headline, '2 new countries found · 18 total');
      expect(r.shirtCodes, ['JP', 'KR']);
      expect(r.autoDismiss, isFalse);
    });

    test('unchanged: brief feedback that dismisses itself', () {
      final r = JourneyResult(
        kind: JourneyResultKind.unchanged,
        totalCodes: eighteen,
      );
      expect(r.headline, 'No new countries · 18 total');
      expect(r.autoDismiss, isTrue);
    });

    test(
      'zero, failure, limited access and stopping each say their own thing',
      () {
        const zero = JourneyResult(kind: JourneyResultKind.zero);
        expect(zero.headline, 'No travel photos found');
        expect(zero.detail, contains('location'));
        expect(zero.hasMap, isFalse);

        const failed = JourneyResult(
          kind: JourneyResultKind.failed,
          totalCodes: ['FR'],
          errorMessage: 'Something went wrong.',
        );
        expect(failed.headline, 'The scan stopped');
        expect(failed.hasMap, isFalse, reason: 'no share/shirt on a failure');

        final limited = JourneyResult(
          kind: JourneyResultKind.unchanged,
          totalCodes: eighteen,
          limitedAccess: true,
        );
        expect(limited.detail, contains('only see the photos you selected'));
        expect(
          limited.autoDismiss,
          isFalse,
          reason: 'it has a Settings action',
        );

        final stopped = JourneyResult(
          kind: JourneyResultKind.newCountries,
          totalCodes: eighteen,
          newCodes: const ['JP'],
          stoppedEarly: true,
        );
        expect(stopped.headline, '1 new country found · 18 total');
        expect(stopped.detail, contains('stopped the scan early'));
      },
    );

    test('a replay has its own ending', () {
      final r = JourneyResult(
        kind: JourneyResultKind.replay,
        totalCodes: eighteen,
      );
      expect(r.headline, '18 countries · your journey');
    });
  });

  group('the live stats line', () {
    test('counts while photos are processed', () {
      expect(
        scanStatsLine(
          const ScanProgressSnapshot(processed: 12400, countries: 12, trips: 1),
        ),
        '12,400 photos · 12 countries · 1 trip',
      );
    });

    test('says so when photos are done but the globe is still presenting', () {
      const s = ScanProgressSnapshot(
        processed: 900,
        countries: 18,
        trips: 31,
        photosDone: true,
      );
      expect(scanStatsLine(s), contains('All photos checked'));
      expect(scanStatsLine(s), contains('finishing your journey'));
      expect(scanStatsLine(s, presenting: false), isNot(contains('finishing')));
    });
  });

  group('skipping the scan presentation', () {
    test('the backlog is the arrivals still queued', () {
      final source =
          LiveScanReplayDataSource()
            ..addEvent(_leg('GB', 'FR', 1))
            ..addEvent(_leg('FR', 'ES', 2))
            ..addEvent(const ScanProgressUpdatedEvent(processedCount: 50));
      expect(source.queuedLegCount, 2);
    });

    test('lands every arrival at once — including those still to come', () {
      final source =
          LiveScanReplayDataSource()
            ..addEvent(_leg('GB', 'FR', 1))
            ..addEvent(_leg('FR', 'ES', 2));
      final ctrl = LiveScanReplayController(dataSource: source, vsync: vsync)
        ..start();
      ctrl.skipToEnd();
      expect(ctrl.skipped, isTrue);
      expect(ctrl.collectedCodes, containsAll(['GB', 'FR', 'ES']));
      expect(ctrl.phase, isNot(ReplayPhase.done), reason: 'scan not done');

      // The scan keeps going: later arrivals are taken in without animation.
      source.addEvent(_leg('ES', 'PT', 3));
      expect(ctrl.collectedCodes, contains('PT'));
      expect(ctrl.queuedLegCount, 0);

      source.markScanComplete();
      expect(ctrl.phase, ReplayPhase.done);
      expect(ctrl.completedLegs, hasLength(3));
      ctrl.dispose();
    });

    test('a long history skips without recursion', () {
      final source = LiveScanReplayDataSource();
      final codes = [for (var i = 0; i < 600; i++) 'C${i % 60}'];
      for (var i = 1; i < codes.length; i++) {
        source.addEvent(_leg(codes[i - 1], codes[i], 1 + i % 28, first: false));
      }
      source.markScanComplete();
      final ctrl = LiveScanReplayController(dataSource: source, vsync: vsync);
      ctrl.skipToEnd();
      expect(ctrl.phase, ReplayPhase.done);
      ctrl.dispose();
    });
  });

  group('skipping a replay', () {
    test('ends at once with every country collected', () {
      final script = TravelReplayScript(
        legs: [
          TravelLeg(fromCode: 'GB', toCode: 'FR', date: DateTime(2020)),
          TravelLeg(fromCode: 'FR', toCode: 'JP', date: DateTime(2021)),
        ],
        mode: TravelReplayMode.allTime,
        label: 'All time',
      );
      var completed = false;
      final ctrl = TravelReplayController(script: script, vsync: vsync);
      ctrl.onReplayComplete = () {
        completed = true;
      };
      ctrl.play();
      ctrl.skipToEnd();
      expect(ctrl.phase, ReplayPhase.done);
      expect(ctrl.collectedCodes, containsAll(['GB', 'FR', 'JP']));
      expect(completed, isTrue);
      ctrl.dispose();
    });
  });

  group('the result panel', () {
    Future<void> pump(
      WidgetTester tester, {
      required bool commerce,
      UxV3Flags flags = UxV3Flags.off,
      JourneyResultKind kind = JourneyResultKind.firstScan,
    }) => tester.pumpWidget(
      ProviderScope(
        overrides: [
          commerceEnabledProvider.overrideWithValue(commerce),
          uxV3FlagsProvider.overrideWithValue(flags),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: JourneyResultPanel(
              result: JourneyResult(kind: kind, totalCodes: const ['FR', 'JP']),
              onDismiss: () {},
              onHighlights: () {},
            ),
          ),
        ),
      ),
    );

    testWidgets('share first, then the shirt, then the highlights', (
      tester,
    ) async {
      await pump(tester, commerce: true);
      expect(find.text('2 countries in your camera roll'), findsOneWidget);
      expect(find.text('Share my travel map'), findsOneWidget);
      expect(find.text('Make my travel shirt'), findsOneWidget);
      expect(find.text('See highlights'), findsOneWidget);
      final share = tester.getTopLeft(find.byKey(const Key('journey-share')));
      final shirt = tester.getTopLeft(find.byKey(const Key('journey-shirt')));
      expect(share.dy, lessThan(shirt.dy), reason: 'share is the primary');
    });

    testWidgets('M367 ux_v3_structure: no shirt on a scan result', (
      tester,
    ) async {
      await pump(
        tester,
        commerce: true,
        flags: const UxV3Flags(structure: true),
      );
      expect(find.text('Share my travel map'), findsOneWidget);
      expect(find.byKey(const Key('journey-shirt')), findsNothing);
    });

    testWidgets('no shirt where tees are off', (tester) async {
      await pump(tester, commerce: false);
      expect(find.text('Share my travel map'), findsOneWidget);
      expect(find.byKey(const Key('journey-shirt')), findsNothing);
    });
  });
}
