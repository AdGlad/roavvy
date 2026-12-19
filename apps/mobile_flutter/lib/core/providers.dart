import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'package:country_lookup/country_lookup.dart';
import 'package:region_lookup/region_lookup.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../data/achievement_repository.dart';
import '../data/bootstrap_service.dart';
import '../data/firestore_restore_service.dart';
import '../data/firestore_sync_service.dart';
import '../data/heritage_repository.dart';
import '../data/level_up_repository.dart';
import '../data/milestone_repository.dart';
import '../data/db/roavvy_database.dart';
import '../data/photo_gps_repository.dart';
import '../data/region_repository.dart';
import '../data/trip_repository.dart';
import '../data/visit_repository.dart';
import '../data/xp_repository.dart';
import '../features/heritage_passport/passport_providers.dart'
    show passportDayRowsProvider;
import '../features/memory/memory_anniversary_photo.dart';
import '../features/memory/memory_pulse_service.dart';
import '../features/scan/hero_analysis_channel.dart';
import '../features/scan/hero_image_repository.dart';
import '../features/xp/xp_event.dart';
import '../features/xp/xp_notifier.dart';
import 'notification_service.dart';
import '../features/cards/landmark_image_service.dart';
import '../features/heritage/world_heritage_lookup_service.dart';
import '../features/heritage/unesco_nearby_notifier.dart';
import '../features/legal/terms_service.dart';
import '../features/map/country_stats.dart';
import '../data/daily_challenge_repository.dart';
import '../features/challenge/daily_challenge_service.dart';
import '../features/challenge/daily_challenge_notifier.dart';
import '../features/challenge/daily_challenge_stats.dart';
import '../features/challenge/streak_reminder.dart';
import '../features/challenge/habit_streak_xp.dart';
import '../features/challenge/heritage_result.dart'
    show heritageAwardedXpProvider;
import 'heritage_flags.dart';
import 'ux_v3_flags.dart';
import '../features/map/photo_gps_fetch_service.dart';
import 'commerce/commerce_flag.dart';
import '../features/play/daily_quests.dart' show recordQuestEvent, QuestEvent;

/// True when Image Playground (Apple Intelligence) is available on this device.
/// Cached for the lifetime of the app; `false` on all non-iOS 18.1+ devices.
final imagePlaygroundAvailableProvider = FutureProvider<bool>(
  (_) => LandmarkImageService.isAvailable(),
);

/// True when the user has accepted the current T&C version.
final termsAcceptedProvider = FutureProvider<bool>(
  (_) => TermsService.hasAcceptedCurrent(),
);

/// Runs once per app session when the user reaches the authenticated shell:
///  1. Restores Firestore data if the local DB is empty (fresh install / reinstall).
///  2. Synthesises trips for pre-v6 users who have no photo_date_records.
///  3. Flushes any remaining dirty rows to Firestore.
///
/// Moving these operations post-[runApp] allows the UI to show a
/// "Restoring your map…" progress indicator if the restore takes > 2 s (T4,
/// ADR-160).
final startupCompleteProvider = FutureProvider<void>((ref) async {
  final db = ref.watch(userDatabaseProvider);
  final visitRepo = ref.watch(visitRepositoryProvider);
  final tripRepo = ref.watch(tripRepositoryProvider);
  final regionRepo = ref.watch(regionRepositoryProvider);
  final achievementRepo = ref.watch(achievementRepositoryProvider);

  // FirebaseAuth.instance.currentUser is populated synchronously after
  // Firebase.initializeApp() in main.dart; safe to read here.
  final uid = FirebaseAuth.instance.currentUser?.uid;
  // ignore: avoid_print
  print('[roavvy-startup] startup-provider: uid=${uid != null}');

  // Restore + bootstrap fail open: the app must stay fully usable offline
  // (CLAUDE.md hard rule 4), and an error here previously vanished into the
  // provider's AsyncError with no log — the gate proceeded and downstream
  // screens silently showed empty data.
  try {
    // 0. The device database is shared by every account that signs in on
    //    this phone. If it holds another account's data, wipe it before
    //    anything reads or syncs it.
    if (uid != null) await visitRepo.ensureOwnedBy(uid);

    // 1. Restore Firestore data if this is a fresh install (ADR-160).
    if (uid != null && await FirestoreRestoreService.shouldRestore(visitRepo)) {
      // ignore: avoid_print
      print('[roavvy-startup] startup-provider: restoring from Firestore');
      await FirestoreRestoreService(db: db).restore(uid);
    }

    // 2. Synthesise one trip per country for pre-v6 users (ADR-048).
    await bootstrapExistingUser(visitRepo, tripRepo, regionRepo: regionRepo);
    // ignore: avoid_print
    print('[roavvy-startup] startup-provider: complete');
  } catch (e, stack) {
    // ignore: avoid_print
    print('[roavvy-startup] startup-provider ERROR: $e\n$stack');
  }

  // 3. Flush dirty rows to Firestore (fire-and-forget).
  if (uid != null) {
    unawaited(
      FirestoreSyncService().flushDirty(
        uid,
        visitRepo,
        achievementRepo: achievementRepo,
        tripRepo: tripRepo,
      ),
    );
  }
});

