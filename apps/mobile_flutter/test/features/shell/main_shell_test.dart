import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/app_tab.dart';
import 'package:mobile_flutter/core/commerce/commerce_flag.dart';
import 'package:mobile_flutter/core/notification_service.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/core/ux_v3_flags.dart';
import 'package:mobile_flutter/data/achievement_repository.dart';
import 'package:mobile_flutter/data/db/roavvy_database.dart';
import 'package:mobile_flutter/data/region_repository.dart';
import 'package:mobile_flutter/data/trip_repository.dart';
import 'package:mobile_flutter/data/visit_repository.dart';
import 'package:mobile_flutter/data/xp_repository.dart';
import 'package:mobile_flutter/features/badges/badges_providers.dart';
import 'package:mobile_flutter/features/badges/badges_screen.dart';
import 'package:mobile_flutter/features/journey/year_in_travel_screen.dart';
import 'package:mobile_flutter/features/journey/year_recap_flags.dart';
import 'package:mobile_flutter/features/journey/year_recap_launcher.dart';
import 'package:mobile_flutter/features/memory/memory_anniversary_photo.dart';
import 'package:mobile_flutter/features/merch/merch_cart_screen.dart';
import 'package:mobile_flutter/features/play/play_hub_screen.dart';
import 'package:mobile_flutter/features/shell/main_shell.dart';
import 'package:mobile_flutter/features/stats/stats_screen.dart';
import 'package:mobile_flutter/features/you/you_screen.dart';
import 'package:mobile_flutter/features/world_leap/presentation/screens/world_leap_lobby_screen.dart';

RoavvyDatabase _makeDb() => RoavvyDatabase(NativeDatabase.memory());

