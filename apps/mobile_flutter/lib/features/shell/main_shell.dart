import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/analytics/trip_cycle.dart';
import '../../core/app_tab.dart';
import '../../core/globe_overlay.dart';
import '../../core/notification_service.dart';
import '../../core/providers.dart';
import '../../core/remote_config_service.dart';
import '../../core/ux_v3_flags.dart';
import '../challenge/daily_challenge_screen.dart';
import '../challenge/daily_challenge_service.dart';
import '../challenge/streak_reminder.dart';
import '../globe_replay/globe_replay_widget.dart';
import '../memory/app_open_tracker.dart';
import '../notifications/notification_policy_providers.dart';
// ignore: unused_import — kept for Journal tab reinstatement
import '../journal/journal_screen.dart';
import '../journal/trip_detail_screen.dart';
import '../journey/journey_reveal.dart';
import '../journey/recap/recap_notifications.dart';
import '../journey/year_recap_flags.dart';
import '../journey/year_recap_launcher.dart';
import '../map/country_profile_screen.dart';
import '../map/map_screen.dart';
import '../commerce_entry/commerce_entry.dart';
import '../commerce_entry/wear_it_next_open.dart';
import '../scan/scan_screen.dart';
import '../scan/scan_session.dart';
import '../stats/stats_screen.dart';
import '../travel_timeline/travel_timeline_screen.dart';
import '../play/play_hub_screen.dart';
import '../world_leap/presentation/screens/world_leap_lobby_screen.dart';
import '../xp/level_up_celebrator.dart';
import '../../core/commerce/commerce_flag.dart';

/// Bottom navigation shell with tabs: Map · Journey · Stats · Shop · Play.
///
/// Tabs are addressed by name ([AppTab]), never by index (ADR-052, ADR-180).
/// Shop is shown only when commerce is on ([commerceEnabledProvider]); with it
/// off the shell has four tabs and a request for Shop lands on Map.
///
/// Journal tab is retained in code (JournalScreen import + commented stack entry)
/// for possible reinstatement.
///
/// Scan is no longer a nav tab. It is accessible via the Scan button on the
/// Map screen (top-right floating button) and from Map empty states.
///
/// Uses [IndexedStack] to keep all screens alive, preserving scroll position
/// and map state on tab switch. After a scan completes, [ScanScreen] calls
/// [_goToMap] to return to Map (index 0).
///
/// [initialTab] sets the selected tab on first render (default Map).
/// [openScanOnLoad] — when true, the scan modal is pushed automatically after
/// the first frame. Used by [_OnboardingGate] when the user tapped "Scan my
/// photos" during onboarding (Scan is no longer a nav tab — ADR-052).
class MainShell extends ConsumerStatefulWidget {
  const MainShell({
    super.key,
    this.initialTab = AppTab.map,
    this.openScanOnLoad = false,
  });

  final AppTab initialTab;
  final bool openScanOnLoad;

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

String _todayLocal() => DateFormat('yyyy-MM-dd').format(DateTime.now());

class _MainShellState extends ConsumerState<MainShell> {
  late AppTab _selected;
  late String _lastKnownDate;
  late AppLifecycleListener _lifecycleListener;
  Timer? _midnightTimer;
  StreamSubscription<void>? _rcUpdateSub;