final authStateProvider = StreamProvider<User?>((ref) {
  try {
    return FirebaseAuth.instance.authStateChanges();
  } on FirebaseException {
    // Firebase not initialised — only happens in unit tests, which now reach
    // this provider through userDatabaseProvider. Treat as signed out.
    return Stream.value(null);
  }
});

final currentUidProvider = Provider<String?>(
  (ref) => ref.watch(authStateProvider).value?.uid,
);

/// Bumped after local user data is wiped (account deletion, sign-out).
///
/// Together with [currentUidProvider] it is watched by [userDatabaseProvider],
/// so every repository — and every cached FutureProvider built on one —
/// reloads when the data is wiped or a different user signs in. Without this,
/// screens kept showing the previous account's trips from memory.
final localDataEpochProvider = StateProvider<int>((ref) => 0);

/// The local database, scoped to the current user session.
///
/// Use this (not [roavvyDatabaseProvider]) in providers that read user data,
/// so they are rebuilt on sign-in, sign-out and local data wipes.
final userDatabaseProvider = Provider<RoavvyDatabase>((ref) {
  ref.watch(currentUidProvider);
  ref.watch(localDataEpochProvider);
  return ref.watch(roavvyDatabaseProvider);
});

/// Overridden in [ProviderScope] at startup with the loaded asset bytes.
final geodataBytesProvider = Provider<Uint8List>(
  (_) => throw UnimplementedError('geodataBytesProvider not overridden'),
);

/// Overridden in [ProviderScope] at startup with the loaded region asset bytes.
final regionGeodataBytesProvider = Provider<Uint8List>(
  (_) => throw UnimplementedError('regionGeodataBytesProvider not overridden'),
);

/// Overridden in [ProviderScope] at startup with the opened DB instance.
final roavvyDatabaseProvider = Provider<RoavvyDatabase>(
  (_) => throw UnimplementedError('roavvyDatabaseProvider not overridden'),
);

final visitRepositoryProvider = Provider<VisitRepository>(
  (ref) => VisitRepository(ref.watch(userDatabaseProvider)),
);

final tripRepositoryProvider = Provider<TripRepository>(
  (ref) => TripRepository(ref.watch(userDatabaseProvider)),
);

final achievementRepositoryProvider = Provider<AchievementRepository>(
  (ref) => AchievementRepository(ref.watch(userDatabaseProvider)),
);

final heritageRepositoryProvider = Provider<HeritageRepository>(
  (ref) => HeritageRepository(ref.watch(userDatabaseProvider)),
);

/// All visited UNESCO World Heritage Sites for the current user.
///
/// Invalidated after each scan so the map layer and achievement screen refresh.
final visitedHeritageProvider = FutureProvider<List<VisitedHeritageSite>>(
  (ref) => ref.watch(heritageRepositoryProvider).loadAll(),
);

/// Set of unlocked achievement IDs for the current user (M110).
/// Used by [ReplayTimelineBuilder] to filter which achievements appear in replay.
final unlockedAchievementIdsProvider = FutureProvider<Set<String>>((ref) async {
  final ids = await ref.watch(achievementRepositoryProvider).loadAll();
  return ids.toSet();
});

final regionRepositoryProvider = Provider<RegionRepository>(
  (ref) => RegionRepository(ref.watch(userDatabaseProvider)),
);

