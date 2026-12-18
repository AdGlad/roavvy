import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/commerce/commerce_flag.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/core/ux_v3_flags.dart';
import 'package:mobile_flutter/data/achievement_repository.dart';
import 'package:mobile_flutter/data/db/roavvy_database.dart';
import 'package:mobile_flutter/data/heritage_repository.dart';
import 'package:mobile_flutter/data/region_repository.dart';
import 'package:mobile_flutter/data/trip_repository.dart';
import 'package:mobile_flutter/data/visit_repository.dart';
import 'package:mobile_flutter/data/xp_repository.dart';
import 'package:mobile_flutter/features/journey/year_in_travel_screen.dart';
import 'package:mobile_flutter/features/merch/merch_cart_screen.dart';
import 'package:mobile_flutter/features/memory/memory_anniversary_photo.dart';
import 'package:mobile_flutter/features/scan/scan_screen.dart';
import 'package:mobile_flutter/features/scan/scan_session.dart';
import 'package:mobile_flutter/features/shell/main_shell.dart';

// M358: with ux_v3_first_run the shell owns the running scan and hosts it in
// its body — no modal route over the tabs.

class _RouteCounter extends NavigatorObserver {
  int pushes = 0;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      pushes++;
}

Future<ProviderContainer> _pump(
  WidgetTester tester, {
  required UxV3Flags flags,
  required _RouteCounter observer,
}) async {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(const MethodChannel('roavvy/photo_scan'), (
        call,
      ) async {
        // Denied: the scan can't start and must hand back cleanly.
        if (call.method == 'requestPermission') return 2;
        return null;
      });
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(600, 1100);
  addTearDown(tester.view.reset);
  final db = RoavvyDatabase(NativeDatabase.memory());
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        uxV3FlagsProvider.overrideWithValue(flags),
        commerceBuildProvider.overrideWithValue(false),
        commerceRemoteSwitchProvider.overrideWithValue(true),
        legacyMerchBuildProvider.overrideWithValue(false),
        merchCartCountProvider.overrideWithValue(0),
        roavvyDatabaseProvider.overrideWithValue(db),
        visitRepositoryProvider.overrideWithValue(VisitRepository(db)),
        achievementRepositoryProvider.overrideWithValue(
          AchievementRepository(db),
        ),
        tripRepositoryProvider.overrideWithValue(TripRepository(db)),
        regionRepositoryProvider.overrideWithValue(RegionRepository(db)),
        heritageRepositoryProvider.overrideWithValue(HeritageRepository(db)),
        xpRepositoryProvider.overrideWithValue(XpRepository(db)),
        polygonsProvider.overrideWithValue(const []),
        currentUidProvider.overrideWithValue(null),
        todaysMemoriesProvider.overrideWith(
          (ref) => Future<List<MemoryAnniversaryPhoto>>.value([]),
        ),
        recapWorldMapProvider.overrideWithValue(null),
      ],
      child: MaterialApp(
        navigatorObservers: [observer],
        home: const MainShell(openScanOnLoad: true),
      ),
    ),
  );
  await tester.pump();
  return ProviderScope.containerOf(tester.element(find.byType(MainShell)));
}

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('roavvy/photo_scan'),
          null,
        );
  });

  testWidgets('flag on: the scan is hosted by the shell, not a route', (
    tester,
  ) async {
    final observer = _RouteCounter();
    final c = await _pump(tester, flags: UxV3Flags.allOn, observer: observer);
    // Only the home route: the scan started without pushing one.
    expect(observer.pushes, 1);
    expect(c.read(scanSessionProvider).id, 1);

    // Denied: the hosted scan ends itself and offers Settings.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(c.read(scanSessionProvider).active, isFalse);
    expect(find.byType(ScanScreen), findsNothing);
    expect(observer.pushes, 1);
    expect(find.text('Open Settings'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('flag off: the scan is a route, as before', (tester) async {
    final observer = _RouteCounter();
    final c = await _pump(tester, flags: UxV3Flags.off, observer: observer);
    expect(c.read(scanSessionProvider).active, isFalse);
    expect(find.byType(ScanScreen), findsOneWidget);
    expect(observer.pushes, greaterThanOrEqualTo(2)); // home + scan
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(ScanScreen), findsNothing);
  });
}