  @override
  void initState() {
    super.initState();
    _selected = widget.initialTab;
    _lastKnownDate = _todayLocal();
    _lifecycleListener = AppLifecycleListener(onResume: _onAppResume);
    _scheduleMidnightRefresh();
    // M366: route every scheduler through the notification policy
    // (ux_v3_structure). Before the post-frame schedulers below.
    syncNotificationPolicy(ref.read);
    _rcUpdateSub = RemoteConfigService.onUpdate.stream.listen((_) {
      if (mounted) {
        ref.invalidate(commerceRemoteSwitchProvider);
        ref.invalidate(purchasingEnabledProvider);
        ref.invalidate(purchasingEnabledForTemplateProvider);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.openScanOnLoad)
        _goToScan(autoStart: true, forceFullScan: true);
      _handleLaunchNotification();
      _onPendingYearRecap();
      // M351: the 1 Dec / 1 Jan Year in Travel notifications (year_recap_v2).
      unawaited(refreshRecapNotifications(ref.read));
      // New tee designs without an app update (M243).
      CommerceEntry.keepDesignsFresh(ref);
      // Schedule the full anniversary batch on every app open so notifications
      // keep firing even if the app is never opened again (M118).
      ref
          .read(memoryPulseServiceProvider)
          .scheduleAnniversaryNotifications(DateTime.now());
      // Pre-generate today's daily challenge so the document exists in
      // Firestore before the user opens the screen (avoids cold-start spinner).
      try {
        const DailyChallengeService().prefetch();
      } catch (_) {
        // Swallow — prefetch is a background optimisation and may fail if
        // Firebase is not yet initialised (e.g. in widget tests).
      }
      // M355 B2: the challenge owns its streak reminder.
      unawaited(ref.read(streakReminderProvider).sync());
    });
    NotificationService.instance.pendingTab.addListener(_onPendingTab);
    NotificationService.instance.pendingScan.addListener(_onPendingScan);
    NotificationService.instance.pendingOrderId.addListener(_onPendingOrder);
    NotificationService.instance.pendingDailyChallenge.addListener(
      _onPendingDailyChallenge,
    );
    NotificationService.instance.pendingMemoryTripId.addListener(
      _onPendingMemoryTripId,
    );
    NotificationService.instance.pendingMemoryCountryCode.addListener(
      _onPendingMemoryCountryCode,
    );
    NotificationService.instance.pendingYearInReviewYear.addListener(
      _onPendingYearRecap,
    );
    // M343: trip-cycle state, experiment properties, return-after-scan.
    // Before AppOpenTracker.recordNow(): the first M343 open reads its
    // previous value to seed existing users.
    unawaited(ref.read(journeyExperimentTelemetryProvider).onAppOpen());
    AppOpenTracker.recordNow();
  }

  @override
  void dispose() {
    _midnightTimer?.cancel();
    _rcUpdateSub?.cancel();
    _lifecycleListener.dispose();
    NotificationService.instance.pendingTab.removeListener(_onPendingTab);
    NotificationService.instance.pendingScan.removeListener(_onPendingScan);
    NotificationService.instance.pendingOrderId.removeListener(
      _onPendingOrder,
    );
    NotificationService.instance.pendingDailyChallenge.removeListener(
      _onPendingDailyChallenge,
    );
    NotificationService.instance.pendingMemoryTripId.removeListener(
      _onPendingMemoryTripId,
    );
    NotificationService.instance.pendingMemoryCountryCode.removeListener(
      _onPendingMemoryCountryCode,
    );
    NotificationService.instance.pendingYearInReviewYear.removeListener(
      _onPendingYearRecap,
    );
    super.dispose();
  }

  /// Schedules a one-shot timer that fires just after the next UTC midnight,
  /// invalidating the daily challenge providers so the new day's challenge
  /// loads without requiring the user to restart or background the app.
  void _scheduleMidnightRefresh() {
    _midnightTimer?.cancel();
    final now = DateTime.now();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    // Add a 2-second buffer so Firestore has a moment to write the new doc.
    final delay = nextMidnight.difference(now) + const Duration(seconds: 2);
    _midnightTimer = Timer(delay, _onDayRollover);
  }

  /// Called when the app returns to the foreground. If the UTC date has rolled
  /// over since the last foreground session, invalidate providers and
  /// reschedule the midnight timer for the new day.
  void _onAppResume() {
    final today = _todayLocal();
    if (today != _lastKnownDate) {
      _onDayRollover();
      // Pre-generate the new day's challenge document.
      const DailyChallengeService().prefetch();
    }
    // Always reschedule — the timer may have been paused while backgrounded.
    _scheduleMidnightRefresh();
    syncNotificationPolicy(ref.read);
    unawaited(ref.read(streakReminderProvider).sync());
    CommerceEntry.keepDesignsFresh(ref, resumed: true);
    unawaited(refreshRecapNotifications(ref.read));
    unawaited(ref.read(journeyExperimentTelemetryProvider).onAppOpen());
    // Re-fetch Remote Config so the purchase killswitch propagates within ~60 s.
    unawaited(
      RemoteConfigService.refresh().then((_) {
        if (mounted) {
          ref.invalidate(commerceRemoteSwitchProvider);
          ref.invalidate(purchasingEnabledProvider);
          ref.invalidate(purchasingEnabledForTemplateProvider);
        }
      }),
    );
  }