/// Calls [loadPolygons()] once; requires [initCountryLookup] to have run first.
final polygonsProvider = Provider<List<CountryPolygon>>((ref) {
  ref.watch(
    geodataBytesProvider,
  ); // establishes dependency, ensures init ordering
  return loadPolygons();
});

/// Distinct region count across all trips, for the Stats screen (ADR-052).
final regionCountProvider = FutureProvider<int>(
  (ref) => ref.watch(regionRepositoryProvider).countUnique(),
);

final effectiveVisitsProvider = FutureProvider<List<EffectiveVisitedCountry>>(
  (ref) => ref.watch(visitRepositoryProvider).loadEffective(),
);

/// Returns `true` when the user should see the main shell instead of onboarding.
///
/// True when [hasSeenOnboardingAt] is set in the DB, OR when the user already
/// has visits (returning user / reinstall with Firestore data). ADR-053.
///
/// Waits for [startupCompleteProvider] before reading visits so that Firestore
/// restore data is present in the DB before the onboarding check runs (ADR-160).
final onboardingCompleteProvider = FutureProvider<bool>((ref) async {
  await ref.watch(startupCompleteProvider.future);
  final db = ref.watch(userDatabaseProvider);
  final seen = await db.hasSeenOnboarding();
  final visits = await ref.watch(effectiveVisitsProvider.future);
  // ignore: avoid_print
  print(
    '[roavvy-account] onboarding check: seen=$seen visits=${visits.length}',
  );
  return seen || visits.isNotEmpty;
});

final xpRepositoryProvider = Provider<XpRepository>(
  (ref) => XpRepository(ref.watch(userDatabaseProvider)),
);

final xpNotifierProvider = StateNotifierProvider<XpNotifier, XpState>(
  (ref) => XpNotifier(ref.watch(xpRepositoryProvider)),
);

final milestoneRepositoryProvider = Provider<MilestoneRepository>(
  (_) => MilestoneRepository(),
);

final levelUpRepositoryProvider = Provider<LevelUpRepository>(
  (_) => LevelUpRepository(),
);

/// All trips from local SQLite. (ADR-081)
///
/// Invalidated after [VisitRepository.clearAll] and after scan save so the
/// trip lists update without requiring a sign-out.
final tripListProvider = FutureProvider<List<TripRecord>>(
  (ref) => ref.watch(tripRepositoryProvider).loadAll(),
);

/// ISO code → trip count, derived in-memory from [TripRepository.loadAll].
/// Used by [CountryPolygonLayer] for depth colouring (ADR-066).
final countryTripCountsProvider = FutureProvider<Map<String, int>>((ref) async {
  final trips = await ref.watch(tripRepositoryProvider).loadAll();
  final counts = <String, int>{};
  for (final trip in trips) {
    counts[trip.countryCode] = (counts[trip.countryCode] ?? 0) + 1;
  }
  return counts;
});

/// Total number of logged trips. Used by the achievement engine (M97, ADR-148).
final tripCountProvider = FutureProvider<int>(
  (ref) async => (await ref.watch(tripListProvider.future)).length,
);

/// Number of distinct continents visited, derived from [effectiveVisitsProvider]
/// and [kCountryContinent] (M97, ADR-148).
final continentCountProvider = FutureProvider<int>((ref) async {
  final visits = await ref.watch(effectiveVisitsProvider.future);
  return visits
      .map((v) => kCountryContinent[v.countryCode])
      .whereType<String>()
      .toSet()
      .length;
});

/// Number of distinct countries first seen in the current calendar year.
/// Used by the achievement engine (M97, ADR-148).
final thisYearCountryCountProvider = FutureProvider<int>((ref) async {
  final visits = await ref.watch(effectiveVisitsProvider.future);
  final year = DateTime.now().year;
  return visits.where((v) => v.firstSeen?.year == year).length;
});

/// Year filter for the timeline scrubber. null = show all time. (ADR-076)
final yearFilterProvider = StateProvider<int?>((ref) => null);

/// Whether the globe map is active. true = globe (default). (ADR-116)
final globeModeProvider = StateProvider<bool>((ref) => true);

/// When true the globe idles without auto-spinning so the user can inspect
/// heritage sites. Manual drag and snap animations still work normally.
final globeRotationPausedProvider = StateProvider<bool>((ref) => false);