/// Pumps [MainShell] with provider overrides for all four screens.
///
/// [polygonsProvider] is overridden with [] so MapScreen never calls
/// [loadPolygons()]. All repositories use an in-memory DB.
Widget _pumpShell({
  bool commerce = false,
  bool legacy = false,
  AppTab initialTab = AppTab.map,
  bool? oneRecap,
  NavigatorObserver? observer,
  UxV3Flags? uxV3,
  bool? unseenBadges,
}) {
  final db = _makeDb();
  return ProviderScope(
    overrides: [
      commerceBuildProvider.overrideWithValue(commerce),
      commerceRemoteSwitchProvider.overrideWithValue(true),
      legacyMerchBuildProvider.overrideWithValue(legacy),
      // No Firestore in tests: the cart badge reads a fixed count.
      merchCartCountProvider.overrideWithValue(0),
      roavvyDatabaseProvider.overrideWithValue(db),
      visitRepositoryProvider.overrideWithValue(VisitRepository(db)),
      achievementRepositoryProvider.overrideWithValue(
        AchievementRepository(db),
      ),
      tripRepositoryProvider.overrideWithValue(TripRepository(db)),
      regionRepositoryProvider.overrideWithValue(RegionRepository(db)),
      xpRepositoryProvider.overrideWithValue(XpRepository(db)),
      polygonsProvider.overrideWithValue(const []),
      // No Firebase in tests — treat user as signed out
      currentUidProvider.overrideWithValue(null),
      // Prevent photo_manager platform channel calls in tests
      todaysMemoriesProvider.overrideWith(
        (ref) => Future<List<MemoryAnniversaryPhoto>>.value([]),
      ),
      if (oneRecap != null) yearRecapV2Provider.overrideWithValue(oneRecap),
      recapWorldMapProvider.overrideWithValue(null),
      // M365 changes the tabs behind ux_v3_structure: tests that do not
      // pass flags cover the legacy layout.
      uxV3FlagsProvider.overrideWithValue(uxV3 ?? UxV3Flags.off),
      if (unseenBadges != null)
        hasUnseenBadgesProvider.overrideWithValue(unseenBadges),
    ],
    child: MaterialApp(
      navigatorObservers: [if (observer != null) observer],
      home: MainShell(initialTab: initialTab),
    ),
  );
}

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  Future<void> pump(
    WidgetTester tester, {
    bool commerce = false,
    bool legacy = false,
    bool landscape = false,
    AppTab initialTab = AppTab.map,
    bool? oneRecap,
    NavigatorObserver? observer,
    UxV3Flags? uxV3,
    bool? unseenBadges,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize =
        landscape ? const Size(1100, 600) : const Size(600, 1100);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _pumpShell(
        commerce: commerce,
        legacy: legacy,
        initialTab: initialTab,
        oneRecap: oneRecap,
        observer: observer,
        uxV3: uxV3,
        unseenBadges: unseenBadges,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  int selectedBarIndex(WidgetTester tester) =>
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

  group('MainShell — commerce off (ADR-180)', () {
    testWidgets('phone: four tabs, no Shop', (tester) async {
      await pump(tester);
      final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(bar.destinations.length, 4);
      for (final label in ['Map', 'Journey', 'Stats', 'Play']) {
        expect(find.text(label), findsWidgets, reason: label);
      }
      expect(find.text('Shop'), findsNothing);
      expect(find.byIcon(Icons.storefront_outlined), findsNothing);
    });

    testWidgets('landscape rail: four tabs, no Shop', (tester) async {
      await pump(tester, landscape: true);
      final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.destinations.length, 4);
      expect(find.text('Shop'), findsNothing);
    });

    testWidgets('tab:shop lands on Map', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Stats').last);
      await tester.pump();
      expect(selectedBarIndex(tester), 2);

      NotificationService.instance.pendingTab.value = AppTab.shop;
      await tester.pump();
      expect(selectedBarIndex(tester), 0);
    });

    testWidgets('tab:stats and tab:play land on their tabs', (tester) async {
      await pump(tester);
      NotificationService.instance.pendingTab.value = AppTab.stats;
      await tester.pump();
      expect(selectedBarIndex(tester), 2);

      NotificationService.instance.pendingTab.value = AppTab.play;
      await tester.pump();
      expect(selectedBarIndex(tester), 3); // Play moves up when Shop is gone
    });

    testWidgets('initialTab Shop opens on Map', (tester) async {
      await pump(tester, initialTab: AppTab.shop);
      expect(selectedBarIndex(tester), 0);
    });
  });

  group('MainShell — commerce on', () {
    testWidgets('phone: five tabs; the commerce tab is "Tees" (M216)', (
      tester,
    ) async {
      await pump(tester, commerce: true);
      final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(bar.destinations.length, 5);
      expect(find.text('Shop'), findsNothing);
      expect(find.byIcon(Icons.checkroom_outlined), findsOneWidget);
    });

    testWidgets('phone: the V1 "Shop" tab only with ROAVVY_LEGACY_MERCH', (
      tester,
    ) async {
      await pump(tester, commerce: true, legacy: true);
      final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(bar.destinations.length, 5);
      expect(find.text('Shop'), findsOneWidget);
    });

    testWidgets('landscape rail: five tabs including Shop', (tester) async {
      await pump(tester, commerce: true, landscape: true);
      final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.destinations.length, 5);
    });

    testWidgets('tab:shop and tab:play land on their tabs', (tester) async {
      await pump(tester, commerce: true);
      NotificationService.instance.pendingTab.value = AppTab.shop;
      await tester.pump();
      expect(selectedBarIndex(tester), 3);

      NotificationService.instance.pendingTab.value = AppTab.play;
      await tester.pump();
      expect(selectedBarIndex(tester), 4);
    });
  });

  // M345 / ADR-198: the 1 January notification opens the recap from the
  // shell, whichever tab is showing.
  group('MainShell — Year in Travel notification (M345)', () {
    tearDown(
      () => NotificationService.instance.pendingYearInReviewYear.value = null,
    );

    testWidgets('year_recap_v2 on: opens the recap from the Stats tab', (
      tester,
    ) async {
      final observer = _Observer();
      await pump(
        tester,
        initialTab: AppTab.stats,
        oneRecap: true,
        observer: observer,
      );
      NotificationService.instance.pendingYearInReviewYear.value = 2026;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      final screen = tester.widget<YearInTravelScreen>(
        find.byType(YearInTravelScreen),
      );
      expect(screen.year, 2026);
      expect(observer.recaps, [
        const YearRecapRouteArgs(
          year: 2026,
          source: YearRecapSource.notification,
        ),
      ]);
      expect(NotificationService.instance.pendingYearInReviewYear.value, null);
    });

    testWidgets('year_recap_v2 off: the shell leaves it to the Map banner', (
      tester,
    ) async {
      final observer = _Observer();
      await pump(tester, oneRecap: false, observer: observer);
      NotificationService.instance.pendingYearInReviewYear.value = 2026;
      // The pushed route is not built: the old screen is out of scope here.
      expect(observer.recaps, isEmpty);
      expect(observer.pushed, hasLength(1));
      expect(
        (observer.pushed.single as MaterialPageRoute<void>)
            .builder(tester.element(find.byType(MainShell)))
            .runtimeType
            .toString(),
        'YearInReviewScreen',
      );
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('You tab (M365, ux_v3_structure)', () {
    const on = UxV3Flags(structure: true);

    List<String> labels(WidgetTester tester) => [
      for (final d
          in tester
              .widget<NavigationBar>(find.byType(NavigationBar))
              .destinations)
        (d as NavigationDestination).label,
    ];

    testWidgets('flag off: Map · Journey · Stats · Play, no You', (
      tester,
    ) async {
      await pump(tester);
      expect(labels(tester), ['Map', 'Journey', 'Stats', 'Play']);
      expect(find.byType(YouScreen), findsNothing);
    });

    testWidgets('flag off, commerce on: Tees between Stats and Play', (
      tester,
    ) async {
      await pump(tester, commerce: true);
      expect(labels(tester), ['Map', 'Journey', 'Stats', 'Tees', 'Play']);
    });

    testWidgets('flag on: Map · Journey · Play · You replaces Stats', (
      tester,
    ) async {
      await pump(tester, uxV3: on);
      expect(labels(tester), ['Map', 'Journey', 'Play', 'You']);
      expect(find.byType(YouScreen, skipOffstage: false), findsOneWidget);
      // Only You's embedded story: no separate Stats tab.
      expect(find.byType(StatsScreen, skipOffstage: false), findsOneWidget);
    });

    testWidgets('flag on, commerce on: Tees sits before You', (tester) async {
      await pump(tester, uxV3: on, commerce: true);
      expect(labels(tester), ['Map', 'Journey', 'Play', 'Tees', 'You']);
    });

    testWidgets('landscape rail shows You too', (tester) async {
      await pump(tester, uxV3: on, landscape: true);
      final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.destinations.length, 4);
      expect(find.text('You'), findsWidgets);
    });

    testWidgets('tab:stats deep link lands on You', (tester) async {
      await pump(tester, uxV3: on);
      NotificationService.instance.pendingTab.value = AppTab.stats;
      await tester.pump();
      expect(selectedBarIndex(tester), 3);

      NotificationService.instance.pendingTab.value = AppTab.play;
      await tester.pump();
      expect(selectedBarIndex(tester), 2);
    });

    testWidgets('initialTab Stats opens You; tab state kept on switch', (
      tester,
    ) async {
      await pump(tester, uxV3: on, initialTab: AppTab.stats);
      expect(selectedBarIndex(tester), 3);
      await tester.tap(find.text('Journey').last);
      await tester.pump();
      expect(selectedBarIndex(tester), 1);
      await tester.tap(find.text('You').last);
      await tester.pump();
      expect(selectedBarIndex(tester), 3);
      // IndexedStack keeps the You screen's state alive.
      expect(find.byType(YouScreen, skipOffstage: false), findsOneWidget);
    });

    testWidgets('badge deep link lands on You with Badges open', (
      tester,
    ) async {
      await pump(
        tester,
        uxV3: const UxV3Flags(structure: true, progress: true),
      );
      NotificationService.instance.pendingTab.value = AppTab.stats;
      NotificationService.instance.pendingBadgeId.value = 'countries_5';
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(BadgesScreen), findsOneWidget);
      // You is the tab under the pushed Badges screen.
      final bar = tester.widget<NavigationBar>(
        find.byType(NavigationBar, skipOffstage: false),
      );
      expect(bar.selectedIndex, 3);
      NotificationService.instance.pendingBadgeId.value = null;
    });

    bool dotVisible(WidgetTester tester) =>
        tester
            .widget<Badge>(find.byKey(const Key('you-tab-dot')))
            .isLabelVisible;

    testWidgets('red dot on You while a badge is unseen', (tester) async {
      await pump(tester, uxV3: on, unseenBadges: true);
      expect(dotVisible(tester), isTrue);
    });

    testWidgets('no dot when every badge has been seen', (tester) async {
      await pump(tester, uxV3: on, unseenBadges: false);
      expect(dotVisible(tester), isFalse);
    });
  });

  group('Play tab (M360)', () {
    testWidgets('ux_v3_habit off: Play opens World Leap as before', (
      tester,
    ) async {
      await pump(tester, initialTab: AppTab.play, uxV3: UxV3Flags.off);
      expect(find.byType(WorldLeapLobbyScreen), findsOneWidget);
      expect(find.byType(PlayHubScreen), findsNothing);
    });

    testWidgets('ux_v3_habit on: Play opens the hub', (tester) async {
      await pump(
        tester,
        initialTab: AppTab.play,
        uxV3: const UxV3Flags(habit: true),
      );
      expect(find.byType(PlayHubScreen), findsOneWidget);
      expect(find.byType(WorldLeapLobbyScreen), findsNothing);
    });
  });
}

class _Observer extends NavigatorObserver {
  final pushed = <Route<dynamic>>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null) pushed.add(route);
  }

  List<YearRecapRouteArgs> get recaps => [
    for (final r in pushed)
      if (r.settings.name == kYearRecapRouteName)
        r.settings.arguments! as YearRecapRouteArgs,
  ];
}
