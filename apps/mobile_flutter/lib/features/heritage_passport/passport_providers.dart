import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../../core/heritage_flags.dart';
import '../../core/providers.dart';
import 'passport_screen.dart';

// Heritage Passport providers (M375, ADR-200 §5, `heritage_v2`). Stamps come
// from the device's Heritage Daily rows (history + today's progress), which
// are local only (ADR-002); "You've been here!" uses the user's visited
// countries, trip GPS and matched heritage sites.

/// Opens the Heritage Passport.
Future<void> openHeritagePassport(BuildContext context) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        settings: const RouteSettings(name: HeritagePassportScreen.routeName),
        builder: (_) => const HeritagePassportScreen(),
      ),
    );

/// Heritage Daily rows from the device: every finished day (stats table)
/// and each day's progress row. Invalidated when a game ends.
final passportDayRowsProvider = FutureProvider<
  ({List<PassportDayRow> history, List<PassportDayRow> progress})
>((ref) async {
  final db = ref.watch(userDatabaseProvider);
  final stats = await db.select(db.challengeStatsTable).get();
  final progress = await db.select(db.dailyChallengeProgressTable).get();
  return (
    history: [
      for (final r in stats)
        PassportDayRow(
          date: r.date,
          siteId: r.siteId,
          solved: r.solved == 1,
          finished: true,
          cluesUsed: r.cluesUsed,
          practice: r.practice != 0,
        ),
    ],
    progress: [
      for (final r in progress)
        PassportDayRow(
          date: r.date,
          siteId: r.siteId,
          solved: r.solved == 1,
          finished: r.solved == 1 || r.failed == 1,
          cluesUsed: r.solvedAtClue ?? r.cluesRevealed,
          practice: r.practice != 0,
        ),
    ],
  );
});

/// Everything the passport shows.
class HeritagePassportView {
  const HeritagePassportView({
    required this.stamps,
    required this.sites,
    required this.matches,
  });

  /// One stamp per played day, newest first.
  final List<PassportStamp> stamps;

  /// Sites by id (the first record of a transboundary site).
  final Map<String, WorldHeritageSite> sites;

  /// "You've been here!" matches by site id (only for sites with stamps).
  final Map<String, BeenHereMatch> matches;

  int get sitesDiscovered => HeritagePassport.sitesDiscovered(stamps);

  int get sitesBeenHere => HeritagePassport.sitesBeenHere(stamps);

  String? regionOf(String siteId) => sites[siteId]?.region;

  Map<String, List<PassportStamp>> byRegion(Iterable<PassportStamp> s) =>
      HeritagePassport.byRegion(s, regionOf, regionOrder: kHeritageRegions);

  /// Region → local date its badge was earned.
  Map<String, String> get regionBadgeDates =>
      HeritagePassport.regionBadgeDates(stamps, regionOf);
}

/// Every site by id, and each site's member countries.
final _whsIndexProvider = FutureProvider<
  ({Map<String, WorldHeritageSite> sites, Map<String, Set<String>> countries})
>((ref) async {
  final all = await ref.watch(allWhsSitesProvider.future);
  final sites = <String, WorldHeritageSite>{};
  final countries = <String, Set<String>>{};
  for (final s in all) {
    sites.putIfAbsent(s.siteId, () => s);
    (countries[s.siteId] ??= {}).add(s.countryCode);
  }
  return (sites: sites, countries: countries);
});

/// Matches one site against the user's travels. Null while loading or when
/// they have not been there. Used by the result sheet for today's site.
final beenHereProvider = FutureProvider.family<BeenHereMatch?, String>((
  ref,
  siteId,
) async {
  final travel = await ref.watch(_travelProvider.future);
  final index = await ref.watch(_whsIndexProvider.future);
  return _match(siteId, index, travel);
});

typedef _Travel =
    ({Set<String> visited, List<TripRecord> trips, Set<String> siteIds});

/// Visited countries, trips and matched heritage sites; each part is
/// optional so a failing source never hides the passport.
final _travelProvider = FutureProvider<_Travel>((ref) async {
  Future<T?> orNull<T>(Future<T> f) async {
    try {
      return await f;
    } catch (_) {
      return null;
    }
  }

  final visits = await orNull(ref.watch(effectiveVisitsProvider.future));
  final trips = await orNull(ref.watch(tripListProvider.future));
  final heritage = await orNull(ref.watch(visitedHeritageProvider.future));
  return (
    visited: {
      for (final v in visits ?? const <EffectiveVisitedCountry>[])
        v.countryCode,
    },
    trips: trips ?? const <TripRecord>[],
    siteIds: {
      for (final h in heritage ?? const <VisitedHeritageSite>[]) h.siteId,
    },
  );
});

BeenHereMatch? _match(
  String siteId,
  ({Map<String, WorldHeritageSite> sites, Map<String, Set<String>> countries})
  index,
  _Travel travel,
) {
  final site = index.sites[siteId];
  if (site == null) return null;
  return HeritageBeenHere.match(
    siteId: siteId,
    siteCountryCodes: index.countries[siteId] ?? {site.countryCode},
    latitude: site.latitude,
    longitude: site.longitude,
    visitedCountries: travel.visited,
    trips: travel.trips,
    visitedSiteIds: travel.siteIds,
  );
}

/// The Heritage Passport, or null with `heritage_v2` off.
final heritagePassportProvider = FutureProvider<HeritagePassportView?>((
  ref,
) async {
  if (!ref.watch(heritageV2Provider)) return null;
  final rows = await ref.watch(passportDayRowsProvider.future);
  final index = await ref.watch(_whsIndexProvider.future);
  final travel = await ref.watch(_travelProvider.future);
  final matches = <String, BeenHereMatch>{};
  final siteIds = {
    for (final r in [...rows.history, ...rows.progress]) r.siteId,
  };
  for (final id in siteIds) {
    final m = _match(id, index, travel);
    if (m != null) matches[id] = m;
  }
  final stamps = HeritagePassport.stamps(
    history: rows.history,
    progress: rows.progress,
    beenHere: matches.containsKey,
  );
  return HeritagePassportView(
    stamps: stamps,
    sites: index.sites,
    matches: matches,
  );
});

/// Sites discovered in the passport ("52 sites discovered"), for stats
/// (M374). Null with `heritage_v2` off or while loading.
final passportCountProvider = Provider<int?>((ref) {
  if (!ref.watch(heritageV2Provider)) return null;
  return ref.watch(heritagePassportProvider).valueOrNull?.sitesDiscovered;
});

/// Heritage Passport region badges (10 sites in a region) for the Badges
/// screen, keyed by badge id. Empty with `heritage_v2` off.
final heritageRegionBadgesProvider =
    FutureProvider<Map<String, SurpriseUnlock>>((ref) async {
      final view = await ref.watch(heritagePassportProvider.future);
      if (view == null) return const {};
      return SurpriseBadgeEngine.heritageRegionUnlocks(view.regionBadgeDates);
    });

/// Refreshes the passport after a Heritage Daily game is recorded.
void refreshHeritagePassport(Ref ref) =>
    ref.invalidate(passportDayRowsProvider);