/// Which optional overlay is shown on the map — the photo heatmap or UNESCO
/// heritage site markers — shared by BOTH the globe and the flat map so
/// switching views keeps the same choice. Mutually exclusive: both used to
/// be independently toggleable/always-on, so they rendered simultaneously
/// and (on the globe) a tap near a heritage dot silently intercepted taps
/// meant for the photo heatmap. Heatmap is the default; toggled from each
/// view's FAB stack.
enum MapOverlayMode { heatmap, heritage }

final mapOverlayModeProvider = StateProvider<MapOverlayMode>(
  (ref) => MapOverlayMode.heatmap,
);

/// Target (lat, lng) in degrees to animate the globe to. Set from outside
/// (e.g. country flag strip); the globe resets this to null after arriving.
/// No-op when [globeModeProvider] is false. (M86)
final globeTargetProvider = StateProvider<(double, double)?>((_) => null);

/// Coordinate (lat, lng) of the challenge site to highlight with a red dot on
/// the globe after a daily challenge completes. Auto-cleared by [GlobeMapWidget]
/// after ~6 seconds. Null = no highlight.
final challengeSiteHighlightProvider = StateProvider<(double, double)?>(
  (_) => null,
);

/// The earliest trip `startedOn` year across all trips; null if no trips exist.
/// Used to compute the scrubber range in [TimelineScrubberBar]. (ADR-076)
final earliestVisitYearProvider = FutureProvider<int?>((ref) async {
  final trips = await ref.watch(tripRepositoryProvider).loadAll();
  if (trips.isEmpty) return null;
  return trips.map((t) => t.startedOn.year).reduce(min);
});

/// Effective visits filtered by [yearFilterProvider].
///
/// When the filter is null, returns the same list as [effectiveVisitsProvider].
/// When set to year Y, retains only countries that have at least one trip with
/// `startedOn.year <= Y`, or (for manually-added countries with no trips)
/// `firstSeen != null && firstSeen.year <= Y`. (ADR-076)
final filteredEffectiveVisitsProvider = FutureProvider<
  List<EffectiveVisitedCountry>
>((ref) async {
  final year = ref.watch(yearFilterProvider);
  final allVisits = await ref.watch(effectiveVisitsProvider.future);

  if (year == null) return allVisits;

  final trips = await ref.watch(tripRepositoryProvider).loadAll();

  // Build a set of country codes that have at least one trip on or before year.
  final codesWithQualifyingTrip = <String>{};
  for (final trip in trips) {
    if (trip.startedOn.year <= year) {
      codesWithQualifyingTrip.add(trip.countryCode);
    }
  }

  return allVisits.where((visit) {
    if (codesWithQualifyingTrip.contains(visit.countryCode)) return true;
    // No trips for this country — fall back to firstSeen (manually added).
    final firstSeen = visit.firstSeen;
    return firstSeen != null && firstSeen.year <= year;
  }).toList();
});

/// Last scan timestamp; null if the user has never scanned. (ADR-085)
final lastScanAtProvider = FutureProvider<DateTime?>(
  (ref) => ref.watch(visitRepositoryProvider).loadLastScanAt(),
);

/// Whether the user has dismissed the 30-day scan nudge banner this session.
/// Not persisted — resets to false on every app launch. (ADR-085)
final scanNudgeDismissedProvider = StateProvider<bool>((ref) => false);

// ── M91 Memory Pulse providers ────────────────────────────────────────────

/// Provides the [MemoryPulseService] instance (M91, M114, ADR-136).
final memoryPulseServiceProvider = Provider<MemoryPulseService>((ref) {
  final db = ref.watch(userDatabaseProvider);
  return MemoryPulseService(
    heroRepo: HeroImageRepository(db),
    notifications: NotificationService.instance,
    db: db,
    analysisChannel: HeroAnalysisChannel(),
  );
});

/// Debug toggle: when true, [todaysMemoriesProvider] skips anniversary date
/// filtering and returns hero images instead (for manual testing).
final memoryPulseDebugOverrideProvider = StateProvider<bool>((ref) => false);