  /// Invalidates daily challenge providers so they re-fetch with today's date.
  void _onDayRollover() {
    if (!mounted) return;
    _lastKnownDate = _todayLocal();
    // Both providers are autoDispose — invalidating forces them to re-fetch
    // with the new local date if the challenge screen happens to be open.
    ref.invalidate(dailyChallengeProvider);
  }

  /// Handles the cold-start case: app launched by tapping a notification.
  Future<void> _handleLaunchNotification() async {
    // M366 deep links (scan, badge, order) go to their pending listeners.
    if (await NotificationService.instance.routeLaunchDeepLink()) return;
    final tab = await NotificationService.instance.getLaunchTab();
    if (tab != null && mounted) setState(() => _selected = tab);

    if (mounted &&
        await NotificationService.instance.getLaunchOpensDailyChallenge()) {
      _openDailyChallenge();
      return;
    }

    // M345: the 1 January notification opens the recap on whichever tab the
    // user lands (year_recap_v2). With the flag off the Map banner keeps it.
    if (mounted && ref.read(yearRecapV2Provider)) {
      final opened = await openYearRecapFromLaunch(
        context,
        launchYear: NotificationService.instance.getLaunchYearInReviewYear,
      );
      if (opened) return;
    }
    if (!mounted) return;

    final countryCode =
        await NotificationService.instance.getLaunchMemoryCountryCode();
    if (countryCode != null && mounted) {
      _navigateToCountry(countryCode);
      return;
    }

    final tripId = await NotificationService.instance.getLaunchMemoryTripId();
    if (tripId != null && mounted) {
      _navigateToTrip(tripId);
    }
  }

  /// Handles foreground / background notification taps for tabs.
  void _onPendingTab() {
    final tab = NotificationService.instance.pendingTab.value;
    if (tab != null && mounted) {
      setState(() => _selected = tab);
      NotificationService.instance.pendingTab.value = null;
    }
  }

  /// M366 scan nudge tapped: start a scan.
  void _onPendingScan() {
    if (!NotificationService.instance.pendingScan.value || !mounted) return;
    NotificationService.instance.pendingScan.value = false;
    _goToScan(autoStart: true);
  }

  /// M366 order update tapped: open the orders (commerce only).
  void _onPendingOrder() {
    if (NotificationService.instance.pendingOrderId.value == null || !mounted) {
      return;
    }
    NotificationService.instance.pendingOrderId.value = null;
    if (ref.read(commerceEnabledProvider)) {
      unawaited(CommerceEntry.openOrders(context));
    }
  }

  /// Streak reminder tapped: open the Daily Challenge (M355 B2).
  void _onPendingDailyChallenge() {
    if (!NotificationService.instance.pendingDailyChallenge.value || !mounted) {
      return;
    }
    NotificationService.instance.pendingDailyChallenge.value = false;
    _openDailyChallenge();
  }