/// Today's memory pulse photos — one-shot per app session (M114, ADR-136).
///
/// Returns up to 3 [MemoryAnniversaryPhoto] records sourced directly from the
/// device photo library whose capture date matches today's month+day in a past
/// year. Returns empty list when none found or permission is denied.
///
/// Set [memoryPulseDebugOverrideProvider] to true to force-fire without the
/// anniversary date filter (shows hero images instead).
final todaysMemoriesProvider = FutureProvider<List<MemoryAnniversaryPhoto>>((
  ref,
) async {
  if (ref.watch(memoryPulseDebugOverrideProvider)) {
    // In debug override mode, use the hero-image path so tester can see
    // cards without needing an actual anniversary date.
    final heroes =
        await HeroImageRepository(
          ref.watch(userDatabaseProvider),
        ).getHeroesForRank1();
    return heroes
        .take(3)
        .map(
          (h) => MemoryAnniversaryPhoto(
            assetId: h.assetId,
            capturedAt: h.capturedAt,
            countryCode: h.countryCode,
            tripId: h.tripId,
          ),
        )
        .toList();
  }
  return ref
      .watch(memoryPulseServiceProvider)
      .checkTodayFromPhotoLibrary(DateTime.now());
});

/// Session-scoped set of assetIds dismissed by the user this session.
///
/// When the user taps Dismiss on a [MemoryPulseCard], their assetId is added
/// here so the card vanishes immediately without re-querying the library (ADR-136).
final memoriesDismissedProvider = StateProvider<Set<String>>((ref) => {});

// ─────────────────────────────────────────────────────────────────────────────

// ── M133 / M134 Daily Heritage Challenge ──────────────────────────────────────

final dailyChallengeRepositoryProvider = Provider<DailyChallengeRepository>(
  (ref) => DailyChallengeRepository(ref.watch(userDatabaseProvider)),
);

final challengeStatsServiceProvider = Provider<ChallengeStatsService>(
  (ref) => ChallengeStatsService(ref.watch(userDatabaseProvider)),
);

final challengeAggregateProvider = FutureProvider<ChallengeAggregate>(
  (ref) => ref
      .watch(challengeStatsServiceProvider)
      .loadAggregate(habit: ref.watch(uxV3FlagsProvider).habit),
);

/// Last 30 days of challenge history for the stats screen (M136).
final challengeLast30Provider =
    FutureProvider<List<({String date, bool solved, int guessesUsed})>>(
      (ref) => ref.watch(challengeStatsServiceProvider).last30Days(),
    );

/// Fetches today's challenge from Firestore.
/// autoDispose so the date is re-evaluated on every screen open — ensures a
/// new day always fetches the correct document rather than reusing a cached
/// result built with yesterday's date.
final dailyChallengeProvider = FutureProvider.autoDispose<DailyChallenge>(
  (_) => const DailyChallengeService().fetchToday(),
);

/// Today's local progress (clues revealed, guesses, solved state).
/// Null when the user has not yet opened the challenge today.
///
/// autoDispose so it re-reads from the DB on every screen open — avoids
/// stale cached progress and, critically, breaks the provider-invalidation
/// loop that kept the screen in an infinite loading state when
/// [dailyChallengeProvider] errored (ADR-158).
final dailyChallengeProgressProvider =
    FutureProvider.autoDispose<DailyChallengeProgress?>((ref) {
      return ref
          .watch(dailyChallengeRepositoryProvider)
          .loadToday(todayLocal());
    });

/// Raw JSON string from bundled whs_sites.json. Loaded once per app lifetime.
final whsSitesJsonProvider = FutureProvider<String>(
  (_) => rootBundle.loadString('assets/geodata/whs_sites.json'),
);

/// All unique [WorldHeritageSite]s parsed from the bundled JSON. Cached.
final allWhsSitesProvider = FutureProvider<List<WorldHeritageSite>>((
  ref,
) async {
  final json = await ref.watch(whsSitesJsonProvider.future);
  return parseWhsSitesJson(json);
});

/// Composes the three async deps into a single [DailyChallengeState].
/// Used as initial state for [dailyChallengeNotifierProvider].
final _dailyChallengeInitProvider =
    FutureProvider.autoDispose<DailyChallengeState>((ref) async {
      final challenge = await ref.watch(dailyChallengeProvider.future);
      final sites = await ref.watch(allWhsSitesProvider.future);
      final progress = await ref.watch(dailyChallengeProgressProvider.future);
      return buildInitialChallengeState(
        challenge: challenge,
        savedProgress: progress,
        allSites: sites,
      );
    });

/// Drives [DailyChallengeScreen]. Auto-disposed when the screen is popped.
final dailyChallengeNotifierProvider = StateNotifierProvider.autoDispose<
  DailyChallengeNotifier,
  AsyncValue<DailyChallengeState>
>((ref) {
  final init = ref.watch(_dailyChallengeInitProvider);
  final repo = ref.watch(dailyChallengeRepositoryProvider);
  final allSites = ref.watch(allWhsSitesProvider).valueOrNull ?? const [];
  final statsService = ref.watch(challengeStatsServiceProvider);
  final notifier = DailyChallengeNotifier(
    initial: init,
    repo: repo,
    allSites: allSites,
    statsService: statsService,
    // M372 (heritage_v2): hand reveals no longer use a guess.
    freeReveals: ref.read(heritageV2Provider),
    // M355 B2: today is played, so the streak reminder is cancelled.
    // M359 (ux_v3_habit): a played day earns +10 XP once, inside the
    // side-quest cap, and the streak (played days) refreshes.
    onGameEnded: () async {
      if (ref.read(uxV3FlagsProvider).habit) {
        final date = todayLocal();
        final xp = await rewardHeritagePlayDay(
          store: ref.read(heritagePlayXpStoreProvider),
          xp: ref.read(xpNotifierProvider.notifier),
          date: date,
        );
        // M373: the result sheet's closing beat shows the real XP.
        ref.read(heritageAwardedXpProvider.notifier).state = (
          date: date,
          xp: xp,
        );
        ref.invalidate(challengeAggregateProvider);
        // M360: a played day completes the Heritage daily quest.
        recordQuestEvent(ref.read, QuestEvent.challengePlayed);
      }
      // M375 (heritage_v2): the new stamp reaches the passport.
      if (ref.read(heritageV2Provider)) {
        ref.invalidate(passportDayRowsProvider);
      }
      await ref.read(streakReminderProvider).sync();
    },
  );
  ref.listen(_dailyChallengeInitProvider, (_, next) => notifier.update(next));
  return notifier;
});

// ─────────────────────────────────────────────────────────────────────────────

final travelSummaryProvider = FutureProvider<TravelSummary>((ref) async {
  final visits = await ref.watch(effectiveVisitsProvider.future);
  final achievementRepo = ref.watch(achievementRepositoryProvider);
  final achievementIds = await achievementRepo.loadAll();
  final base = TravelSummary.fromVisits(visits);
  return TravelSummary(
    visitedCodes: base.visitedCodes,
    computedAt: base.computedAt,
    earliestVisit: base.earliestVisit,
    latestVisit: base.latestVisit,
    achievementCount: achievementIds.length,
  );
});

// ── Remote Config ─────────────────────────────────────────────────────────────

/// Maps a [CardTemplateType] to its Remote Config key.
String remoteConfigKeyForTemplate(CardTemplateType t) => switch (t) {
  CardTemplateType.passport => 'purchasing_enabled_passport',
  CardTemplateType.grid => 'purchasing_enabled_flags',
  // Journeys are a flag-based design — share the flags purchasing gate.
  CardTemplateType.journeys => 'purchasing_enabled_flags',
  CardTemplateType.timeline => 'purchasing_enabled_tour_dates',
  CardTemplateType.heart => 'purchasing_enabled_heart_flags',
  CardTemplateType.frontRibbon => 'purchasing_enabled_ribbon',
  CardTemplateType.typography => 'purchasing_enabled_typography',
  CardTemplateType.badge => 'purchasing_enabled_badge',
  CardTemplateType.wordCloud => 'purchasing_enabled_word_cloud',
  CardTemplateType.landmark => 'purchasing_enabled_landmark',
};

/// Whether in-app purchasing is enabled globally.
///
/// Always `false` when [commerceEnabledProvider] is off (ADR-180). Otherwise
/// read from Remote Config → `purchasing_enabled` (defaults to `true`).
final purchasingEnabledProvider = Provider<bool>((ref) {
  if (!ref.watch(commerceEnabledProvider)) return false;
  return FirebaseRemoteConfig.instance.getBool('purchasing_enabled');
});