  Future<void> _openDailyChallenge() async {
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const DailyChallengeScreen()),
    );
    if (mounted) ref.invalidate(challengeAggregateProvider);
  }

  /// Handles foreground / background notification taps for memory pulses (legacy).
  void _onPendingMemoryTripId() {
    final tripId = NotificationService.instance.pendingMemoryTripId.value;
    if (tripId != null && mounted) {
      _navigateToTrip(tripId);
      NotificationService.instance.pendingMemoryTripId.value = null;
    }
  }

  /// Handles foreground / background memory pulse taps with country code (M118).
  void _onPendingMemoryCountryCode() {
    final code = NotificationService.instance.pendingMemoryCountryCode.value;
    if (code != null && mounted) {
      _navigateToCountry(code);
      NotificationService.instance.pendingMemoryCountryCode.value = null;
    }
  }

  /// Handles foreground / background Year in Travel notification taps
  /// (M345, year_recap_v2). With the flag off the Map banner handles them.
  void _onPendingYearRecap() {
    final year = NotificationService.instance.pendingYearInReviewYear.value;
    if (year == null || !mounted || !ref.read(yearRecapV2Provider)) return;
    NotificationService.instance.pendingYearInReviewYear.value = null;
    unawaited(openYearRecap(context, year, YearRecapSource.notification));
  }

  Future<void> _navigateToTrip(String tripId) async {
    final trip = await ref.read(tripRepositoryProvider).loadById(tripId);
    if (trip != null && mounted) {
      Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => TripDetailScreen(trip: trip)));
    }
  }

  /// Navigates to the country profile screen for [isoCode]. Switches to the
  /// Map tab first so the screen sits above the correct context.
  void _navigateToCountry(String isoCode) {
    setState(() => _selected = AppTab.map);
    final visits = ref.read(effectiveVisitsProvider).valueOrNull ?? [];
    final visit = visits.where((v) => v.countryCode == isoCode).firstOrNull;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CountryProfileScreen(isoCode: isoCode, visit: visit),
      ),
    );
  }

  void _goToMap() => setState(() => _selected = AppTab.map);

  /// Starts a scan.
  ///
  /// When [autoStart] is true (called from the MapScreen action bar), the
  /// screen switches to the Map tab first, then pushes [ScanScreen] with
  /// [autoStart:true] so it runs invisibly as a headless scan orchestrator.
  /// The animation is shown via the [GlobeReplayWidget] overlay in [build].
  ///
  /// When [autoStart] is false (called from Journal empty state / prompt gate),
  /// the legacy full-screen [ScanScreen] UI is pushed.
  void _goToScan({bool autoStart = false, bool forceFullScan = false}) {
    // ignore: avoid_print
    print('[roavvy-scan] go-to-scan autoStart=$autoStart full=$forceFullScan');
    // M358 (ux_v3_first_run): the shell owns the running scan and hosts it
    // in its body, so the tabs stay usable and the scan survives switches.
    // A scan already running just reopens.
    if (autoStart && ref.read(uxV3FlagsProvider).firstRun) {
      setState(() => _selected = AppTab.map);
      final session = ref.read(scanSessionProvider.notifier);
      if (!session.start(forceFullScan: forceFullScan)) session.expand();
      return;
    }
    if (autoStart) {
      setState(() => _selected = AppTab.map); // ensure Map tab is visible
      Navigator.of(context).push(
        PageRouteBuilder<void>(
          opaque: false,
          pageBuilder:
              (_, __, ___) => ScanScreen(
                onScanComplete: _goToMap,
                autoStart: true,
                initialForceFullScan: forceFullScan,
              ),
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
        ),
      );
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ScanScreen(onScanComplete: _goToMap),
          fullscreenDialog: true,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // M332: a post-scan reveal opens Journey (Journey consumes the request).
    ref.listen(journeyRevealProvider, (_, next) {
      if (next != null && _selected != AppTab.journey) {
        setState(() => _selected = AppTab.journey);
      }
    });
    // M358: a finished scan shows its result straight away when the
    // traveller is on Map; elsewhere the pill says "See result".
    ref.listen(scanSessionProvider, (prev, next) {
      if (next.resultReady &&
          prev?.resultReady != true &&
          next.collapsed &&
          _selected == AppTab.map) {
        ref.read(scanSessionProvider.notifier).expand();
      }
    });
    final scanSession = ref.watch(scanSessionProvider);
    final scanCollapsed = scanSession.active && scanSession.collapsed;
    final overlay = ref.watch(globeOverlayProvider);
    final commerce = ref.watch(commerceEnabledProvider);
    // No cart reads at all when commerce is off (ADR-180).
    final cartCount = commerce ? ref.watch(merchCartCountProvider) : 0;
    // M216: without the legacy flows the commerce tab is "Tees" (Signature
    // tees + cart); the V1 "Shop" hub only comes back with ROAVVY_LEGACY_MERCH.
    final legacy = ref.watch(legacyMerchEnabledProvider);
    final shopLabel = legacy ? 'Shop' : 'Tees';
    final shopIcon =
        legacy ? Icons.storefront_outlined : Icons.checkroom_outlined;
    final shopIconSelected = legacy ? Icons.storefront : Icons.checkroom;
    final tabs = AppTab.visible(commerce: commerce);
    // A tab that is not shown (Shop with commerce off) resolves to Map.
    final selected = AppTab.resolve(_selected, commerce: commerce);
    final selectedIndex = tabs.indexOf(selected);
    void onSelect(int i) {
      // M358: leaving the full scan view collapses it to the pill.
      if (scanSession.active && !scanSession.collapsed) {
        ref.read(scanSessionProvider.notifier).collapse();
      }
      setState(() => _selected = tabs[i]);
    }

    // M358: reopening the scan shows it over the Map globe.
    void expandScan() {
      setState(() => _selected = AppTab.map);
      ref.read(scanSessionProvider.notifier).expand();
    }

    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;

    final body = Stack(
      children: [
        // M362: level-up after any XP award (share, quests), flag-gated.
        const LevelUpCelebrationHost(),
        IndexedStack(
          index: selectedIndex,
          // IndexedStack keeps every tab mounted (see class doc), so any
          // AnimationController/Ticker in an inactive tab (e.g. the Map
          // tab's globe auto-rotation) would otherwise keep ticking and
          // repainting at full frame rate forever, even while a completely
          // different tab is showing — a real, continuous CPU/battery cost.
          // TickerMode(enabled: false) is Flutter's built-in mechanism for
          // exactly this: every Ticker created via TickerProviderStateMixin
          // automatically mutes itself under a disabled TickerMode ancestor
          // and resumes unchanged when re-enabled, with no changes needed
          // inside the tab screens themselves.
          children: [
            for (final tab in tabs)
              TickerMode(
                enabled: tab == selected,
                child: switch (tab) {
                  AppTab.map => MapScreen(
                    onNavigateToScan:
                        () => _goToScan(autoStart: true, forceFullScan: true),
                    onNavigateToScanFull:
                        () => _goToScan(autoStart: true, forceFullScan: true),
                    onNavigateToScanPartial:
                        () => _goToScan(autoStart: true, forceFullScan: false),
                  ),
                  // Journal — kept for possible reinstatement:
                  // AppTab.journal => JournalScreen(onNavigateToScan: () => _goToScan(autoStart: true, forceFullScan: true)),
                  AppTab.journey => TravelTimelineScreen(
                    onNavigateToScan:
                        () => _goToScan(autoStart: true, forceFullScan: true),
                    onNavigateToStats:
                        () => setState(() => _selected = AppTab.stats),
                  ),
                  AppTab.stats => const StatsScreen(),
                  AppTab.shop => CommerceEntry.shopTab(),
                  // M360 (ux_v3_habit): Play opens the hub.
                  AppTab.play =>
                    ref.watch(uxV3FlagsProvider).habit
                        ? PlayHubScreen(
                          onNavigateToScan:
                              () => _goToScan(
                                autoStart: true,
                                forceFullScan: true,
                              ),
                        )
                        : const WorldLeapLobbyScreen(),
                },
              ),
          ],
        ),
        // M134: Globe animation overlay — shown in-place so replay and scan
        // animations appear on the main-screen globe without route transitions.
        if (overlay.isActive)
          Positioned.fill(
            // M358: while the scan is collapsed to its pill the overlay stays
            // mounted and ticking (its finale hands back the result) but is
            // invisible and lets taps through to the tabs.
            child: IgnorePointer(
              ignoring: scanCollapsed,
              child: Opacity(
                opacity: scanCollapsed ? 0 : 1,
                child: GlobeReplayWidget(
                  embedded: true,
                  script: overlay.replayScript,
                  dataSource: overlay.scanSource,
                  initialCollectedCodes: overlay.initialCollectedCodes,
                  // M254: a replay ends on its own finale and result panel
                  // (closed with onClose); a scan hands back to the scan.
                  onScanComplete:
                      overlay.isReplayMode ? null : overlay.onScanComplete,
                  onClose: () {
                    if (overlay.isScanMode) overlay.onScanComplete?.call();
                    ref.read(globeOverlayProvider.notifier).hide();
                  },
                ),
              ),
            ),
          ),
        // M367: a scan's "Wear it" offer, on the next app open.
        const WearItNextOpen(),
        // M358: the running scan, owned by the shell (ux_v3_first_run).
        if (scanSession.active)
          Positioned.fill(
            child: ScanScreen(
              key: ValueKey('hosted-scan-${scanSession.id}'),
              autoStart: true,
              initialForceFullScan: scanSession.forceFullScan,
              onScanComplete: _goToMap,
              onHostedClose: () => ref.read(scanSessionProvider.notifier).end(),
              onOpenJourney: () => setState(() => _selected = AppTab.journey),
              pillOnTap: expandScan,
            ),
          ),
        // M254: the scan's controls (Skip, Stop, mute) and its result panel
        // are drawn by the scan's own route above this overlay, where they
        // can take taps.
      ],
    );

    if (isLandscape) {
      // Landscape: NavigationRail on the left, content fills the rest.
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
              indicatorColor: Theme.of(context).colorScheme.primaryContainer,
              selectedIndex: selectedIndex,
              onDestinationSelected: onSelect,
              labelType: NavigationRailLabelType.all,
              destinations: [
                const NavigationRailDestination(
                  icon: Icon(Icons.map_outlined),
                  selectedIcon: Icon(Icons.map),
                  label: Text('Map'),
                ),
                // Journal — kept for possible reinstatement:
                // const NavigationRailDestination(
                //   icon: Icon(Icons.list_alt_outlined),
                //   selectedIcon: Icon(Icons.list_alt),
                //   label: Text('Journal'),
                // ),
                const NavigationRailDestination(
                  icon: Icon(Icons.route_outlined),
                  selectedIcon: Icon(Icons.route),
                  label: Text('Journey'),
                ),
                const NavigationRailDestination(
                  icon: Icon(Icons.leaderboard_outlined),
                  selectedIcon: Icon(Icons.leaderboard),
                  label: Text('Stats'),
                ),
                if (commerce)
                  NavigationRailDestination(
                    icon: _CartBadgeIcon(icon: shopIcon, cartCount: cartCount),
                    selectedIcon: _CartBadgeIcon(
                      icon: shopIconSelected,
                      cartCount: cartCount,
                    ),
                    label: Text(shopLabel),
                  ),
                const NavigationRailDestination(
                  icon: Icon(Icons.sports_esports_outlined),
                  selectedIcon: Icon(Icons.sports_esports),
                  label: Text('Play'),
                ),
              ],
            ),
            const VerticalDivider(thickness: 1, width: 1),
            Expanded(child: body),
          ],
        ),
      );
    }

    // Portrait: NavigationBar at the bottom.
    return Scaffold(
      body: body,
      bottomNavigationBar: NavigationBar(
        backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
        indicatorColor: Theme.of(context).colorScheme.primaryContainer,
        selectedIndex: selectedIndex,
        onDestinationSelected: onSelect,
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map),
            label: 'Map',
          ),
          // Journal — kept for possible reinstatement:
          // const NavigationDestination(
          //   icon: Icon(Icons.list_alt_outlined),
          //   selectedIcon: Icon(Icons.list_alt),
          //   label: 'Journal',
          // ),
          const NavigationDestination(
            icon: Icon(Icons.route_outlined),
            selectedIcon: Icon(Icons.route),
            label: 'Journey',
          ),
          const NavigationDestination(
            icon: Icon(Icons.leaderboard_outlined),
            selectedIcon: Icon(Icons.leaderboard),
            label: 'Stats',
          ),
          if (commerce)
            NavigationDestination(
              icon: _CartBadgeIcon(icon: shopIcon, cartCount: cartCount),
              selectedIcon: _CartBadgeIcon(
                icon: shopIconSelected,
                cartCount: cartCount,
              ),
              label: shopLabel,
            ),
          const NavigationDestination(
            icon: Icon(Icons.sports_esports_outlined),
            selectedIcon: Icon(Icons.sports_esports),
            label: 'Play',
          ),
        ],
      ),
    );
  }
}

// ── Cart badge icon ───────────────────────────────────────────────────────────

/// Navigation icon with a small dot badge when there are active cart items.
class _CartBadgeIcon extends StatelessWidget {
  const _CartBadgeIcon({required this.icon, required this.cartCount});

  final IconData icon;
  final int cartCount;

  @override
  Widget build(BuildContext context) {
    if (cartCount == 0) return Icon(icon);
    return Badge(isLabelVisible: true, child: Icon(icon));
  }
}