/// Whether a Studio V2 design may be turned into a real Shopify checkout (M27).
///
/// Fail-CLOSED, unlike [purchasingEnabledProvider]: Studio V2's print placement
/// has not been confirmed against a physical sample (M26.1), and the cost of
/// being wrong is a printed shirt. Everything up to the order — render, upload,
/// variant, price — runs regardless; only `createMerchCart` is withheld.
///
/// Flip in the Firebase Console under Remote Config →
/// `studio_v2_fulfilment_enabled`, after the calibration sheets have been
/// measured on a physical garment.
final studioV2FulfilmentEnabledProvider = Provider<bool>((ref) {
  if (!ref.watch(purchasingEnabledProvider)) return false;
  try {
    return FirebaseRemoteConfig.instance.getBool(
      'studio_v2_fulfilment_enabled',
    );
  } catch (_) {
    // No Remote Config (dev entrypoints, tests): closed, never open.
    return false;
  }
});

// ── M162 Country Profile ──────────────────────────────────────────────────────

/// Aggregated data loaded for [CountryProfileScreen].
///
/// All three Drift queries run in parallel. [unvisitedSites] is derived
/// in-memory from the bundled WHS dataset minus [visitedSites].
class CountryDetailState {
  const CountryDetailState({
    required this.trips,
    required this.visitedRegionCodes,
    required this.visitedSites,
    required this.unvisitedSites,
    required this.allSitesInCountry,
    required this.photoAssetIds,
    required this.stats,
    required this.totalRegions,
  });

  final List<TripRecord> trips;
  final Set<String> visitedRegionCodes;
  final List<VisitedHeritageSite> visitedSites;
  final List<WorldHeritageSite> unvisitedSites;
  final List<WorldHeritageSite> allSitesInCountry;
  final List<String> photoAssetIds;
  final CountryStats stats;
  final int totalRegions;
}

/// Loads all country profile data in parallel for [isoCode].
///
/// Keyed on isoCode so each country caches independently.
/// Invalidated by [CountryProfileScreen] after trip edits/deletes.
final countryDetailProvider = FutureProvider.family<CountryDetailState, String>(
  (ref, isoCode) async {
    final tripRepo = ref.read(tripRepositoryProvider);
    final regionRepo = ref.read(regionRepositoryProvider);
    final heritageRepo = ref.read(heritageRepositoryProvider);
    final visitRepo = ref.read(visitRepositoryProvider);

    final (trips, regionVisits, visitedSites, assetIds) =
        await (
          tripRepo.loadByCountry(isoCode),
          regionRepo.loadByCountry(isoCode),
          heritageRepo.loadByCountry(isoCode),
          visitRepo.loadAssetIds(isoCode),
        ).wait;

    final visitedRegionCodes = regionVisits.map((r) => r.regionCode).toSet();

    final allSites = WorldHeritageLookupService.sitesForCountry(isoCode);
    final visitedSiteIds = visitedSites.map((s) => s.siteId).toSet();
    final unvisitedSites =
        allSites.where((s) => !visitedSiteIds.contains(s.siteId)).toList();

    // Total region count from bundled binary (synchronous).
    final totalRegions = regionPolygonsForCountry(isoCode).length;

    final stats = CountryStats.compute(
      trips: trips,
      visitedRegionCodes: visitedRegionCodes,
      totalRegions: totalRegions,
      visitedHeritageSites: visitedSites.length,
      totalHeritageSites: allSites.length,
      visit: null, // visit passed separately from caller
    );

    return CountryDetailState(
      trips: trips,
      visitedRegionCodes: visitedRegionCodes,
      visitedSites: visitedSites,
      unvisitedSites: unvisitedSites,
      allSitesInCountry: allSites,
      photoAssetIds: assetIds,
      stats: stats,
      totalRegions: totalRegions,
    );
  },
);

/// Whether a specific shirt template type is available for purchase.
///
/// Respects the global [purchasingEnabledProvider] first, then checks the
/// per-template flag (e.g. `purchasing_enabled_passport`). All flags default
/// to [true] (fail-open).
final purchasingEnabledForTemplateProvider =
    Provider.family<bool, CardTemplateType>((ref, template) {
      if (!ref.watch(purchasingEnabledProvider)) return false;
      final key = remoteConfigKeyForTemplate(template);
      return FirebaseRemoteConfig.instance.getBool(key);
    });

/// UNESCO Nearby Explorer — provides location-based site discovery.
final unescoNearbyProvider =
    AsyncNotifierProvider<UnescoNearbyNotifier, UnescoNearbyState>(
      UnescoNearbyNotifier.new,
    );

// ── Photo GPS cache & map thumbnails (M167–M170) ─────────────────────────────

/// Whether photo thumbnails are shown on the map (M170).
/// Defaults true. Toggled from the settings screen.
final showPhotoThumbnailsProvider = StateProvider<bool>((ref) => true);

/// Current flat-map viewport, updated via [MapOptions.onPositionChanged].
/// null until the map first moves. Used by [MapPhotoStrip].
typedef MapViewport = ({double north, double south, double east, double west});

final mapViewportProvider = StateProvider<MapViewport?>((ref) => null);

/// The photo currently highlighted on the map — set by scrolling the photo
/// grid (scrubbing) or tapping a heatmap blob, mirroring Google Photos'
/// "Your Map" current-photo pin.
final selectedMapPhotoProvider = StateProvider<PhotoLocation?>((ref) => null);

/// The point the gallery is currently sorted around — set only by an
/// explicit map tap (heat blob or pin), NOT by grid scrubbing. The gallery
/// (see `computeMapGalleryPhotos` in map_photo_viewer.dart) reorders its full
/// photo pool by distance from this point (nearest first) so tapping an area
/// of the heatmap surfaces that area's photos first, mirroring Google
/// Photos' "tap the heat mark to jump to photos in that area".
///
/// Kept separate from [selectedMapPhotoProvider] so scrolling the grid (which
/// only updates the pin) never triggers a re-sort — only a fresh map tap does.
final mapGallerySortAnchorProvider = StateProvider<PhotoLocation?>(
  (ref) => null,
);

/// Whether the map photo panel (grid) is expanded to show photos, on either
/// the flat map or the globe (in [MapOverlayMode.heatmap]). Collapsed by
/// default so the map keeps its full visible area; the header stays visible
/// as the affordance.
final mapPhotoPanelExpandedProvider = StateProvider<bool>((ref) => false);

final photoGpsRepositoryProvider = Provider<PhotoGpsRepository>(
  (ref) => PhotoGpsRepository(ref.watch(userDatabaseProvider)),
);

final photoGpsFetchServiceProvider = Provider<PhotoGpsFetchService>(
  (ref) => PhotoGpsFetchService(
    db: ref.watch(userDatabaseProvider),
    repo: ref.watch(photoGpsRepositoryProvider),
  ),
);

/// Triggers a background GPS fetch while the map screen is active (M155), and
/// again whenever the visited countries change (after a scan), picking up
/// photos added by it. [fetchAndCache] is idempotent — already-cached
/// assets are skipped, so re-running after nothing changed is cheap.
/// Invalidates [photoLocationsProvider] after completion.
final photoGpsFetchProvider = FutureProvider.autoDispose<void>((ref) async {
  // The map tab stays alive in the shell, so this provider is never disposed
  // and "re-entering the tab" never re-runs it. Depend on the visits instead:
  // every scan (and manual edit) refreshes them, so the photos a first scan
  // finds reach the globe without an app restart (M189 QA).
  // Stop an in-flight fetch when this provider rebuilds — notably when the
  // local data is wiped (sign-out, account deletion) or another account signs
  // in. Without this the old run kept writing the previous account's photo
  // locations back into the freshly wiped cache.
  var cancelled = false;
  ref.onDispose(() => cancelled = true);
  await ref.watch(effectiveVisitsProvider.future);
  if (cancelled) return;
  await ref
      .read(photoGpsFetchServiceProvider)
      .fetchAndCache(isCancelled: () => cancelled);
  if (cancelled) return;
  ref.invalidate(photoLocationsProvider);
});

/// All cached GPS locations for geotagged photos.
///
/// Populated after [photoGpsFetchProvider] completes. Empty on first launch
/// until the background fetch runs (M155).
final photoLocationsProvider = FutureProvider<List<PhotoLocation>>((ref) {
  return ref.watch(photoGpsRepositoryProvider).loadAll();
});
