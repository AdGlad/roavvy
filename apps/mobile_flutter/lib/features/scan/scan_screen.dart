import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:confetti/confetti.dart';
import 'package:country_lookup/country_lookup.dart';
import 'package:region_lookup/region_lookup.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:shared_models/shared_models.dart';

import '../../core/analytics/trip_cycle.dart';
import '../../core/country_names.dart';
import '../../core/flag_colours.dart';
import '../../core/globe_overlay.dart';
import '../globe_replay/journey_result.dart';
import '../../core/commerce/commerce_flag.dart';
import '../../core/providers.dart';
import '../map/country_centroids.dart';
import '../map/country_visual_state.dart';
import '../map/globe_painter.dart';
import '../map/globe_photo_heatmap.dart';
import '../map/globe_projection.dart';
import '../xp/xp_event.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/notification_service.dart';
import '../../data/achievement_repository.dart';
import '../../data/firestore_sync_service.dart';
import '../../data/heritage_repository.dart';
import '../../data/photo_gps_repository.dart' show PhotoLocation;
import '../../data/region_repository.dart';
import '../../data/trip_repository.dart';
import '../../data/visit_repository.dart';
import '../merch/merch_exclusive_design.dart';
import '../heritage/world_heritage_lookup_service.dart';
import '../../photo_scan_channel.dart';
import '../visits/review_screen.dart';
import 'hero_analysis_channel.dart';
import 'scan_audio_controller.dart';
import '../globe_replay/live_scan_replay_controller.dart';
import '../globe_replay/replay_data_source.dart';
import '../globe_replay/travel_replay_controller.dart';
import 'live_scan_replay_data_source.dart';
import 'hero_analysis_service.dart';
import 'hero_image_repository.dart';
import 'scan_summary_screen.dart';
import '../celebration/celebration_mode.dart';
import '../journey/journey_flags.dart';
import 'scan_journey_reveal.dart';
import 'scan_session.dart';
import '../play/daily_quests.dart' show recordQuestEvent, QuestEvent;

// ── Background isolate helpers ─────────────────────────────────────────────────

/// Per-country accumulator used during batch processing.
///
/// Public so widget tests can inject predetermined results via [ScanScreen.batchResolver].
class CountryAccum {
  const CountryAccum({required this.photoCount, this.firstSeen, this.lastSeen});

  final int photoCount;
  final DateTime? firstSeen;
  final DateTime? lastSeen;

  CountryAccum merge(CountryAccum other) => CountryAccum(
    photoCount: photoCount + other.photoCount,
    firstSeen: _earlier(firstSeen, other.firstSeen),
    lastSeen: _later(lastSeen, other.lastSeen),
  );
}

DateTime? _earlier(DateTime? a, DateTime? b) {
  if (a == null) return b;
  if (b == null) return a;
  return a.isBefore(b) ? a : b;
}

DateTime? _later(DateTime? a, DateTime? b) {
  if (a == null) return b;
  if (b == null) return a;
  return a.isAfter(b) ? a : b;
}

/// Raw GPS record for a single photo, retained in-memory during scan to
/// populate trip GPS endpoints (ADR-157). Never persisted directly.
class PhotoGpsRecord {
  const PhotoGpsRecord({
    required this.countryCode,
    required this.capturedAt,
    required this.lat,
    required this.lng,
  });

  final String countryCode;
  final DateTime capturedAt;

  /// Raw (unbucketed) latitude — preserved for replay arc accuracy (M109).
  final double lat;

  /// Raw (unbucketed) longitude.
  final double lng;
}

/// Result of resolving a batch of [PhotoRecord]s.
///
/// Contains the per-country [accum] aggregates (for [InferredCountryVisit]
/// upsert), the individual [photoDates] (for trip inference via [inferTrips]),
/// and [photoGps] (raw GPS records for trip endpoint extraction, ADR-157).
class BatchResult {
  const BatchResult({
    required this.accum,
    required this.photoDates,
    required this.photoGps,
  });

  final Map<String, CountryAccum> accum;

  /// One record per photo that had a non-null [PhotoRecord.capturedAt] and a
  /// successfully resolved country code.
  final List<PhotoDateRecord> photoDates;

  /// Raw GPS per photo — used to extract first/last GPS endpoints per trip.
  /// Only photos with a resolved country code and non-null [capturedAt] are
  /// included. Never persisted; discarded after [_extractTripGps] runs.
  final List<PhotoGpsRecord> photoGps;
}

/// Resolves [photos] to a [BatchResult] using [countryResolver].
///
/// Coordinates are bucketed to a 0.5° grid (~55 km) before calling resolvers,
/// so that dense photo clusters make at most one lookup per unique bucket
/// (ADR-005, ADR-051). Public so the bucketing + accumulation logic can be
/// unit-tested independently of [initCountryLookup] and [Isolate.run].
///
/// [regionResolver] is optional. When provided, it is called (with the same
/// bucketed coordinates) only for photos whose country resolved successfully.
/// The resulting [PhotoDateRecord.regionCode] is null when [regionResolver] is
/// omitted or when it returns null for that bucket.
BatchResult resolveBatch(
  List<PhotoRecord> photos,
  String? Function(double lat, double lng) countryResolver, [
  String? Function(double lat, double lng)? regionResolver,
  Set<String>? knownAssetIds,
]) {
  final accum = <String, CountryAccum>{};
  final photoDates = <PhotoDateRecord>[];
  final photoGps = <PhotoGpsRecord>[];
  // Per-bucket caches so each unique 0.1° cell calls each resolver once.
  // 0.1° ≈ 11 km — small enough that a cell rarely straddles two countries,
  // large enough to provide meaningful cache benefit across a city's photos.
  // The resolver is always called with the bucket CENTRE, not the first
  // photo's exact coords, so the cached country is consistent for the cell
  // regardless of which photo is processed first (fixes border misassignment).
  final countryBucketCache = <(double, double), String?>{};
  final regionBucketCache = <(double, double), String?>{};

  for (final photo in photos) {
    final bucketLat = (photo.lat * 10).roundToDouble() / 10;
    final bucketLng = (photo.lng * 10).roundToDouble() / 10;
    final key = (bucketLat, bucketLng);
    final code = countryBucketCache.putIfAbsent(
      key,
      () => countryResolver(bucketLat, bucketLng),
    );
    if (code == null) continue;

    // Only count photos that have both a GPS fix AND a capture date.
    // Photos with GPS but no capturedAt cannot contribute to trip inference
    // or the photo gallery, so including them in accum would create ghost
    // country records (visited with 0 trips / 0 photos in the profile).
    if (photo.capturedAt == null) continue;

    // T3 (ADR-129): photos already recorded by assetId are excluded from
    // accum/photoDates (they'd double-count history the caller already has)
    // but NOT from GPS collection below — GPS is exempt from this filter so
    // trip endpoints reflect actual photo coordinates even on incremental
    // scans (ADR-157). Folding the filter in here (M185 T2) replaces the
    // previous approach of resolving the batch twice — once pre-filtered for
    // accum/photoDates, once unfiltered again just to recover GPS.
    final isKnown =
        knownAssetIds != null &&
        photo.assetId != null &&
        knownAssetIds.contains(photo.assetId);

    if (!isKnown) {
      final a = CountryAccum(
        photoCount: 1,
        firstSeen: photo.capturedAt,
        lastSeen: photo.capturedAt,
      );
      final existing = accum[code];
      accum[code] = existing == null ? a : existing.merge(a);

      final regionCode =
          regionResolver != null
              ? regionBucketCache.putIfAbsent(
                key,
                () => regionResolver(bucketLat, bucketLng),
              )
              : null;
      photoDates.add(
        PhotoDateRecord(
          countryCode: code,
          capturedAt: photo.capturedAt!,
          regionCode: regionCode,
          assetId: photo.assetId,
        ),
      );
    }

    // Track raw GPS for trip endpoint extraction (ADR-157) — for every
    // resolved photo, known or not.
    photoGps.add(
      PhotoGpsRecord(
        countryCode: code,
        capturedAt: photo.capturedAt!,
        lat: photo.lat,
        lng: photo.lng,
      ),
    );
  }

  return BatchResult(accum: accum, photoDates: photoDates, photoGps: photoGps);
}

// ── Persistent resolver isolate (M185 T1) ──────────────────────────────────────
//
// Previously each batch called `Isolate.run(() => _resolvePhotos(...))`,
// which spawns a brand-new isolate AND re-initialises country + region
// geodata from scratch every time. On a scan with many batches this repeats
// a fixed, non-trivial init cost once per batch instead of once per scan.
// ScanResolverIsolate spawns a single long-lived isolate at scan start,
// initialises geodata once inside it, then streams batches to it over a
// port for the rest of the scan.

/// Message sent once to bootstrap the resolver isolate with geodata bytes
/// and a port to report its request [SendPort] back on.
class _ResolverBootstrap {
  const _ResolverBootstrap(this.countryBytes, this.regionBytes, this.replyTo);
  final Uint8List countryBytes;
  final Uint8List regionBytes;
  final SendPort replyTo;
}

/// M258: the photos already recorded, sent to the resolver isolate ONCE per
/// scan. It was sent with every batch: copying a set of tens of thousands of
/// ids across isolates on the UI thread, every 50 photos, froze the scan
/// animation for a moment each time.
class _ResolverKnownIds {
  const _ResolverKnownIds(this.ids);
  final Set<String> ids;
}

/// A single resolve request sent to the running resolver isolate.
class _ResolverRequest {
  const _ResolverRequest(this.photos, this.knownAssetIds, this.replyTo);
  final List<PhotoRecord> photos;
  final Set<String>? knownAssetIds;
  final SendPort replyTo;
}

/// Entry point run inside the persistent resolver isolate (top-level/static,
/// as required by [Isolate.spawn]). Initialises country + region geodata
/// ONCE, then loops resolving batches sent over the bootstrap reply port
/// until the isolate is killed by [ScanResolverIsolate.dispose].
void _resolverIsolateMain(_ResolverBootstrap bootstrap) {
  initCountryLookup(bootstrap.countryBytes);
  initRegionLookup(bootstrap.regionBytes);

  final receivePort = ReceivePort();
  bootstrap.replyTo.send(receivePort.sendPort);

  Set<String>? known;
  receivePort.listen((message) {
    if (message is _ResolverKnownIds) {
      known = message.ids;
    } else if (message is _ResolverRequest) {
      final result = resolveBatch(
        message.photos,
        resolveCountry,
        resolveRegion,
        message.knownAssetIds ?? known,
      );
      message.replyTo.send(result);
    }
  });
}

/// Long-lived background isolate that resolves photo batches to
/// [BatchResult]s for the duration of one scan (M185).
///
/// Spawn once per scan via [spawn]; call [resolve] per batch; call [dispose]
/// when the scan ends or is cancelled — an un-disposed isolate would leak
/// for the lifetime of the app.
class ScanResolverIsolate {
  ScanResolverIsolate._(this._isolate, this._sendPort);

  final Isolate _isolate;
  final SendPort _sendPort;

  static Future<ScanResolverIsolate> spawn(
    Uint8List countryBytes,
    Uint8List regionBytes,
  ) async {
    final bootstrapPort = ReceivePort();
    final isolate = await Isolate.spawn(
      _resolverIsolateMain,
      _ResolverBootstrap(countryBytes, regionBytes, bootstrapPort.sendPort),
    );
    final sendPort = await bootstrapPort.first as SendPort;
    bootstrapPort.close();
    return ScanResolverIsolate._(isolate, sendPort);
  }

  /// Sends the already-recorded photo ids once; later [resolve] calls
  /// without ids use them (M258).
  void setKnownAssetIds(Set<String> ids) =>
      _sendPort.send(_ResolverKnownIds(ids));

  /// Resolves [photos] on the persistent isolate. [knownAssetIds], when
  /// supplied, excludes already-recorded photos from `accum`/`photoDates`
  /// while still collecting their GPS (see [resolveBatch]).
  Future<BatchResult> resolve(
    List<PhotoRecord> photos, {
    Set<String>? knownAssetIds,
  }) async {
    final replyPort = ReceivePort();
    _sendPort.send(_ResolverRequest(photos, knownAssetIds, replyPort.sendPort));
    final result = await replyPort.first as BatchResult;
    replyPort.close();
    return result;
  }

  /// Terminates the isolate immediately. Safe to call more than once.
  void dispose() {
    _isolate.kill(priority: Isolate.immediate);
  }
}

// ── Incremental trip inference (M185 T3) ───────────────────────────────────────
//
// inferTrips(allPhotoDates) was previously called on the FULL accumulated
// history on every batch (~O(n) work per batch, ~O(n²) across the whole
// scan) purely to (a) get a live trip count and (b) find which trips are
// now "stable" (all but the last — the native scan stream emits photos
// oldest-first, so once a batch moves on to a new country every prior trip
// is done growing). Since only the currently-open (last) trip can still
// change, extending it incrementally costs O(batch size) instead of
// O(total photos so far).

/// Extends the incremental trip state ([stableTrips] + [openRunDates], both
/// mutated in place) with [newDates] — already in chronological arrival
/// order, since the scan stream emits photos oldest-first and each new
/// batch is entirely newer than everything already processed.
///
/// Produces the exact same trips [inferTrips] would from the full history:
/// a run of consecutive same-country dates always yields (via `inferTrips`
/// on just that run) the identical [TripRecord] it would as part of a full
/// re-sort, since `inferTrips` only ever splits on a country-code change —
/// this just performs that same split incrementally instead of re-scanning
/// dates already accounted for.
void extendOpenTripRun(
  List<PhotoDateRecord> newDates,
  List<TripRecord> stableTrips,
  List<PhotoDateRecord> openRunDates,
) {
  for (final r in newDates) {
    if (openRunDates.isNotEmpty &&
        r.countryCode != openRunDates.first.countryCode) {
      // Country changed — the run that just ended is now stable and will
      // never be revisited.
      stableTrips.add(inferTrips(openRunDates).single);
      openRunDates.clear();
    }
    openRunDates.add(r);
  }
}

/// All trips inferred so far — stable trips plus the still-open (last,
/// possibly still-growing) run — equivalent to calling
/// `inferTrips(allDatesSoFar)` but computed from the incremental state
/// [extendOpenTripRun] maintains, without re-walking the full history.
List<TripRecord> tripsIncludingOpenTail(
  List<TripRecord> stableTrips,
  List<PhotoDateRecord> openRunDates,
) {
  if (openRunDates.isEmpty) return List.unmodifiable(stableTrips);
  return List.unmodifiable([...stableTrips, inferTrips(openRunDates).single]);
}

// ── Ambient montage FIFO (M184 T1) ──────────────────────────────────────────────

/// Default cap for [extendMontageQueue]'s rolling window of recent
/// geotagged assetIds.
const int kMontageQueueCap = 30;

/// Appends every non-null assetId from [photoDates] to [queue] (mutated in
/// place, oldest-to-newest order), then trims to the most recent [cap]
/// entries — a bounded FIFO of recently-seen geotagged photos for the
/// ambient montage (M184). Distinct from M181's [firstRepresentativeAssetId],
/// which only tracks one photo per newly-discovered country; this tracks
/// every geotagged photo seen, capped, so the montage has a continuous
/// stream to cycle through rather than one photo per country.
void extendMontageQueue(
  List<PhotoDateRecord> photoDates,
  List<String> queue, {
  int cap = kMontageQueueCap,
}) {
  for (final p in photoDates) {
    final assetId = p.assetId;
    if (assetId != null) queue.add(assetId);
  }
  if (queue.length > cap) {
    queue.removeRange(0, queue.length - cap);
  }
}

// ── Postcard photo selection (M181 T1) ──────────────────────────────────────────

/// Returns the `assetId` of the first record in [photoDates] whose
/// `countryCode` matches [code] and has a non-null `assetId`, or null if
/// none — the "postcard" photo used for a newly discovered country's
/// discovery-feed chip and first-country cinematic backdrop.
String? firstRepresentativeAssetId(
  List<PhotoDateRecord> photoDates,
  String code,
) {
  for (final p in photoDates) {
    if (p.countryCode == code && p.assetId != null) return p.assetId;
  }
  return null;
}

// ── Hero reuse on re-scan (M186 T1) ─────────────────────────────────────────────

/// Builds a country → assetId lookup from existing rank-1 [HeroImage]s (from
/// prior scans' background analysis), preferring the most recently captured
/// hero when a country has several (multiple trips).
///
/// On a re-scan, a country that already has a curated hero should show that
/// immediately instead of a raw first-glimpse photo — this is queried once
/// at scan start (existing heroes can't change mid-scan) and consulted ahead
/// of [firstRepresentativeAssetId] when building each new [_DiscoveryEntry].
Map<String, String> heroAssetIdsByCountry(List<HeroImage> heroes) {
  final best = <String, HeroImage>{};
  for (final h in heroes) {
    final existing = best[h.countryCode];
    if (existing == null || h.capturedAt.isAfter(existing.capturedAt)) {
      best[h.countryCode] = h;
    }
  }
  return best.map((code, h) => MapEntry(code, h.assetId));
}

// ── Trip GPS enrichment (M109, ADR-157) ────────────────────────────────────────

/// Applies GPS endpoints from [photoGps] to each trip in [trips].
///
/// For each trip, finds all [PhotoGpsRecord] items whose country code matches
/// and whose [capturedAt] falls within `trip.startedOn..trip.endedOn`. The
/// first and last of these (chronologically) provide the GPS endpoints.
///
/// Returns a new list; trips with no matching GPS records are returned
/// unchanged (GPS fields remain null — centroid fallback applies at replay).
List<TripRecord> _applyTripGps(
  List<TripRecord> trips,
  List<PhotoGpsRecord> photoGps,
) {
  if (trips.isEmpty || photoGps.isEmpty) return trips;

  // Sort GPS records once ascending by capturedAt.
  final sorted = [...photoGps]
    ..sort((a, b) => a.capturedAt.compareTo(b.capturedAt));

  return trips.map((trip) {
    final inWindow =
        sorted
            .where(
              (g) =>
                  g.countryCode == trip.countryCode &&
                  !g.capturedAt.isBefore(trip.startedOn) &&
                  !g.capturedAt.isAfter(trip.endedOn),
            )
            .toList();

    if (inWindow.isEmpty) return trip;

    final first = inWindow.first;
    final last = inWindow.last;
    return TripRecord(
      id: trip.id,
      countryCode: trip.countryCode,
      startedOn: trip.startedOn,
      endedOn: trip.endedOn,
      photoCount: trip.photoCount,
      isManual: trip.isManual,
      firstLat: first.lat,
      firstLng: first.lng,
      lastLat: last.lat,
      lastLng: last.lng,
    );
  }).toList();
}

// ── Scan result ────────────────────────────────────────────────────────────────

/// Drives the post-scan UI branch (ADR-024).
///
/// Set only on successful scan completion; cleared on scan start.
/// Only produced when the scan finds at least one geotagged photo — the
/// no-geotagged-photos path uses the existing [_EmptyResultsHint].
sealed class _ScanResult {}

class _NothingNew extends _ScanResult {}

class _NewCountriesFound extends _ScanResult {
  _NewCountriesFound(this.newCodes);
  final List<String> newCodes; // ISO 3166-1 alpha-2, sorted
}

// ── ScanScreen ─────────────────────────────────────────────────────────────────

class ScanScreen extends ConsumerStatefulWidget {
  const ScanScreen({
    super.key,
    this.onScanComplete,
    this.batchResolver,
    this.scanStarter,
    this.syncService,
    this.autoStart = false,
    this.initialForceFullScan = false,
    this.onHostedClose,
    this.onOpenJourney,
    this.pillOnTap,
  });

  /// M358 (`ux_v3_first_run`): non-null when [MainShell] hosts this scan in
  /// its own body (no route), so the tabs stay usable and the scan survives
  /// tab switches. Called instead of popping a route when the scan and its
  /// result are done with. Hosted scans collapse to a [ScanPill] after the
  /// first reveal and end on the one-button result.
  final VoidCallback? onHostedClose;

  /// M358: opens the Journey tab (the result's button when there is nothing
  /// for the M332 reveal to play).
  final VoidCallback? onOpenJourney;

  /// M358: the scan pill was tapped (the shell switches to Map and expands).
  /// Null expands in place.
  final VoidCallback? pillOnTap;

  /// Called after a scan finishes successfully. Used by [MainShell] to
  /// navigate to the Map tab.
  final VoidCallback? onScanComplete;

  /// Optional resolver override for widget tests. When non-null, replaces the
  /// [Isolate.run] call so tests can inject predetermined country results without
  /// real geodata.
  final Future<BatchResult> Function(List<PhotoRecord>)? batchResolver;

  /// Optional scan stream factory for widget tests. When non-null, replaces the
  /// real [startPhotoScan] EventChannel call so tests can inject a plain Dart
  /// stream without touching platform channel infrastructure.
  final Stream<ScanEvent> Function({int limit})? scanStarter;

  /// Sync service used to flush dirty records after a scan completes.
  /// Defaults to [FirestoreSyncService] when null.
  final SyncService? syncService;

  /// When true, [_ScanScreenState] automatically starts the scan after
  /// persisted state is loaded — no user interaction required.
  /// Used when scan is triggered from the [MapScreen] action bar.
  final bool autoStart;

  /// When true, forces a full scan regardless of [lastScanAt].
  /// Applied at startup before auto-scan begins.
  final bool initialForceFullScan;

  @override
  ConsumerState<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends ConsumerState<ScanScreen> {
  SyncService get _syncService => widget.syncService ?? FirestoreSyncService();

  late final VisitRepository _repo;
  late final AchievementRepository _achievementRepo;
  late final TripRepository _tripRepo;
  late final RegionRepository _regionRepo;
  late final HeritageRepository _heritageRepo;

  PhotoPermissionStatus? _permission;
  bool _loading = true;
  bool _scanning = false;
  bool _cancelled = false;
  List<EffectiveVisitedCountry> _effectiveVisits = [];
  String? _error;
  _ScanProgress? _scanProgress;

  /// UTC timestamp of the last completed scan, or null if never scanned.
  /// Loaded in [_loadPersisted]; displayed near scan controls.
  DateTime? _lastScanAt;

  /// True after the first successful scan has completed (ADR-110).
  /// Set in [_loadPersisted]; used to gate scan-mode controls and auto-scan.
  bool _hasCompletedFirstScan = false;

  /// When true, [_scan] ignores [lastScanAt] and performs a full scan (M56-14).
  bool _forceFullScan = false;

  /// Countries found for the first time during the current scan.
  /// Updated live during the scan loop. (ADR-083, M121)
  final List<_DiscoveryEntry> _liveNewEntries = [];

  /// Snapshot of existing countries taken at scan start (T1/T2, ADR-130, M121).
  /// Passed to [_ScanningView] so globe and list pre-populate immediately.
  /// Unmodifiable; derived from [_effectiveVisits] before scanning begins.
  List<_DiscoveryEntry> _existingEntriesAtScanStart = const [];

  /// Number of unique heritage sites found so far in the current scan (T2, M123).
  /// Updated live from [whsAccum.length] in the scan loop. Reset at scan start.
  int _liveHeritageCount = 0;

  /// Country-count achievement IDs unlocked so far in this scan, in order (T1, M125).
  /// Passed to [_ScanningView] to fire toast banners in real time.
  final List<String> _achievementsUnlockedInOrder = [];

  /// Deduplication guard — prevents the same achievement from firing twice per scan.
  final Set<String> _achievementsToastedThisScan = {};

  /// Inferred trip count from accumulated photo dates, updated each batch (T2, M125).
  int _liveTripCount = 0;

  /// Heritage sites discovered so far in this scan — full objects for
  /// colour-coding (cultural=amber, natural=green) and tap-tooltip (M128).
  List<VisitedHeritageSite> _liveHeritageSites = const [];

  /// Live-accumulated photo GPS points for the scan globe's heat map (M182).
  /// Replaced (new list reference) once per batch, never mutated in place —
  /// see [_ScanGlobeWidget.photoLocations] for why identity matters here.
  List<PhotoLocation> _liveHeatPoints = const [];

  /// Bounded FIFO of recently-seen geotagged assetIds for the ambient photo
  /// montage (M184). Mutated in place by [extendMontageQueue] each batch.
  final List<String> _liveMontageQueue = [];

  /// Persistent resolver isolate for the current scan (M185). Spawned in
  /// [_scan] before the batch loop starts; null when [widget.batchResolver]
  /// is supplied (widget tests bypass the isolate entirely) or when no scan
  /// has run yet.
  ScanResolverIsolate? _resolverIsolate;

  /// Year currently shown on the in-screen year chapter card, or null when
  /// hidden (M186 T3) — mirrors the M134 overlay's YearStartedEvent banner.
  int? _liveYearBanner;
  Timer? _yearBannerTimer;

  /// Heritage site currently shown on the landmark name-drop ribbon, or null
  /// when hidden (M186 T4).
  VisitedHeritageSite? _liveLandmarkRibbon;
  Timer? _landmarkRibbonTimer;

  /// Heritage site IDs already ribboned this scan — dedup guard so the same
  /// site doesn't re-trigger the ribbon across later batches.
  final Set<String> _ribbonedHeritageSiteIds = {};

  // ── M254: the scan on the home globe — controls, stats, result ────────────

  /// The scan's outcome, known once photos are processed and saved.
  JourneyResult? _pendingResult;

  /// The result panel showing (after the globe's finale).
  JourneyResult? _result;

  /// The traveller skipped the globe presentation (photos keep processing).
  bool _presentationSkipped = false;

  /// The traveller stopped the scan early.
  bool _stopRequested = false;

  /// Opens the scan's achievements and celebrations ("See highlights").
  ScanSummaryScreen Function()? _highlights;

  /// Coalesces live stats: at most one provider write per [_kStatsInterval].
  Timer? _statsFlush;
  ScanProgressSnapshot? _statsLatest;
  static const _kStatsInterval = Duration(milliseconds: 150);

  Timer? _autoDismiss;

  // ── M358: hosted by the shell (ux_v3_first_run) ──────────────────────────

  bool get _hosted => widget.onHostedClose != null;

  /// Checks the first-reveal collapse rule while the scan runs.
  Timer? _revealTimer;

  /// Light haptic per newly found country, throttled.
  final CountryFoundHaptics _countryHaptics = CountryFoundHaptics();

  /// Pauses the scan clock in the background (the estimate). The scan is
  /// never restarted on resume, so nothing is awarded twice.
  AppLifecycleListener? _lifecycle;

  /// What "See it on your Journey" plays.
  ScanRevealData? _revealData;

  /// XP this scan actually awarded (scan + new countries + region bonuses).
  int _xpEarned = 0;

  ScanSessionNotifier? _session;

  @override
  void dispose() {
    _cancelled = true;
    _revealTimer?.cancel();
    _lifecycle?.dispose();
    _statsFlush?.cancel();
    _autoDismiss?.cancel();
    _yearBannerTimer?.cancel();
    _landmarkRibbonTimer?.cancel();
    _resolverIsolate?.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _repo = ref.read(visitRepositoryProvider);
    _achievementRepo = ref.read(achievementRepositoryProvider);
    _tripRepo = ref.read(tripRepositoryProvider);
    _regionRepo = ref.read(regionRepositoryProvider);
    _heritageRepo = ref.read(heritageRepositoryProvider);
    if (_hosted) {
      _session = ref.read(scanSessionProvider.notifier);
      _lifecycle = AppLifecycleListener(
        onHide: () => _session?.pause(),
        onShow: () => _session?.resume(),
      );
    }
    _loadPersisted();
  }

  /// M358: the first reveal is over — collapse to the pill. The globe jumps
  /// to its final state; photos keep processing.
  void _collapse() {
    if (!_hosted) return;
    _revealTimer?.cancel();
    _skipPresentation();
    _session?.collapse();
  }

  /// M358: collapses once [shouldCollapseReveal] says so.
  void _maybeCollapse() {
    final session = _session;
    if (session == null || !mounted || _result != null) return;
    if (!_scanning || ref.read(scanSessionProvider).collapsed) {
      _revealTimer?.cancel();
      return;
    }
    if (shouldCollapseReveal(
      countriesFound: _liveNewEntries.length,
      elapsed: session.elapsed,
    )) {
      _collapse();
    }
  }

  /// M358: the result's one button. Plays the M332 reveal on Journey (when
  /// the Journey path is on) and closes the scan.
  Future<void> _seeOnJourney() async {
    final container = ProviderScope.containerOf(context, listen: false);
    final data = _revealData;
    final reveal =
        data != null &&
        (data.newCodes.isNotEmpty || data.newTripIds.isNotEmpty) &&
        ref.read(journeyFlagsProvider).phase2;
    final openJourney = widget.onOpenJourney;
    _dismissResult(notify: false);
    if (reveal) {
      await launchScanJourneyReveal(container, data);
    } else {
      openJourney?.call();
    }
  }

  /// Startup-style breadcrumb (plain print so release builds emit it too) —
  /// the autoStart scan flow is an invisible overlay, so console breadcrumbs
  /// are the only way to see where it stalled on a device.
  static void _crumb(String msg) {
    // ignore: avoid_print
    print('[roavvy-scan] $msg');
  }

  /// Shows the in-screen year chapter card for [year], auto-dismissing after
  /// ~1.2s (M186 T3). Mirrors the M134 overlay's YearStartedEvent banner.
  void _showYearChapterCard(int year) {
    if (!mounted) return;
    _yearBannerTimer?.cancel();
    setState(() => _liveYearBanner = year);
    _yearBannerTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _liveYearBanner = null);
    });
  }

  /// Shows the landmark name-drop ribbon for [site], auto-dismissing after a
  /// few seconds (M186 T4). Deduplicated per scan via
  /// [_ribbonedHeritageSiteIds] so the same site never re-triggers it.
  void _showLandmarkRibbon(VisitedHeritageSite site) {
    if (!mounted || !_ribbonedHeritageSiteIds.add(site.siteId)) return;
    _landmarkRibbonTimer?.cancel();
    setState(() => _liveLandmarkRibbon = site);
    _landmarkRibbonTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _liveLandmarkRibbon = null);
    });
  }

  Future<void> _loadPersisted() async {
    try {
      if (widget.autoStart) _crumb('load-persisted-start');
      final visits = await _repo.loadEffective();
      final lastScanAt = await _repo.loadLastScanAt();
      if (!mounted) return;
      if (widget.initialForceFullScan) _forceFullScan = true;
      setState(() {
        _effectiveVisits = visits;
        _hasCompletedFirstScan = lastScanAt != null;
        _lastScanAt = lastScanAt;
        _loading = false;
      });
      // In autoStart mode, request permission before starting the scan.
      // On a fresh install _permission is null/notDetermined; calling
      // requestPhotoPermission() first ensures a single iOS dialog appears
      // and the native scan channel gets access immediately — avoiding the
      // race condition where two concurrent permission calls freeze the scan.
      if (widget.autoStart) {
        _crumb('requesting-photo-permission');
        try {
          final permission = await requestPhotoPermission();
          if (!mounted) return;
          _crumb('photo-permission=$permission');
          setState(() => _permission = permission);
        } catch (e) {
          // Permission check failed — leave _permission as-is.
          _crumb('photo-permission ERROR: $e');
        }
      }

      // Auto-start scan when triggered from the main-screen action bar.
      // Only skip if the user explicitly denied or restricted access.
      if (widget.autoStart) {
        if (_permission != PhotoPermissionStatus.denied &&
            _permission != PhotoPermissionStatus.restricted) {
          _crumb('starting-scan');
          unawaited(_scan());
        } else {
          // The autoStart screen is an invisible modal route; if the scan
          // cannot start, it must pop itself or its barrier silently blocks
          // every tap and the app appears frozen.
          _crumb('permission-denied-popping');
          // M355 B9: offer a way to fix it, not just a message.
          _popWithMessage(
            'Photo access is denied — enable it in Settings to scan.',
            action: SnackBarAction(
              label: 'Open Settings',
              onPressed: () => unawaited(_openAppSettingsSafely()),
            ),
          );
        }
      }

      // For non-autoStart screens with a prior scan: check permission silently
      // so the scan button reflects current access without showing a dialog.
      if (!widget.autoStart && lastScanAt != null) {
        try {
          final permission = await requestPhotoPermission();
          if (!mounted) return;
          setState(() => _permission = permission);
        } catch (_) {
          // Permission check failed — button stays disabled.
        }
      }
    } catch (e, stack) {
      _crumb('load-persisted ERROR: $e\n$stack');
      if (mounted) {
        setState(() {
          _error = 'Failed to load saved visits: $e';
          _loading = false;
        });
        // In autoStart mode this screen renders nothing, so a swallowed error
        // leaves an invisible modal barrier eating all input ("app frozen").
        if (widget.autoStart) {
          _popWithMessage('Could not start the scan: $e');
        }
      }
    }
  }

  // ── M254 helpers ─────────────────────────────────────────────────────────

  /// Publishes live stats for the globe's strip, coalesced: a burst of fast
  /// batches makes one write, and the last values always land.
  void _publishStats(ScanProgressSnapshot s, {bool now = false}) {
    _statsLatest = s;
    if (now) {
      _statsFlush?.cancel();
      _flushStats();
    } else {
      _statsFlush ??= Timer(_kStatsInterval, _flushStats);
    }
  }

  void _flushStats() {
    _statsFlush = null;
    if (!mounted) return;
    ref.read(scanProgressProvider.notifier).state = _statsLatest;
  }

  /// Skips the globe presentation. Photo processing is not touched.
  void _skipPresentation() {
    if (_presentationSkipped) return;
    ref.read(globeOverlayProvider.notifier).skipPresentation();
    setState(() => _presentationSkipped = true);
  }

  /// Stops the scan early. Everything found so far is kept; the last-scan
  /// time doesn't move, so the next scan checks the photos not reached.
  void _stopScan() {
    _stopRequested = true;
    _cancelled = true;
    _skipPresentation();
  }

  /// The globe's finale ended: show the result over it.
  void _showResult() {
    if (!mounted) return;
    final result =
        _pendingResult ??
        JourneyResult(
          kind: JourneyResultKind.zero,
          limitedAccess: _permission == PhotoPermissionStatus.limited,
        );
    setState(() => _result = result);
    _revealTimer?.cancel();
    // M358: a hosted result waits for the traveller ("Nothing new this
    // time" included) and the pill turns into "See result".
    _session?.markResultReady();
    if (result.autoDismiss && !_hosted) {
      _autoDismiss = Timer(const Duration(seconds: 4), () {
        if (mounted && _result == result) _dismissResult();
      });
    }
  }

  /// Closes the result: the overlay goes, the globe returns to normal (with
  /// the new countries), and this invisible route pops.
  void _dismissResult({bool notify = true}) {
    _autoDismiss?.cancel();
    ref.read(globeOverlayProvider.notifier).hide();
    ref.read(scanProgressProvider.notifier).state = null;
    if (!mounted) return;
    if (_hosted) {
      if (notify) widget.onScanComplete?.call();
      widget.onHostedClose!();
      return;
    }
    Navigator.of(context).pop();
    widget.onScanComplete?.call();
  }

  /// Opens the scan's highlights (achievements, celebrations) — the summary
  /// screen, whose Done pops it and this route.
  void _openHighlights() {
    final highlights = _highlights;
    if (highlights == null) return;
    _autoDismiss?.cancel();
    ref.read(globeOverlayProvider.notifier).hide();
    ref.read(scanProgressProvider.notifier).state = null;
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => highlights()));
  }

  /// Pops the (invisible) autoStart route and surfaces [message] on the
  /// underlying screen's ScaffoldMessenger.
  void _popWithMessage(String message, {SnackBarAction? action}) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (_hosted) {
      ref.read(globeOverlayProvider.notifier).hide();
      ref.read(scanProgressProvider.notifier).state = null;
      widget.onHostedClose!();
    } else {
      Navigator.of(context).pop();
    }
    messenger?.showSnackBar(
      SnackBar(
        content: Text(message),
        action: action,
        // Long enough to reach the action.
        duration:
            action == null
                ? const Duration(milliseconds: 4000)
                : const Duration(seconds: 8),
      ),
    );
  }

  /// Opens the app's Settings page; this screen has already popped, so
  /// errors are only logged.
  static Future<void> _openAppSettingsSafely() async {
    try {
      await openAppSettings();
    } catch (e) {
      debugPrint('[scan] open settings failed: $e');
    }
  }

  /// M254: the scan's controls and panels, over the home globe. This route
  /// sits above the globe overlay, so taps land here.
  Widget _buildAutoStartLayer(BuildContext context) {
    final result = _result;
    final muted = ref.watch(globeAudioMutedProvider);
    final showControls = result == null && _scanning && !_presentationSkipped;
    // M358: collapsed — only the pill, above the tab bar; the tabs take taps.
    if (_hosted && ref.watch(scanSessionProvider.select((s) => s.collapsed))) {
      return Stack(
        children: [
          Positioned(
            left: 16,
            right: 16,
            bottom: 12,
            child: Center(
              child: ScanPill(
                onTap: widget.pillOnTap ?? () => _session?.expand(),
              ),
            ),
          ),
        ],
      );
    }
    return Stack(
      children: [
        if (showControls)
          Positioned(
            top: MediaQuery.paddingOf(context).top + 8,
            right: 8,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  key: const Key('scan-mute'),
                  tooltip: muted ? 'Unmute' : 'Mute',
                  icon: Icon(
                    muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                    color: Colors.white,
                  ),
                  onPressed:
                      () =>
                          ref.read(globeAudioMutedProvider.notifier).state =
                              !muted,
                ),
                _ScanControlButton(
                  key: const Key('scan-skip'),
                  label: 'Skip',
                  // M358: hosted, Skip leaves the scan running in the pill.
                  onPressed: _hosted ? _collapse : _skipPresentation,
                ),
                const SizedBox(width: 6),
                _ScanControlButton(
                  key: const Key('scan-stop'),
                  label: 'Stop',
                  onPressed: _stopScan,
                ),
              ],
            ),
          ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child:
              result != null
                  ? JourneyResultPanel(
                    result: result,
                    onDismiss: _dismissResult,
                    onHighlights: _highlights == null ? null : _openHighlights,
                    onOpenSettings: _openSettings,
                    onSeeOnJourney: _hosted ? _seeOnJourney : null,
                    xpEarned: _xpEarned,
                  )
                  : _presentationSkipped && _scanning
                  ? ScanProgressPanel(
                    onCancel: _stopScan,
                    onMinimise: _hosted ? _collapse : null,
                  )
                  : const SizedBox.shrink(),
        ),
      ],
    );
  }

  Future<void> _requestPermission() async {
    try {
      final status = await requestPhotoPermission();
      setState(() {
        _permission = status;
        _error = null;
      });
    } catch (e) {
      setState(() => _error = e.toString());
    }
  }

  Future<void> _openSettings() async {
    try {
      await openAppSettings();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  /// Resolves [photos] to a country accumulator map.
  ///
  /// Uses the injected [batchResolver] when available (widget tests) — a
  /// fixed-output test seam, so [knownAssetIds] is irrelevant there.
  /// Otherwise delegates to the persistent [_resolverIsolate] spawned once
  /// at scan start (M185 T1).
  Future<BatchResult> _resolveBatch(
    List<PhotoRecord> photos, {
    Set<String>? knownAssetIds,
  }) {
    if (widget.batchResolver != null) return widget.batchResolver!(photos);
    // M258: the isolate already holds the known ids ([setKnownAssetIds]).
    return _resolverIsolate!.resolve(photos);
  }

  Future<void> _scan() async {
    // M358: one scan per runner — never a second (and a second XP award).
    if (_scanning) return;
    // Capture navigator before any async gap.
    final nav = Navigator.of(context);
    if (_hosted) {
      _revealTimer?.cancel();
      _revealTimer = Timer.periodic(
        const Duration(milliseconds: 500),
        (_) => _maybeCollapse(),
      );
    }

    // Snapshot before scan starts to diff new countries afterwards (ADR-024).
    final preScanCodes = _effectiveVisits.map((v) => v.countryCode).toSet();

    // T1/T2 (ADR-130, M121): capture existing entries for globe + feed pre-population.
    // Unmodifiable copy so mid-scan user edits don't mutate the snapshot.
    final existingEntriesSnapshot = List<_DiscoveryEntry>.unmodifiable(
      _effectiveVisits
          .map(
            (v) => _DiscoveryEntry(
              isoCode: v.countryCode,
              photoCount: v.photoCount,
              firstSeenYear: v.firstSeen?.year,
            ),
          )
          .toList(),
    );

    // Publish "scan running" straight away (not only at the first stats
    // flush), so other screens — e.g. the map's rescan nudge — know.
    ref.read(scanProgressProvider.notifier).state =
        _statsLatest ?? const ScanProgressSnapshot();

    setState(() {
      _scanning = true;
      _error = null;
      _scanProgress = const _ScanProgress(processed: 0);
      _liveNewEntries.clear();
      _liveHeritageCount = 0;
      _achievementsUnlockedInOrder.clear();
      _liveTripCount = 0;
      _liveHeritageSites = const [];
      _liveHeatPoints = const [];
      _liveMontageQueue.clear();
      // Pre-populate with thresholds already satisfied by existing countries
      // so we only toast achievements that are NEW during this scan (T1, M125).
      _achievementsToastedThisScan
        ..clear()
        ..addAll(
          _kAchievementThresholds
              .where((t) => existingEntriesSnapshot.length >= t)
              .map((t) => 'countries_$t'),
        );
      // T1/T2: expose snapshot to build() immediately (T4: pill shown now).
      _existingEntriesAtScanStart = existingEntriesSnapshot;
    });

    // M132: push live replay immediately so the user watches their travels
    // unfold in real time as batches arrive. The replay and the scan run
    // concurrently; liveSource bridges them.
    TravelReplayController.setCentroids(kCountryCentroids);
    LiveScanReplayController.setCentroids(kCountryCentroids);
    final liveSource = LiveScanReplayDataSource();

    // Mutable closure variable set just before liveSource.markScanComplete()
    // so that onScanComplete can push the correct ScanSummaryScreen.
    ScanSummaryScreen Function()? buildSummary;

    // M134: show animation via MainShell overlay instead of pushing a route.
    // This lets the animation run on the main-screen globe without a navigator
    // transition. The overlay is dismissed when the scan replay drains, then
    // the summary screen is pushed from ScanScreen's own navigator context.
    ref
        .read(globeOverlayProvider.notifier)
        .showScan(
          liveSource,
          initialCollectedCodes:
              _forceFullScan
                  ? const []
                  : _existingEntriesAtScanStart.map((e) => e.isoCode).toList(),
          // M254: on the home globe (autoStart), the result panel shows over
          // the globe after its finale. The legacy full-screen scan keeps
          // its hand-off to the summary screen.
          onScanComplete:
              widget.autoStart
                  ? _showResult
                  : () {
                    ref.read(globeOverlayProvider.notifier).hide();
                    final factory = buildSummary;
                    if (factory != null && mounted) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) {
                          nav.push(
                            MaterialPageRoute<void>(builder: (_) => factory()),
                          );
                        }
                      });
                    } else if (mounted) {
                      nav.pop();
                    }
                  },
        );
    _publishStats(
      ScanProgressSnapshot(countries: _existingEntriesAtScanStart.length),
      now: true,
    );

    // M132: live-replay trip tracking state.
    // Trips are emitted as completed (stable) legs in chronological order so
    // the globe replay mirrors the historical replay exactly — every trip,
    // not just new countries.
    String? liveLastCountry;
    final liveEmittedYears = <int>{};
    final liveEmittedHeritageSiteIds = <String>{};
    var liveStableTripCount = 0;

    try {
      // T3 (ADR-129): load all known assetIds once before the batch loop.
      // Photos whose assetId is already recorded are skipped — makes
      // incremental scans robust to restored backups and iCloud imports.
      final knownAssetIds = await _repo.loadAllKnownAssetIds();

      // M185 T1: spawn the persistent resolver isolate once for this scan —
      // country/region geodata is initialised inside it a single time,
      // instead of on every batch via a fresh Isolate.run. Skipped entirely
      // when a test-injected batchResolver is present.
      if (widget.batchResolver == null) {
        final countryBytes = ref.read(geodataBytesProvider);
        final regionBytes = ref.read(regionGeodataBytesProvider);
        _resolverIsolate = await ScanResolverIsolate.spawn(
          countryBytes,
          regionBytes,
        );
        // M258: once, not per batch.
        _resolverIsolate!.setKnownAssetIds(knownAssetIds);
      }

      // Read persisted timestamp for incremental scan (ADR-022, ADR-110).
      // null → full scan (first launch or after clearAll).
      final lastScanAt = await _repo.loadLastScanAt();

      // M56-13: capture pre-scan timestamp BEFORE startPhotoScan to avoid
      // silently skipping photos added during the scan (ADR-110).
      final preScanTimestamp = DateTime.now().toUtc();

      // M56-14: respect user's choice — full scan ignores lastScanAt.
      final sinceDate = _forceFullScan ? null : lastScanAt;

      // M132: live replay achievement tracking — start empty so achievements
      // fire in order as countries accumulate, matching the historical replay.
      var liveSeenCountryCodes = <String>{};
      var liveSeenAchievementIds = <String>{};
      // M133: track countries seen in replay so far for first-visit detection.
      final liveFirstVisitCodes = <String>{};

      final accum = <String, CountryAccum>{};
      final allPhotoDates = <PhotoDateRecord>[];
      final allPhotoGps = <PhotoGpsRecord>[];
      var totalProcessed = 0;
      // M183: estimated total from ScanStartedEvent, once it arrives. Stays
      // null (indeterminate-bar fallback) if the event never comes.
      int? estimatedTotal;

      // M185 T3: incremental trip-inference state — see extendOpenTripRun /
      // tripsIncludingOpenTail. Replaces repeated full-history inferTrips
      // recomputation per batch.
      final stableTrips = <TripRecord>[];
      final openRunDates = <PhotoDateRecord>[];

      // M181 T5: looks up the postcard photo captured for a newly
      // discovered country so it can ride along on the CountryDiscoveredEvent
      // emitted to the M134 overlay surface, not just the in-screen feed.
      String? repAssetIdFor(String code) {
        for (final e in _liveNewEntries) {
          if (e.isoCode == code) return e.representativeAssetId;
        }
        return null;
      }

      // M119: WHS accumulator keyed by siteId; merged across all batches.
      final whsAccum = <String, VisitedHeritageSite>{};
      // Snapshot of already-visited siteIds for new-discovery detection.
      final preScanHeritageSiteIds =
          (await _heritageRepo.loadAll()).map((s) => s.siteId).toSet();

      // M186 T1: existing curated heroes from prior scans, snapshotted once
      // — a re-scan's newly-discovered countries (already visited before,
      // now just gaining new photos) can show these immediately instead of
      // a raw first-glimpse photo.
      final existingHeroesByCountry = heroAssetIdsByCountry(
        await HeroImageRepository(
          ref.read(roavvyDatabaseProvider),
        ).getHeroesForRank1(),
      );

      final scanStream =
          widget.scanStarter != null
              ? widget.scanStarter!(limit: 100000)
              : startPhotoScan(limit: 100000, sinceDate: sinceDate);
      _crumb('native-scan-stream-opened');
      await for (final event in scanStream) {
        if (_cancelled) break;
        if (event is ScanStartedEvent) {
          // M183 T2: arrives before any batch — seed the estimate so the
          // very first progress render already knows the total, rather than
          // waiting for batch 1 to also carry it.
          estimatedTotal = event.estimatedTotal;
          _publishStats(
            ScanProgressSnapshot(
              processed: totalProcessed,
              estimatedTotal: estimatedTotal,
              countries:
                  _liveNewEntries.length + _existingEntriesAtScanStart.length,
            ),
          );
          if (mounted) {
            setState(() {
              _scanProgress = _ScanProgress(
                processed: totalProcessed,
                countriesFound: _liveNewEntries.length,
                estimatedTotal: estimatedTotal,
              );
            });
          }
        } else if (event is ScanBatchEvent) {
          // T3 (ADR-129) + M185 T2: resolve the whole batch once. Photos
          // already recorded by assetId are excluded from accum/photoDates
          // inside resolveBatch (knownAssetIds), but GPS is still collected
          // for every resolved photo — GPS is exempt from the "already
          // known" filter (ADR-157) so trip endpoints reflect actual photo
          // coordinates even on incremental scans. This replaces the
          // previous two-call pattern (once pre-filtered, once unfiltered
          // again just for GPS) with a single resolve per batch.
          final batchResult = await _resolveBatch(
            event.photos,
            knownAssetIds: knownAssetIds,
          );
          for (final entry in batchResult.accum.entries) {
            final existing = accum[entry.key];
            accum[entry.key] =
                existing == null ? entry.value : existing.merge(entry.value);
          }
          allPhotoDates.addAll(batchResult.photoDates);
          allPhotoGps.addAll(batchResult.photoGps);
          // M185 T3: extend incremental trip state with this batch's new
          // dates (already in arrival/chronological order).
          extendOpenTripRun(batchResult.photoDates, stableTrips, openRunDates);
          // M184 T1: extend the ambient montage's bounded FIFO.
          extendMontageQueue(batchResult.photoDates, _liveMontageQueue);

          // M119: WHS lookup — fast in-memory, no isolate needed (ADR-163).
          if (batchResult.photoGps.isNotEmpty) {
            final gpsRecords =
                batchResult.photoGps
                    .map((r) => (r.lat, r.lng, r.countryCode))
                    .toList();
            final whsMatches = WorldHeritageLookupService.findBatch(gpsRecords);
            for (int i = 0; i < whsMatches.length; i++) {
              final match = whsMatches[i];
              if (match == null) continue;
              final gps = batchResult.photoGps[i];
              final siteId = match.site.siteId;
              final existing = whsAccum[siteId];
              if (existing == null) {
                whsAccum[siteId] = VisitedHeritageSite(
                  siteId: siteId,
                  name: match.site.name,
                  countryCode: match.site.countryCode,
                  category: match.site.category,
                  latitude: match.site.latitude,
                  longitude: match.site.longitude,
                  inscriptionYear: match.site.inscriptionYear,
                  firstSeen: gps.capturedAt,
                  lastSeen: gps.capturedAt,
                  photoCount: 1,
                  confidence: match.confidence,
                  nearestDistanceKm: match.distanceKm,
                );
              } else {
                whsAccum[siteId] = existing.copyWith(
                  firstSeen:
                      gps.capturedAt.isBefore(existing.firstSeen)
                          ? gps.capturedAt
                          : existing.firstSeen,
                  lastSeen:
                      gps.capturedAt.isAfter(existing.lastSeen)
                          ? gps.capturedAt
                          : existing.lastSeen,
                  photoCount: existing.photoCount + 1,
                  confidence:
                      (existing.confidence == 'strong' ||
                              match.confidence == 'strong')
                          ? 'strong'
                          : 'nearby',
                  nearestDistanceKm: math.min(
                    existing.nearestDistanceKm,
                    match.distanceKm,
                  ),
                );
              }
            }
          }

          // Progress counts the raw batch size (pre-filter) so the number
          // reflects photos inspected, not just new ones resolved.
          totalProcessed += event.photos.length;

          // T5 (ADR-130, M121): only codes NOT in preScanCodes are genuinely new.
          // The guard ensures full-scan and incremental-scan both animate the
          // globe only to new discoveries. Build _DiscoveryEntry with accum data.
          final existingEntryCodes =
              _liveNewEntries.map((e) => e.isoCode).toSet();
          final newEntriesBefore = _liveNewEntries.length;
          for (final entry in batchResult.accum.entries) {
            final code = entry.key;
            if (!preScanCodes.contains(code) &&
                !existingEntryCodes.contains(code)) {
              _liveNewEntries.add(
                _DiscoveryEntry(
                  isoCode: code,
                  photoCount: entry.value.photoCount,
                  firstSeenYear: entry.value.firstSeen?.year,
                  // M181 T1 / M186 T1: prefer an existing curated hero for
                  // this country (from a prior scan) over the raw
                  // first-glimpse photo captured in this batch.
                  representativeAssetId:
                      existingHeroesByCountry[code] ??
                      firstRepresentativeAssetId(batchResult.photoDates, code),
                  heritageSiteNames:
                      whsAccum.values
                          .where((s) => s.countryCode == code)
                          .map((s) => s.name)
                          .toList(),
                ),
              );
            }
          }

          // M358: a light haptic for new countries (throttled, Celebrations
          // mode), then maybe end the first reveal.
          if (_hosted && mounted) {
            _countryHaptics.countriesFound(
              _liveNewEntries.length - newEntriesBefore,
              ref.read(celebrationModeProvider),
            );
            _maybeCollapse();
          }

          // M185 T3: computed once per batch from the incremental state
          // (O(batch size), not O(total photos so far) — see
          // tripsIncludingOpenTail) and reused below for both the live count
          // and the stable-trip replay-event logic.
          final batchTrips = tripsIncludingOpenTail(stableTrips, openRunDates);
          _publishStats(
            ScanProgressSnapshot(
              processed: totalProcessed,
              estimatedTotal: estimatedTotal,
              countries:
                  _liveNewEntries.length + _existingEntriesAtScanStart.length,
              trips: batchTrips.length,
            ),
          );

          if (mounted) {
            setState(() {
              _scanProgress = _ScanProgress(
                processed: totalProcessed,
                countriesFound: _liveNewEntries.length,
                estimatedTotal: estimatedTotal,
              );
              // _liveNewEntries is updated in-place; setState triggers rebuild.
              // Update live heritage count from whsAccum (T2, M123).
              _liveHeritageCount = whsAccum.length;
              // T1, M125: detect country-count achievement unlocks live.
              final totalCountries =
                  _liveNewEntries.length + _existingEntriesAtScanStart.length;
              for (final threshold in _kAchievementThresholds) {
                final id = 'countries_$threshold';
                if (totalCountries >= threshold &&
                    !_achievementsToastedThisScan.contains(id)) {
                  _achievementsToastedThisScan.add(id);
                  _achievementsUnlockedInOrder.add(id);
                }
              }
              // T2, M125: live trip count from in-memory inference.
              _liveTripCount = batchTrips.length;
              // T1, M126/M128: thread heritage sites for colour-coded globe dots.
              _liveHeritageSites = whsAccum.values.toList();
              // M182 T2: heat data — new list reference once per batch (not
              // mutated in place) so GlobeHeatmapData's identity-keyed cache
              // recomputes exactly when there's actually new data, and the
              // expensive KDE pass itself is already capped regardless of
              // input size (GlobeHeatmapData._maxDensityPts).
              // M258: only the legacy in-screen globe shows these; on the
              // home globe (autoStart) the copy of every photo so far, every
              // batch, was pure main-thread cost.
              if (!widget.autoStart) {
                _liveHeatPoints =
                    allPhotoGps
                        .map((g) => PhotoLocation('', g.lat, g.lng))
                        .toList();
              }
            });
          }

          // M132 (redesigned): emit completed trips as replay legs so the live
          // globe replay is structurally identical to the historical replay —
          // every trip in chronological order, not just new countries.
          //
          // Since photos arrive oldest-first (ascending: true in Swift), all
          // trips in batchTrips except the last are "stable" (the scan has
          // moved past them and they won't grow further). The last trip is
          // still open — more photos might extend it.
          final newStableCount =
              batchTrips.length > 1 ? batchTrips.length - 1 : 0;

          for (var i = liveStableTripCount; i < newStableCount; i++) {
            final trip = batchTrips[i];
            final toCode = trip.countryCode;
            final from = liveLastCountry ?? toCode;

            // Year banner when the year changes.
            if (liveEmittedYears.add(trip.startedOn.year)) {
              liveSource.addEvent(YearStartedEvent(year: trip.startedOn.year));
              // M186 T3: equivalent in-screen year chapter card.
              _showYearChapterCard(trip.startedOn.year);
            }

            // Leg: previous country → this country (skip self-loops).
            if (from != toCode) {
              final fromGps =
                  allPhotoGps.where((g) => g.countryCode == from).toList()
                    ..sort((a, b) => b.capturedAt.compareTo(a.capturedAt));
              final toGps =
                  allPhotoGps
                      .where(
                        (g) =>
                            g.countryCode == toCode &&
                            !g.capturedAt.isBefore(trip.startedOn),
                      )
                      .toList()
                    ..sort((a, b) => a.capturedAt.compareTo(b.capturedAt));
              liveSource.addEvent(
                CountryDiscoveredEvent(
                  fromCode: from,
                  toCode: toCode,
                  date: trip.startedOn,
                  fromLat: fromGps.isNotEmpty ? fromGps.first.lat : null,
                  fromLng: fromGps.isNotEmpty ? fromGps.first.lng : null,
                  toLat: toGps.isNotEmpty ? toGps.first.lat : null,
                  toLng: toGps.isNotEmpty ? toGps.first.lng : null,
                  isFirstVisit: liveFirstVisitCodes.add(toCode),
                  toRepresentativeAssetId: repAssetIdFor(toCode),
                ),
              );
            }
            liveLastCountry = toCode;

            // Heritage overlays — deduplicated across batches.
            for (final entry in whsAccum.entries.where(
              (e) => e.value.countryCode == toCode,
            )) {
              if (liveEmittedHeritageSiteIds.add(entry.key)) {
                liveSource.addEvent(
                  HeritageSiteDiscoveredEvent(
                    countryCode: toCode,
                    siteName: entry.value.name,
                    siteType: entry.value.category,
                  ),
                );
                // M186 T4: equivalent in-screen landmark name-drop ribbon.
                _showLandmarkRibbon(entry.value);
              }
            }

            // Achievement overlays: fire when this trip's country tips a new
            // threshold that wasn't already unlocked before the scan.
            liveSeenCountryCodes.add(toCode);
            final nowUnlocked = AchievementEngine.evaluate(
              liveSeenCountryCodes
                  .map(
                    (c) => EffectiveVisitedCountry(
                      countryCode: c,
                      hasPhotoEvidence: true,
                    ),
                  )
                  .toList(),
              tripCount: i + 1,
            );
            final newlyUnlocked = nowUnlocked.difference(
              liveSeenAchievementIds,
            );
            liveSeenAchievementIds = nowUnlocked;
            for (final id in newlyUnlocked) {
              final achievement =
                  kAchievements.where((a) => a.id == id).firstOrNull;
              if (achievement != null) {
                liveSource.addEvent(
                  AchievementUnlockedEvent(
                    achievementId: id,
                    title: achievement.title,
                    subtitle: achievement.description,
                    countryCode: toCode,
                  ),
                );
              }
            }
          }
          liveStableTripCount = newStableCount;

          // Progress update for "Scanning live…" chip.
          liveSource.addEvent(
            ScanProgressUpdatedEvent(processedCount: totalProcessed),
          );
        }
      }

      final inferred =
          accum.entries
              .map(
                (e) => InferredCountryVisit(
                  countryCode: e.key,
                  inferredAt: preScanTimestamp,
                  photoCount: e.value.photoCount,
                  firstSeen: e.value.firstSeen,
                  lastSeen: e.value.lastSeen,
                ),
              )
              .toList();

      // Full scan merges with fresh photo counts; incremental upsert-merges
      // accumulate counts. Neither path deletes countries not found in this run
      // so history from previous scans is always preserved.
      if (_forceFullScan || sinceDate == null) {
        await _repo.mergeFullScanInferred(inferred);
      } else {
        await _repo.saveAllInferred(inferred);
      }
      await _repo.savePhotoDates(allPhotoDates);
      // M56-13: persist pre-scan timestamp (ADR-110).
      // M254: not when the scan was stopped early — photos it never reached
      // would otherwise be skipped by the next incremental scan. What it did
      // find is saved above.
      if (!_cancelled) await _repo.saveLastScanAt(preScanTimestamp);

      // Re-infer all trips from the full photo date history and persist.
      final allDates = await _repo.loadPhotoDates();
      // Load existing GPS before re-inferring so incremental scans do not
      // overwrite previously-stored GPS coordinates with null (ADR-157 fix).
      // On an incremental scan allPhotoGps only contains new photos, so trips
      // not covered by this batch would lose their GPS without this fallback.
      final preScanTrips = await _tripRepo.loadAll();
      // M330: trip ids before this scan, so scan XP rewards only discovery.
      final preScanTripIds = {for (final t in preScanTrips) t.id};
      final existingGps = {
        for (final t in preScanTrips)
          if (t.firstLat != null || t.lastLat != null) t.id: t,
      };
      final rawTrips = inferTrips(allDates);
      // M109: enrich inferred trips with GPS endpoints from scan (ADR-157).
      final withGps = _applyTripGps(rawTrips, allPhotoGps);
      final inferredTrips =
          withGps.map((t) {
            // If this scan batch already provided GPS, use it.
            if (t.firstLat != null || t.lastLat != null) return t;
            // Otherwise preserve previously-stored GPS from the database.
            final prev = existingGps[t.id];
            if (prev == null) return t;
            return TripRecord(
              id: t.id,
              countryCode: t.countryCode,
              startedOn: t.startedOn,
              endedOn: t.endedOn,
              photoCount: t.photoCount,
              isManual: t.isManual,
              firstLat: prev.firstLat,
              firstLng: prev.firstLng,
              lastLat: prev.lastLat,
              lastLng: prev.lastLng,
            );
          }).toList();
      await _tripRepo.upsertAll(inferredTrips);
      await _regionRepo.upsertAll(inferRegionVisits(allDates, inferredTrips));

      // M89: Fire hero image analysis in the background after trips are saved.
      // Fire-and-forget — does not block the scan result screen.
      unawaited(
        HeroAnalysisService(
          repository: HeroImageRepository(ref.read(roavvyDatabaseProvider)),
          channel: HeroAnalysisChannel(),
        ).runForTrips(trips: inferredTrips, photoDateRecords: allDates),
      );

      final effective = await _repo.loadEffective();

      // M119: persist WHS visits and compute newly discovered sites.
      await _heritageRepo.upsertAll(whsAccum.values.toList());
      final newlyDiscoveredHeritageSites =
          whsAccum.values
              .where((s) => !preScanHeritageSiteIds.contains(s.siteId))
              .toList();
      // Invalidate heritage provider so map layer refreshes.
      if (mounted) ref.invalidate(visitedHeritageProvider);

      // Evaluate achievements and persist any newly unlocked ones.
      final priorIds = (await _achievementRepo.loadAll()).toSet();
      final tripCount = (await _tripRepo.loadAll()).length;
      final thisYear = DateTime.now().year;
      final thisYearCount =
          effective.where((v) => v.firstSeen?.year == thisYear).length;
      // M119: pass heritage counts for WHS achievements (ADR-166).
      final heritageCount = await _heritageRepo.loadVisitedCount();
      final heritageByCategory =
          await _heritageRepo.loadVisitedCountByCategory();
      final unlockedIds = AchievementEngine.evaluate(
        effective,
        tripCount: tripCount,
        thisYearCountryCount: thisYearCount,
        heritageCount: heritageCount,
        heritageByCategory: heritageByCategory,
      );
      final newlyUnlockedIds = unlockedIds.difference(priorIds);
      if (newlyUnlockedIds.isNotEmpty) {
        await _achievementRepo.upsertAll(newlyUnlockedIds, preScanTimestamp);
      }

      // Check for newly-unlocked exclusive merch designs (M144, ADR-176).
      // ADR-180: exclusive designs are merch. With commerce off nothing is
      // recorded or announced, so turning commerce on later still notifies.
      if (ref.read(legacyMerchEnabledProvider)) {
        unawaited(_checkExclusiveDesignUnlocks(effective));
      }

      // Flush dirty records to Firestore fire-and-forget (ADR-030).
      final uid = ref.read(currentUidProvider);
      if (uid != null) {
        unawaited(
          _syncService.flushDirty(
            uid,
            _repo,
            achievementRepo: _achievementRepo,
            tripRepo: _tripRepo,
          ),
        );
      }
      // Compute result summary when geotagged photos were found (ADR-024).
      _ScanResult? scanResult;
      if (effective.isNotEmpty) {
        final postScanCodes = effective.map((v) => v.countryCode).toSet();
        final newCodes =
            (postScanCodes.difference(preScanCodes)).toList()..sort();
        scanResult =
            newCodes.isEmpty ? _NothingNew() : _NewCountriesFound(newCodes);
      }

      // M254: the outcome for the result panel, tied to this scan.
      final allCodes = [for (final v in effective) v.countryCode]..sort();
      _pendingResult = JourneyResult(
        kind:
            effective.isEmpty
                ? JourneyResultKind.zero
                : preScanCodes.isEmpty
                ? JourneyResultKind.firstScan
                : scanResult is _NewCountriesFound
                ? JourneyResultKind.newCountries
                : JourneyResultKind.unchanged,
        totalCodes: allCodes,
        newCodes:
            scanResult is _NewCountriesFound ? scanResult.newCodes : const [],
        limitedAccess: _permission == PhotoPermissionStatus.limited,
        stoppedEarly: _stopRequested,
      );
      _publishStats(
        (_statsLatest ?? const ScanProgressSnapshot()).copyWith(
          countries: allCodes.length,
          photosDone: true,
        ),
        now: true,
      );

      if (mounted) {
        setState(() {
          _effectiveVisits = effective;
          _hasCompletedFirstScan = true;
          _lastScanAt = preScanTimestamp;
        });
        ref.invalidate(effectiveVisitsProvider);
        ref.invalidate(tripListProvider); // ADR-081: refresh Journal tab
        ref.invalidate(regionCountProvider); // refresh Stats regions count
        ref.invalidate(countryTripCountsProvider);
        ref.invalidate(earliestVisitYearProvider);

        // Award XP (fire-and-forget). M330: the scan itself earns XP only
        // when it found a new trip or country; a repeat scan earns 0.
        final xpNotifier = ref.read(xpNotifierProvider.notifier);
        final newTripCount =
            inferredTrips.where((t) => !preScanTripIds.contains(t.id)).length;
        final newCountryCount =
            scanResult is _NewCountriesFound ? scanResult.newCodes.length : 0;
        final scanXp = scanXpFor(
          newTripCount: newTripCount,
          newCountryCount: newCountryCount,
        );
        // M360: a finished scan completes the scan quest.
        recordQuestEvent(ref.read, QuestEvent.scanCompleted);
        unawaited(
          xpNotifier.award(
            XpEvent(
              id: '${preScanTimestamp.microsecondsSinceEpoch}-scan',
              reason: XpReason.scanCompleted,
              amount: scanXp,
              awardedAt: preScanTimestamp,
            ),
            source:
                'scan(newTrips=$newTripCount,newCountries=$newCountryCount)',
          ),
        );
        // M355 B6: the summary shows this same per-country amount.
        final countryXp = xpAmountFor(XpReason.newCountry);
        if (scanResult is _NewCountriesFound) {
          for (var i = 0; i < scanResult.newCodes.length; i++) {
            unawaited(
              xpNotifier.award(
                XpEvent(
                  id: '${preScanTimestamp.microsecondsSinceEpoch}-country-$i',
                  reason: XpReason.newCountry,
                  amount: countryXp,
                  awardedAt: preScanTimestamp,
                ),
                source: 'scan:${scanResult.newCodes[i]}',
              ),
            );
          }
        }
        // M343: scan_completed + trip-cycle state (consent-gated).
        unawaited(
          ref
              .read(journeyExperimentTelemetryProvider)
              .onScanCompleted(
                foundNew: newTripCount > 0 || newCountryCount > 0,
              ),
        );
        // M358: the result shows what was actually awarded.
        _xpEarned = (scanXp > 0 ? scanXp : 0) + countryXp * newCountryCount;
        // M330: +100 once per region achievement unlocked by this scan.
        unawaited(
          xpNotifier.awardRegionBonuses(newlyUnlockedIds, source: 'scan').then((
            bonus,
          ) {
            if (bonus > 0 && mounted) {
              setState(() => _xpEarned += bonus);
            }
          }),
        );
        _revealData = ScanRevealData(
          allCodes: [for (final v in effective) v.countryCode],
          newCodes:
              scanResult is _NewCountriesFound ? scanResult.newCodes : const [],
          newTripIds:
              inferredTrips
                  .where((t) => !preScanTripIds.contains(t.id))
                  .map((t) => t.id)
                  .toList(),
          newAchievementIds: newlyUnlockedIds.toList(),
          isFirstImport: preScanCodes.isEmpty,
        );

        // M132: wire the buildSummary factory before marking scan complete.
        // By the time onScanComplete fires (after replay drains), buildSummary
        // is already set.
        if (scanResult is _NewCountriesFound) {
          final newCodesList = scanResult.newCodes;
          final newCodesSet = newCodesList.toSet();
          final newCountries =
              effective
                  .where((v) => newCodesSet.contains(v.countryCode))
                  .toList();
          final newTripIds =
              inferredTrips
                  .where((t) => newCodesSet.contains(t.countryCode))
                  .map((t) => t.id)
                  .toList();
          final heritageNames =
              newlyDiscoveredHeritageSites.map((s) => s.name).toList();
          final achievementIds = newlyUnlockedIds.toList();
          final tripCount = inferredTrips.length;
          buildSummary =
              () => ScanSummaryScreen(
                newCountries: newCountries,
                newAchievementIds: achievementIds,
                newCodes: newCodesList,
                newTripIds: newTripIds,
                newHeritageSiteNames: heritageNames,
                totalTripCount: tripCount,
                isFirstImport: preScanCodes.isEmpty,
                xpPerCountry: countryXp,
                onDone: () {
                  nav.pop(); // pop ScanSummaryScreen
                  if (_hosted) {
                    widget.onScanComplete?.call();
                    widget.onHostedClose?.call();
                    return;
                  }
                  nav.pop(); // pop ScanScreen (opaque:false — stays on stack otherwise, blocks all touches)
                  widget.onScanComplete?.call();
                },
              );
        } else if (scanResult is _NothingNew) {
          final achievementIds = newlyUnlockedIds.toList();
          final tripCount = inferredTrips.length;
          buildSummary =
              () => ScanSummaryScreen(
                newCountries: const [],
                newAchievementIds: achievementIds,
                newCodes: const [],
                lastScanAt: preScanTimestamp,
                totalTripCount: tripCount,
                onDone: () {
                  nav.pop(); // pop ScanSummaryScreen
                  if (_hosted) {
                    widget.onScanComplete?.call();
                    widget.onHostedClose?.call();
                    return;
                  }
                  nav.pop(); // pop ScanScreen (opaque:false — stays on stack otherwise, blocks all touches)
                  widget.onScanComplete?.call();
                },
              );
        }
        // else: effective.isEmpty — no geotagged photos; onScanComplete just pops.
        _highlights = buildSummary;
      }

      // M132: emit any trips that were still "open" (the last trip) when the
      // scan loop finished. Now that scanning is done, all trips are stable.
      // M185 T3: incremental state already reflects the full history — no
      // new dates to extend, just read it one more time.
      final finalTrips = tripsIncludingOpenTail(stableTrips, openRunDates);
      for (var i = liveStableTripCount; i < finalTrips.length; i++) {
        final trip = finalTrips[i];
        final toCode = trip.countryCode;
        final from = liveLastCountry ?? toCode;

        if (liveEmittedYears.add(trip.startedOn.year)) {
          liveSource.addEvent(YearStartedEvent(year: trip.startedOn.year));
        }

        if (from != toCode) {
          final fromGps =
              allPhotoGps.where((g) => g.countryCode == from).toList()
                ..sort((a, b) => b.capturedAt.compareTo(a.capturedAt));
          final toGps =
              allPhotoGps
                  .where(
                    (g) =>
                        g.countryCode == toCode &&
                        !g.capturedAt.isBefore(trip.startedOn),
                  )
                  .toList()
                ..sort((a, b) => a.capturedAt.compareTo(b.capturedAt));
          liveSource.addEvent(
            CountryDiscoveredEvent(
              fromCode: from,
              toCode: toCode,
              date: trip.startedOn,
              fromLat: fromGps.isNotEmpty ? fromGps.first.lat : null,
              fromLng: fromGps.isNotEmpty ? fromGps.first.lng : null,
              toLat: toGps.isNotEmpty ? toGps.first.lat : null,
              toLng: toGps.isNotEmpty ? toGps.first.lng : null,
              isFirstVisit: liveFirstVisitCodes.add(toCode),
              toRepresentativeAssetId: repAssetIdFor(toCode),
            ),
          );
        }
        liveLastCountry = toCode;

        for (final entry in whsAccum.entries.where(
          (e) => e.value.countryCode == toCode,
        )) {
          if (liveEmittedHeritageSiteIds.add(entry.key)) {
            liveSource.addEvent(
              HeritageSiteDiscoveredEvent(
                countryCode: toCode,
                siteName: entry.value.name,
                siteType: entry.value.category,
              ),
            );
          }
        }

        liveSeenCountryCodes.add(toCode);
        final nowUnlocked = AchievementEngine.evaluate(
          liveSeenCountryCodes
              .map(
                (c) => EffectiveVisitedCountry(
                  countryCode: c,
                  hasPhotoEvidence: true,
                ),
              )
              .toList(),
          tripCount: i + 1,
        );
        final newlyUnlocked = nowUnlocked.difference(liveSeenAchievementIds);
        liveSeenAchievementIds = nowUnlocked;
        for (final id in newlyUnlocked) {
          final achievement =
              kAchievements.where((a) => a.id == id).firstOrNull;
          if (achievement != null) {
            liveSource.addEvent(
              AchievementUnlockedEvent(
                achievementId: id,
                title: achievement.title,
                subtitle: achievement.description,
                countryCode: toCode,
              ),
            );
          }
        }
      }

      // M132: signal replay to drain and complete. Must come after buildSummary
      // is set so onScanComplete can push the correct screen.
      liveSource.markScanComplete();
    } catch (e, stack) {
      _crumb('scan ERROR: $e\n$stack');
      if (mounted) {
        setState(() => _error = e.toString());
        // autoStart renders nothing: tear down the overlay and the invisible
        // modal route, otherwise the app appears frozen with no feedback.
        if (widget.autoStart) {
          // M254: a distinct failure result over the (restored) globe,
          // instead of a bare snackbar. Earlier results are untouched.
          ref.read(globeOverlayProvider.notifier).hide();
          ref.read(scanProgressProvider.notifier).state = null;
          setState(() {
            _result = JourneyResult(
              kind: JourneyResultKind.failed,
              totalCodes: [for (final v in _effectiveVisits) v.countryCode],
              errorMessage:
                  "Something went wrong while reading your photos. Your "
                  'earlier results are safe — try scanning again.',
            );
          });
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _scanning = false;
          _scanProgress = null;
          _existingEntriesAtScanStart = const [];
          _liveHeritageCount = 0;
          _liveTripCount = 0;
          _liveHeritageSites = const [];
          _liveHeatPoints = const [];
          _liveMontageQueue.clear();
          _achievementsUnlockedInOrder.clear();
          _achievementsToastedThisScan.clear();
        });
      }
    }
  }

  /// Checks whether any exclusive merch designs just unlocked for the first
  /// time after this scan and fires a local notification (M144, ADR-176).
  ///
  /// Uses [SharedPreferences] key `'exclusive_design_notified_ids'` to ensure
  /// each design notifies the user at most once.
  Future<void> _checkExclusiveDesignUnlocks(
    List<EffectiveVisitedCountry> effective,
  ) async {
    final countryCount = effective.length;
    final continentCount =
        effective
            .map((v) => kCountryContinent[v.countryCode])
            .whereType<String>()
            .toSet()
            .length;
    final ctx = MerchUnlockContext(
      countryCount: countryCount,
      continentCount: continentCount,
    );

    final prefs = await SharedPreferences.getInstance();
    final notifiedIds =
        prefs.getStringList('exclusive_design_notified_ids') ?? [];

    for (final design in kMerchExclusiveDesigns) {
      if (!design.isUnlocked(ctx)) continue;
      if (notifiedIds.contains(design.id)) continue;
      // Newly unlocked — notify once.
      notifiedIds.add(design.id);
      await prefs.setStringList('exclusive_design_notified_ids', notifiedIds);
      await NotificationService.instance.notifyExclusiveDesignUnlocked(
        designLabel: design.label,
      );
      break; // One notification per scan to avoid spam
    }
  }

  /// Country-count thresholds that unlock achievements (T1, M125).
  /// Must stay in sync with [kAchievements] in shared_models.
  static const _kAchievementThresholds = [
    1,
    3,
    5,
    10,
    15,
    20,
    25,
    30,
    40,
    50,
    75,
    100,
    125,
    150,
    195,
  ];

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static String _fmtDate(DateTime dt) {
    final local = dt.toLocal();
    return '${local.day} ${_months[local.month - 1]}';
  }

  Future<void> _openReview() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder:
            (_) => ReviewScreen(
              initialVisits: _effectiveVisits,
              repository: _repo,
              syncService: _syncService,
              uid: ref.read(currentUidProvider),
              achievementRepo: _achievementRepo,
              tripRepo: _tripRepo,
              xpNotifier: ref.read(xpNotifierProvider.notifier),
            ),
      ),
    );
    // Reload after review — ReviewScreen writes its delta on Save.
    final updated = await _repo.loadEffective();
    if (mounted) {
      setState(() => _effectiveVisits = updated);
      ref.invalidate(effectiveVisitsProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    // In autoStart mode, this widget is an invisible orchestrator — the
    // animation is shown via the MainShell overlay (M134).
    if (widget.autoStart) return _buildAutoStartLayer(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan'),
        actions: [
          if (_effectiveVisits.isNotEmpty)
            TextButton(
              onPressed: _openReview,
              child: const Text('Review & Edit'),
            ),
        ],
      ),
      body:
          _loading
              ? const Center(child: CircularProgressIndicator())
              : Padding(
                padding: const EdgeInsets.all(16),
                child:
                    kIsWeb
                        ? _WebFallbackView(effectiveVisits: _effectiveVisits)
                        : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _PermissionPanel(
                              status: _permission,
                              onRequestPermission: _requestPermission,
                              onOpenSettings: _openSettings,
                            ),
                            const SizedBox(height: 12),
                            // Scan mode selector — only visible after the first scan (M122: compact).
                            if (_hasCompletedFirstScan) ...[
                              SegmentedButton<bool>(
                                style: SegmentedButton.styleFrom(
                                  minimumSize: const Size(0, 32),
                                  textStyle:
                                      Theme.of(context).textTheme.labelMedium,
                                ),
                                segments: const [
                                  ButtonSegment(
                                    value: false,
                                    label: Text('New'),
                                    icon: Icon(Icons.update),
                                  ),
                                  ButtonSegment(
                                    value: true,
                                    label: Text('All'),
                                    icon: Icon(Icons.refresh),
                                  ),
                                ],
                                selected: {_forceFullScan},
                                onSelectionChanged:
                                    _scanning
                                        ? null
                                        : (s) => setState(
                                          () => _forceFullScan = s.first,
                                        ),
                              ),
                              if (_lastScanAt != null && !_forceFullScan)
                                Padding(
                                  padding: const EdgeInsets.only(top: 3),
                                  child: Text(
                                    'Last scanned: ${_fmtDate(_lastScanAt!)}',
                                    textAlign: TextAlign.center,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.labelSmall?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.5),
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 8),
                            ],
                            FilledButton.tonal(
                              onPressed:
                                  (_permission?.canScan == true && !_scanning)
                                      ? _scan
                                      : null,
                              child: const Text('Scan my photo library'),
                            ),
                            const SizedBox(height: 12),
                            if (_error != null) _ErrorView(message: _error!),
                            // Scanning pill: shown immediately when scan starts before first batch arrives.
                            if (_scanning &&
                                (_scanProgress?.processed ?? 0) == 0 &&
                                _existingEntriesAtScanStart.isNotEmpty)
                              const _ScanningPill(),
                            // M78: Unified persistent view — globe + country list + stamps always visible
                            // when the user has data. _ScanningView controls its own progress indicator
                            // via isScanning; existingCodes drives pre-population at rest.
                            if (_effectiveVisits.isNotEmpty || _scanning)
                              Expanded(
                                child: _ScanningView(
                                  progress: _scanProgress,
                                  liveNewEntries: List.unmodifiable(
                                    _liveNewEntries,
                                  ),
                                  existingEntries:
                                      _scanning
                                          ? _existingEntriesAtScanStart
                                          : _effectiveVisits
                                              .map(
                                                (v) => _DiscoveryEntry(
                                                  isoCode: v.countryCode,
                                                  photoCount: v.photoCount,
                                                  firstSeenYear:
                                                      v.firstSeen?.year,
                                                ),
                                              )
                                              .toList(),
                                  isScanning: _scanning,
                                  liveHeritageCount: _liveHeritageCount,
                                  achievementsUnlocked: List.unmodifiable(
                                    _achievementsUnlockedInOrder,
                                  ),
                                  liveTripCount: _liveTripCount,
                                  liveHeritageSites: _liveHeritageSites,
                                  liveHeatPoints: _liveHeatPoints,
                                  liveMontageAssetIds: _liveMontageQueue,
                                  liveYearBanner: _liveYearBanner,
                                  liveLandmarkRibbon: _liveLandmarkRibbon,
                                ),
                              )
                            // No data yet paths:
                            else if (_hasCompletedFirstScan) ...[
                              const SizedBox(height: 16),
                              const _EmptyResultsHint(),
                            ] else ...[
                              const SizedBox(height: 16),
                              const _NoScanYetHint(),
                            ],
                          ],
                        ),
              ),
    );
  }
}

class _WebFallbackView extends StatelessWidget {
  const _WebFallbackView({required this.effectiveVisits});
  final List<EffectiveVisitedCountry> effectiveVisits;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.phone_iphone, size: 80, color: Colors.blueGrey),
        const SizedBox(height: 24),
        const Text(
          'Photo Scanning is Mobile Only',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        const Text(
          'To protect your privacy, Roavvy scans your photo metadata directly on your device. This feature is only available in the Roavvy iOS app.',
          style: TextStyle(fontSize: 16, color: Colors.black54),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 32),
        if (effectiveVisits.isNotEmpty) ...[
          const Text(
            'You have travel data synced!',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          const Text(
            'Check your World Map or Achievements tabs to see your history.',
            style: TextStyle(color: Colors.black54),
          ),
        ] else ...[
          const Text(
            'Download Roavvy on your iPhone to get started.',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
        ],
        const SizedBox(height: 48),
        Image.network(
          'https://upload.wikimedia.org/wikipedia/commons/thumb/3/3c/Download_on_the_App_Store_Badge.svg/1200px-Download_on_the_App_Store_Badge.svg.png',
          height: 60,
        ),
      ],
    );
  }
}

// ── Progress ───────────────────────────────────────────────────────────────────

class _ScanProgress {
  const _ScanProgress({
    required this.processed,
    this.countriesFound = 0,
    this.estimatedTotal,
  });
  final int processed;
  final int countriesFound;

  /// Estimated total photo count from [ScanStartedEvent], or null before it
  /// arrives / when the native layer doesn't emit one (M183). Drives the
  /// determinate progress bar and "N of M memories" counter when known.
  final int? estimatedTotal;
}

// ── Discovery entry ────────────────────────────────────────────────────────────

/// A single discovered country with its scan-time metadata.
///
/// Used by [_DiscoveryFeed] to show emotional
/// context (first-visit year, photo count) without requiring callers to
/// look up [CountryAccum] at render time.
class _DiscoveryEntry {
  const _DiscoveryEntry({
    required this.isoCode,
    required this.photoCount,
    this.firstSeenYear,
    this.heritageSiteNames = const [],
    this.representativeAssetId,
  });

  final String isoCode;
  final int photoCount;

  /// Year of first photo evidence (null when unknown or not yet computed).
  final int? firstSeenYear;

  /// Names of newly discovered World Heritage Sites in this country (empty for pre-scan entries).
  final List<String> heritageSiteNames;

  /// PHAsset.localIdentifier of the first geotagged photo seen for this
  /// country during the current scan (M181) — used as the "postcard" photo
  /// for the discovery feed chip and the first-country cinematic backdrop.
  /// Null for pre-scan entries (existing countries never carry one) or when
  /// no photo in this scan for the country had an assetId.
  final String? representativeAssetId;
}

// ── Sub-widgets ────────────────────────────────────────────────────────────────

class _PermissionPanel extends StatelessWidget {
  const _PermissionPanel({
    required this.status,
    required this.onRequestPermission,
    required this.onOpenSettings,
  });

  final PhotoPermissionStatus? status;
  final VoidCallback onRequestPermission;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    if (status == null || status == PhotoPermissionStatus.notDetermined) {
      return _NotDeterminedPanel(onGrant: onRequestPermission);
    }
    return switch (status!) {
      PhotoPermissionStatus.notDetermined => _NotDeterminedPanel(
        onGrant: onRequestPermission,
      ),
      PhotoPermissionStatus.authorized => const SizedBox.shrink(),
      PhotoPermissionStatus.limited => const _LimitedAccessPanel(),
      PhotoPermissionStatus.denied => _DeniedPanel(
        onOpenSettings: onOpenSettings,
      ),
      PhotoPermissionStatus.restricted => const _RestrictedPanel(),
    };
  }
}

class _NotDeterminedPanel extends StatelessWidget {
  const _NotDeterminedPanel({required this.onGrant});
  final VoidCallback onGrant;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Roavvy reads location from your photos to detect visited countries. '
          'Photos never leave your device.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        FilledButton(onPressed: onGrant, child: const Text('Grant Access')),
      ],
    );
  }
}

class _LimitedAccessPanel extends StatelessWidget {
  const _LimitedAccessPanel();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, size: 16, color: Colors.orange.shade700),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Limited access — Roavvy can only see the photos you\'ve '
              'selected. Update in Settings to scan your full library.',
              style: TextStyle(fontSize: 13, color: Colors.orange.shade700),
            ),
          ),
        ],
      ),
    );
  }
}

class _DeniedPanel extends StatelessWidget {
  const _DeniedPanel({required this.onOpenSettings});
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Photo access is required to scan your travel history.',
            style: TextStyle(color: Colors.red.shade700),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: onOpenSettings,
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
  }
}

class _RestrictedPanel extends StatelessWidget {
  const _RestrictedPanel();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        'Access is restricted by your device settings.',
        style: TextStyle(color: Colors.red.shade700),
      ),
    );
  }
}

// ── Celebration level (M122, ADR-169) ─────────────────────────────────────────

enum _CelebrationLevel { micro, medium, full }

// ── _ScanningView (Tasks 146, 147, 148 — M43; M121 emotional rewrite) ─────────

class _ScanningView extends ConsumerStatefulWidget {
  const _ScanningView({
    this.progress,
    this.liveNewEntries = const [],
    this.existingEntries = const [],
    this.isScanning = false,
    this.liveHeritageCount = 0,
    this.achievementsUnlocked = const [],
    this.liveTripCount = 0,
    this.liveHeritageSites = const [],
    this.liveHeatPoints = const [],
    this.liveMontageAssetIds = const [],
    this.liveYearBanner,
    this.liveLandmarkRibbon,
  });

  final _ScanProgress? progress;

  /// Countries found for the first time during this scan.
  /// Updated in real time as each batch is processed. (ADR-083, M121)
  final List<_DiscoveryEntry> liveNewEntries;

  /// Countries already known before this scan started (ADR-130, M121).
  /// Used to pre-populate the globe and discovery feed immediately.
  final List<_DiscoveryEntry> existingEntries;

  /// Whether a scan is currently in progress. Controls progress indicator
  /// and count text visibility — false at rest (M78).
  final bool isScanning;

  /// Number of unique UNESCO heritage sites found so far in this scan (T2, M123).
  final int liveHeritageCount;

  /// Country-count achievement IDs unlocked this scan, in order (T1, M125).
  /// Growing list — [_ScanningViewState] detects new additions via length delta.
  final List<String> achievementsUnlocked;

  /// Live inferred trip count from accumulated photo dates (T2, M125).
  final int liveTripCount;

  /// UNESCO heritage sites discovered so far — full objects for colour-coded
  /// globe dots (cultural=amber, natural=green) and tap-tooltip (M128).
  final List<VisitedHeritageSite> liveHeritageSites;

  /// Live-accumulated photo GPS points for the scan globe's heat map (M182).
  final List<PhotoLocation> liveHeatPoints;

  /// Bounded FIFO of recently-seen geotagged assetIds for the ambient photo
  /// montage (M184).
  final List<String> liveMontageAssetIds;

  /// Year to show on the transient year chapter card, or null when hidden
  /// (M186 T3).
  final int? liveYearBanner;

  /// Heritage site to show on the transient landmark name-drop ribbon, or
  /// null when hidden (M186 T4).
  final VisitedHeritageSite? liveLandmarkRibbon;

  @override
  ConsumerState<_ScanningView> createState() => _ScanningViewState();
}

class _ScanningViewState extends ConsumerState<_ScanningView>
    with TickerProviderStateMixin {
  // ── Audio (M124) ─────────────────────────────────────────────────────────────
  final ScanAudioController _scanAudio = ScanAudioController();

  // ── Confetti ─────────────────────────────────────────────────────────────────
  ConfettiController? _microCtrl;
  ConfettiController? _mediumCtrl;
  ConfettiController? _fullCtrl;
  List<Color> _confettiColors = const [
    Colors.amber,
    Colors.orange,
    Colors.blue,
  ];

  // GlobalKey to trigger globe milestone pulse on major milestones.
  final _globeKey = GlobalKey<_ScanGlobeWidgetState>();

  // ── First-country cinematic ───────────────────────────────────────────────────
  bool _firstCountryCinematicShown = false;
  bool _showCinematic = false;
  double _cinematicOpacity = 0.0;
  _DiscoveryEntry? _cinematicEntry;
  Timer? _cinematicTimer;

  @override
  void initState() {
    super.initState();
    _microCtrl = ConfettiController(
      duration: const Duration(milliseconds: 250),
    );
    _mediumCtrl = ConfettiController(
      duration: const Duration(milliseconds: 450),
    );
    _fullCtrl = ConfettiController(duration: const Duration(milliseconds: 750));
    _scanAudio.preload();
  }

  @override
  void didUpdateWidget(_ScanningView oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.liveNewEntries.length > oldWidget.liveNewEntries.length) {
      final addedEntries = widget.liveNewEntries.sublist(
        oldWidget.liveNewEntries.length,
      );
      final totalAfter =
          widget.liveNewEntries.length + widget.existingEntries.length;

      if (!MediaQuery.disableAnimationsOf(context)) {
        for (final entry in addedEntries) {
          // Flag colours live.
          flagColours(entry.isoCode).then((colors) {
            if (mounted && colors != null)
              setState(() => _confettiColors = colors);
          });

          // First-country cinematic.
          if (!_firstCountryCinematicShown && widget.existingEntries.isEmpty) {
            _firstCountryCinematicShown = true;
            _triggerCinematic(entry);
          }

          // Burst confetti for major milestones.
          final totalBefore = totalAfter - addedEntries.length;
          const majorThresholds = {10, 25, 50};
          for (final t in majorThresholds) {
            if (totalBefore < t && totalAfter >= t) {
              _burstConfetti(_CelebrationLevel.full);
              _globeKey.currentState?.triggerMilestonePulse();
              break;
            }
          }
        }
      }
    }
  }

  // ── M131: Confetti helpers ─────────────────────────────────────────────────────

  void _burstConfetti(_CelebrationLevel level) {
    if (MediaQuery.disableAnimationsOf(context)) return;
    switch (level) {
      case _CelebrationLevel.micro:
        _microCtrl?.play();
      case _CelebrationLevel.medium:
        _mediumCtrl?.play();
      case _CelebrationLevel.full:
        _fullCtrl?.play();
    }
  }

  void _triggerCinematic(_DiscoveryEntry entry) {
    setState(() {
      _cinematicEntry = entry;
      _showCinematic = true;
      _cinematicOpacity = 0.0;
    });
    // Fade in
    Future.delayed(const Duration(milliseconds: 50), () {
      if (mounted) setState(() => _cinematicOpacity = 1.0);
    });
    // Hold then fade out
    _cinematicTimer?.cancel();
    _cinematicTimer = Timer(const Duration(milliseconds: 1950), () {
      if (mounted) setState(() => _cinematicOpacity = 0.0);
      Future.delayed(const Duration(milliseconds: 400), () {
        if (mounted) setState(() => _showCinematic = false);
      });
    });
  }

  @override
  void dispose() {
    _scanAudio.dispose();
    _microCtrl?.dispose();
    _mediumCtrl?.dispose();
    _fullCtrl?.dispose();
    _cinematicTimer?.cancel();
    super.dispose();
  }

  // ── Phase-aware scan header (T1, M121) ────────────────────────────────────────

  Widget _buildScanHeader(ThemeData theme) {
    final progress = widget.progress;
    final processed = progress?.processed ?? 0;
    final countriesFound = progress?.countriesFound ?? 0;
    final estimatedTotal = progress?.estimatedTotal;

    // M183 T3: determinate once the estimate arrives; graceful indeterminate
    // fallback (value: null) otherwise. Capped at 99% until the scan
    // actually finishes \u2014 the estimate can slightly undercount if photos
    // are added mid-scan, and the header disappears entirely on completion
    // (isScanning flips false) so there's no "stuck bar" moment to bridge.
    final hasEstimate = estimatedTotal != null && estimatedTotal > 0;
    final fraction =
        hasEstimate ? (processed / estimatedTotal).clamp(0.0, 0.99) : null;
    final percentComplete = hasEstimate ? processed / estimatedTotal : null;

    String headline;
    if (processed == 0) {
      // M183 T4: distinct warm-up copy for the pre-first-batch gap \u2014 reads
      // as "getting ready" rather than a dead spinner.
      headline = 'Warming up your travel story\u2026';
    } else if (percentComplete != null) {
      // M183 T5: phase thresholds driven by % complete when the estimate is
      // known, so headline pacing scales with library size instead of
      // fixed raw-count thresholds tuned for one typical size.
      if (percentComplete < 0.33) {
        headline = 'Discovering your world\u2026';
      } else if (percentComplete < 0.80) {
        headline = 'Building your travel story\u2026';
      } else {
        headline = 'Almost there\u2026';
      }
    } else if (countriesFound < 3 && processed < 5000) {
      headline = 'Discovering your world\u2026';
    } else if (processed < 15000) {
      headline = 'Building your travel story\u2026';
    } else {
      headline = 'Almost there\u2026';
    }

    final subtitleParts = <String>[];
    if (hasEstimate && processed > 0) {
      // M183 T3: live "N of M memories" counter, comma-formatted.
      subtitleParts.add(
        'Reading ${_ScanStatsBar._fmtN(processed)} of '
        '${_ScanStatsBar._fmtN(estimatedTotal)} memories',
      );
    }
    if (countriesFound > 0) {
      subtitleParts.add(
        '$countriesFound ${countriesFound == 1 ? 'country' : 'countries'} found',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 2,
          child: LinearProgressIndicator(
            value: fraction,
            color: theme.colorScheme.primary,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          headline,
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (subtitleParts.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            subtitleParts.join(' · '),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
        const SizedBox(height: 8),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    // Extract ISO codes for the globe (which only needs codes).
    final liveNewCodes = widget.liveNewEntries.map((e) => e.isoCode).toList();
    final existingCodes = widget.existingEntries.map((e) => e.isoCode).toList();

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Emotional phase header — only during active scan (T1, M121).
            if (widget.isScanning) _buildScanHeader(theme),
            // Live stats bar — countries · continents · heritage (T3, M122/M123).
            _ScanStatsBar(
              liveNewEntries: widget.liveNewEntries,
              existingEntries: widget.existingEntries,
              liveHeritageCount: widget.liveHeritageCount,
              liveTripCount: widget.liveTripCount,
              visible: widget.isScanning,
            ),
            // Ambient photo montage — subtle band, mood not information
            // (M184). Only during active scanning; below the sparse-library
            // threshold or with nothing collected yet it renders nothing.
            if (widget.isScanning) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: _ScanMontage(assetIds: widget.liveMontageAssetIds),
              ),
              const SizedBox(height: 8),
            ],
            // Globe — flexible hero (T2, M121).
            Flexible(
              flex: 55,
              child: _ScanGlobeWidget(
                key: _globeKey,
                liveNewCodes: liveNewCodes,
                existingCodes: existingCodes,
                heritageSites: widget.liveHeritageSites,
                photoLocations: widget.liveHeatPoints,
              ),
            ),
            const SizedBox(height: 8),
            // Discovery feed — replaces split panel (T3/T4, M121).
            Flexible(
              flex: 45,
              child: _DiscoveryFeed(
                liveNewEntries: widget.liveNewEntries,
                existingEntries: widget.existingEntries,
                reduceMotion: reduceMotion,
              ),
            ),
          ],
        ),

        // Confetti — three priority tiers (M122, ADR-169). Skip when reduce-motion enabled.
        if (!reduceMotion) ...[
          if (_microCtrl != null)
            Align(
              alignment: Alignment.topCenter,
              child: ConfettiWidget(
                confettiController: _microCtrl!,
                blastDirectionality: BlastDirectionality.explosive,
                emissionFrequency: 0.25,
                numberOfParticles: 4,
                gravity: 0.35,
                shouldLoop: false,
                createParticlePath: _drawStar,
                colors: _confettiColors,
              ),
            ),
          if (_mediumCtrl != null)
            Align(
              alignment: Alignment.topCenter,
              child: ConfettiWidget(
                confettiController: _mediumCtrl!,
                blastDirectionality: BlastDirectionality.explosive,
                emissionFrequency: 0.4,
                numberOfParticles: 10,
                gravity: 0.3,
                shouldLoop: false,
                createParticlePath: _drawStar,
                colors: _confettiColors,
              ),
            ),
          if (_fullCtrl != null)
            Align(
              alignment: Alignment.topCenter,
              child: ConfettiWidget(
                confettiController: _fullCtrl!,
                blastDirectionality: BlastDirectionality.explosive,
                emissionFrequency: 0.55,
                numberOfParticles: 18,
                gravity: 0.25,
                shouldLoop: false,
                createParticlePath: _drawStar,
                colors: _confettiColors,
              ),
            ),
        ],
        // First-country cinematic overlay (T5, M121).
        if (_showCinematic && _cinematicEntry != null)
          Positioned.fill(
            child: AnimatedOpacity(
              opacity: _cinematicOpacity,
              duration: const Duration(milliseconds: 400),
              child: _FirstCountryCinematic(entry: _cinematicEntry!),
            ),
          ),
        // Year chapter card — brief, low-key, centred (M186 T3).
        if (widget.liveYearBanner != null)
          Positioned.fill(
            child: IgnorePointer(
              child: Center(
                child: _YearChapterCard(
                  year: widget.liveYearBanner!,
                  reduceMotion: reduceMotion,
                ),
              ),
            ),
          ),
        // Landmark name-drop ribbon (M186 T4).
        if (widget.liveLandmarkRibbon != null)
          Positioned(
            bottom: 8,
            left: 8,
            right: 8,
            child: IgnorePointer(
              child: _HeritageTooltip(
                name: "You've been to ${widget.liveLandmarkRibbon!.name}",
                category: widget.liveLandmarkRibbon!.category,
              ),
            ),
          ),
      ],
    );
  }
}

// ── Year chapter card (M186 T3) ─────────────────────────────────────────────────

class _YearChapterCard extends StatelessWidget {
  const _YearChapterCard({required this.year, required this.reduceMotion});

  final int year;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('✈️', style: TextStyle(fontSize: 20)),
          const SizedBox(width: 10),
          Text(
            '$year',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.w300,
              letterSpacing: 1.0,
            ),
          ),
        ],
      ),
    );

    // Reduce-motion: instant text, no fade transition (still auto-dismisses
    // after the same duration via _showYearChapterCard's timer).
    if (reduceMotion) return card;

    return TweenAnimationBuilder<double>(
      key: ValueKey(year),
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
      builder:
          (context, opacity, child) => Opacity(opacity: opacity, child: child),
      child: card,
    );
  }
}

// ── Live scan stats bar (T3, M122/M123) ───────────────────────────────────────

/// Single-line stats row shown only while scanning.
///
/// Format: "14/244 countries · 3/7 continents [· 7/1,157 heritage sites]"
///
/// Fades in when [visible] is true, fades out when false.
class _ScanStatsBar extends StatelessWidget {
  const _ScanStatsBar({
    required this.liveNewEntries,
    required this.existingEntries,
    required this.liveHeritageCount,
    required this.visible,
    this.liveTripCount = 0,
  });

  final List<_DiscoveryEntry> liveNewEntries;
  final List<_DiscoveryEntry> existingEntries;
  final int liveHeritageCount;
  final bool visible;
  final int liveTripCount;

  static const int _totalCountries = 244;
  static const int _totalContinents = 7;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final allEntries = [...existingEntries, ...liveNewEntries];
    final countriesCount = allEntries.length;
    final continentsCount =
        allEntries
            .map((e) => kCountryContinent[e.isoCode])
            .whereType<String>()
            .toSet()
            .length;
    final totalHeritage = WorldHeritageLookupService.totalSiteCount;

    final parts = <String>[
      '$countriesCount/$_totalCountries countries',
      '$continentsCount/$_totalContinents continents',
      if (liveHeritageCount > 0 && totalHeritage > 0)
        '$liveHeritageCount/${_fmtN(totalHeritage)} heritage',
      if (liveTripCount > 0)
        '$liveTripCount ${liveTripCount == 1 ? 'trip' : 'trips'}',
    ];

    final showProgress = liveHeritageCount > 0 && totalHeritage > 0;
    final heritageProgress =
        showProgress ? liveHeritageCount / totalHeritage : 0.0;

    return AnimatedOpacity(
      opacity: visible && countriesCount > 0 ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 200),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              parts.join(' \u00b7 '),
              textAlign: TextAlign.center,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
              ),
            ),
            if (showProgress) ...[
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.0, end: heritageProgress),
                  duration: const Duration(milliseconds: 400),
                  curve: Curves.easeOut,
                  builder:
                      (context, value, _) => LinearProgressIndicator(
                        value: value,
                        minHeight: 3,
                        backgroundColor: theme.colorScheme.onSurface.withValues(
                          alpha: 0.12,
                        ),
                        color: Colors.amber[400],
                        borderRadius: BorderRadius.circular(2),
                      ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Format integer with comma thousands separator (e.g. 1157 → "1,157").
  static String _fmtN(int n) {
    final s = n.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return buf.toString();
  }
}

// ── Scanning pill (T4, ADR-130) ───────────────────────────────────────────────

/// Subtle "Scanning your library…" pill shown immediately when an auto-scan
/// starts (before the first batch arrives). Gives instant visual feedback
/// so the user knows scanning is in progress even before the globe populates.
class _ScanningPill extends StatelessWidget {
  const _ScanningPill();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Scanning your library\u2026',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Discovery toast banner (M121 — enhanced with contextual year) ─────────────

// ── Animated globe for scan-in-progress screen ────────────────────────────────

/// Spinning globe widget shown during scanning.
///
/// When [liveNewCodes] grows by one, the globe smoothly animates to that
/// country's centroid and zooms in so the full country is visible. The newest
/// country is rendered as [CountryVisualState.newlyDiscovered] (bright gold);
/// all previously found countries are [CountryVisualState.visited] (depth gold).
/// A soft pulsing halo sits over the newest country's centroid.
///
/// [existingCodes] are countries known before this scan; they are shown in
/// [CountryVisualState.visited] from the start with no animation (ADR-130).
class _ScanGlobeWidget extends ConsumerStatefulWidget {
  const _ScanGlobeWidget({
    super.key,
    required this.liveNewCodes,
    this.existingCodes = const [],
    this.heritageSites = const [],
    this.photoLocations = const [],
  });
  final List<String> liveNewCodes;

  /// ISO codes already known before this scan. Pre-populate the globe without
  /// triggering travel animations (ADR-130).
  final List<String> existingCodes;

  /// UNESCO sites discovered this scan — used for colour-coded dots and
  /// tap-to-tooltip (M126/M128).
  final List<VisitedHeritageSite> heritageSites;

  /// Live-accumulated photo GPS points for the heat map (M182). A stable
  /// list reference across animation-only rebuilds — only replaced when a
  /// new batch actually adds points — so [GlobeHeatmapData]'s identity-keyed
  /// cache isn't defeated by the idle-spin/pulse repaint cadence.
  final List<PhotoLocation> photoLocations;

  @override
  ConsumerState<_ScanGlobeWidget> createState() => _ScanGlobeWidgetState();
}

class _ScanGlobeWidgetState extends ConsumerState<_ScanGlobeWidget>
    with TickerProviderStateMixin {
  // Current rendered projection.
  GlobeProjection _projection = const GlobeProjection(scale: 1.0);

  // Animation driving globe travel to a new country.
  AnimationController? _travelCtrl;
  Animation<double>? _travelAnim;

  // Animation that zooms back out after arriving at a country.
  AnimationController? _zoomOutCtrl;

  // Slow idle spin when no country update is in flight.
  late final AnimationController _spinCtrl;

  // Pulse halo for the newest country.
  late final AnimationController _pulseCtrl;

  // Gold pulse animation for heritage site dots (M126). Distinct timing from _pulseCtrl.
  late final AnimationController _heritagePulseCtrl;

  // Projection at the start of the last travel animation.
  GlobeProjection _fromProjection = const GlobeProjection(scale: 1.0);
  // Target projection for the current travel animation.
  GlobeProjection _toProjection = const GlobeProjection(scale: 1.0);

  // ISO code of the country currently highlighted (newest).
  String? _highlightedCode;

  // Tap-tooltip state for heritage dots (M128).
  String? _tooltipName;
  String? _tooltipCategory;
  Timer? _tooltipTimer;

  @override
  void initState() {
    super.initState();
    _spinCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 20),
    )..repeat();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _heritagePulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
  }

  /// Triggers a single extra heritage pulse amplitude to mark a P4 major milestone (M130, T6).
  void triggerMilestonePulse() {
    _heritagePulseCtrl.forward(from: 0.0);
  }

  @override
  void didUpdateWidget(_ScanGlobeWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.liveNewCodes.length > oldWidget.liveNewCodes.length) {
      _travelTo(widget.liveNewCodes.last);
    }
  }

  void _travelTo(String code) {
    final centroid = kCountryCentroids[code];
    final targetLat = centroid != null ? centroid.$1 * math.pi / 180.0 : 0.0;
    final targetLng = centroid != null ? centroid.$2 * math.pi / 180.0 : 0.0;

    const zoomInScale = 1.4;
    final departureScale = _projection.scale;

    // Cancel any in-progress zoom-out before starting a new travel.
    _zoomOutCtrl?.dispose();
    _zoomOutCtrl = null;

    _fromProjection = _projection;
    final dLng = _angularDelta(_fromProjection.rotLng, -targetLng);
    // rotLat = +targetLat (positive) centres the country vertically.
    // rotLng targets -targetLng via the shortest arc.
    _toProjection = GlobeProjection(
      rotLat: targetLat,
      rotLng: _fromProjection.rotLng + dLng,
      scale: zoomInScale,
    );

    _travelCtrl?.dispose();
    _travelCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _travelAnim = CurvedAnimation(
      parent: _travelCtrl!,
      curve: Curves.easeInOut,
    );

    _travelCtrl!.addListener(() {
      if (!mounted) return;
      final t = _travelAnim!.value;
      setState(() {
        _projection = GlobeProjection(
          rotLat: _lerpDouble(_fromProjection.rotLat, _toProjection.rotLat, t),
          rotLng: _lerpDouble(_fromProjection.rotLng, _toProjection.rotLng, t),
          scale: _lerpDouble(departureScale, zoomInScale, t),
        );
      });
    });

    _travelCtrl!.addStatusListener((status) {
      if (status != AnimationStatus.completed) return;
      setState(() => _projection = _toProjection);

      // Phase 2: zoom back out to normal scale.
      final lockedLat = _toProjection.rotLat;
      final lockedLng = _toProjection.rotLng;
      _zoomOutCtrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 800),
      );
      final zoomAnim = CurvedAnimation(
        parent: _zoomOutCtrl!,
        curve: Curves.easeOut,
      );
      _zoomOutCtrl!.addListener(() {
        if (!mounted) return;
        setState(() {
          _projection = GlobeProjection(
            rotLat: lockedLat,
            rotLng: lockedLng,
            scale: _lerpDouble(zoomInScale, 1.0, zoomAnim.value),
          );
        });
      });
      _zoomOutCtrl!.addStatusListener((s) {
        if (s == AnimationStatus.completed && mounted) {
          setState(() {
            _projection = GlobeProjection(
              rotLat: lockedLat,
              rotLng: lockedLng,
              scale: 1.0,
            );
          });
        }
      });
      _zoomOutCtrl!.forward();
    });

    setState(() => _highlightedCode = code);
    _travelCtrl!.forward();
  }

  /// Angular delta from [from] to [to], clamped to [−π, π].
  double _angularDelta(double from, double to) {
    var d = to - from;
    while (d > math.pi) {
      d -= 2 * math.pi;
    }
    while (d < -math.pi) {
      d += 2 * math.pi;
    }
    return d;
  }

  double _lerpDouble(double a, double b, double t) => a + (b - a) * t;

  @override
  void dispose() {
    _travelCtrl?.dispose();
    _zoomOutCtrl?.dispose();
    _spinCtrl.dispose();
    _pulseCtrl.dispose();
    _heritagePulseCtrl.dispose();
    _tooltipTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final polygons = ref.watch(polygonsProvider);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    // Build visual states (ADR-130):
    // - existingCodes (known before scan) → visited (muted gold), no animation.
    // - liveNewCodes (found this scan)    → visited, upgraded to newlyDiscovered
    //   for the highlighted (most recent) code.
    final visualStates = <String, CountryVisualState>{};
    for (final code in widget.existingCodes) {
      visualStates[code] = CountryVisualState.visited;
    }
    for (final code in widget.liveNewCodes) {
      visualStates[code] = CountryVisualState.visited;
    }
    if (_highlightedCode != null && _highlightedCode!.isNotEmpty) {
      visualStates[_highlightedCode!] = CountryVisualState.newlyDiscovered;
    }

    // Split heritage sites by category for colour-coded dots (M128).
    final culturalCoords = <(double, double)>[];
    final naturalCoords = <(double, double)>[];
    for (final s in widget.heritageSites) {
      final coord = (s.latitude, s.longitude);
      if (s.category == 'natural') {
        naturalCoords.add(coord);
      } else {
        // 'cultural' and 'mixed' → amber.
        culturalCoords.add(coord);
      }
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final canvasSize = Size(constraints.maxWidth, constraints.maxHeight);

        // M182: computed once per widget rebuild (i.e. once per batch, via
        // the parent's setState) — not on every idle-spin/pulse animation
        // tick below, since _projection.scale (unlike displayProjection,
        // computed per-frame in the AnimatedBuilder) only changes on real
        // zoom. GlobeHeatmapData.of also has its own single-entry cache
        // keyed on list identity + zoom bucket + radius, so even a cheap
        // per-frame call would just hit that cache — this placement simply
        // avoids paying for the lookup at all on every tick.
        final heatmap =
            widget.photoLocations.isEmpty
                ? null
                : GlobeHeatmapData.of(
                  widget.photoLocations,
                  _projection.scale,
                  canvasSize.shortestSide / 2,
                );

        return AnimatedBuilder(
          animation: Listenable.merge([
            _spinCtrl,
            _pulseCtrl,
            _heritagePulseCtrl,
          ]),
          builder: (context, _) {
            final isIdle =
                (_travelCtrl == null || !_travelCtrl!.isAnimating) &&
                (_zoomOutCtrl == null || !_zoomOutCtrl!.isAnimating);
            final displayProjection =
                (isIdle && !reduceMotion)
                    ? GlobeProjection(
                      rotLat: _projection.rotLat,
                      rotLng: _projection.rotLng + _spinCtrl.value * 0.3,
                      scale: _projection.scale,
                    )
                    : _projection;
            final pulseValue = reduceMotion ? 0.0 : _pulseCtrl.value;
            final heritagePulseValue =
                reduceMotion ? 0.0 : _heritagePulseCtrl.value;

            return Stack(
              children: [
                GestureDetector(
                  onTapUp:
                      (details) => _handleGlobeTap(
                        details.localPosition,
                        displayProjection,
                      ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: CustomPaint(
                      painter: GlobePainter(
                        polygons: polygons,
                        visualStates: visualStates,
                        tripCounts: const {},
                        projection: displayProjection,
                        highlightedCode: _highlightedCode,
                        pulseValue: pulseValue,
                        culturalSiteCoords: culturalCoords,
                        naturalSiteCoords: naturalCoords,
                        heritagePulseValue: heritagePulseValue,
                        // Reduce-motion: heat still renders (it's already a
                        // static layer under the gold fills, no pulsing/ramp
                        // of its own — the "smooth ramp" is just the normal
                        // repaint cadence, which reduce-motion already
                        // suppresses via isIdle/spin above).
                        photoHeatmap: heatmap,
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
                if (_tooltipName != null)
                  Positioned(
                    bottom: 8,
                    left: 8,
                    right: 8,
                    child: IgnorePointer(
                      child: _HeritageTooltip(
                        name: _tooltipName!,
                        category: _tooltipCategory ?? '',
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  /// Hit-tests [tapPos] against visible heritage dots. Shows tooltip for the
  /// nearest site within 24 px; auto-dismisses after 3 s.
  void _handleGlobeTap(Offset tapPos, GlobeProjection proj) {
    if (widget.heritageSites.isEmpty) return;

    // We need the render box size to call projection.project.
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    final size = box.size;

    VisitedHeritageSite? nearest;
    double nearestDist = 24.0; // px threshold

    for (final site in widget.heritageSites) {
      final pt = proj.project(site.latitude, site.longitude, size);
      if (pt == null) continue;
      final d = (pt - tapPos).distance;
      if (d < nearestDist) {
        nearestDist = d;
        nearest = site;
      }
    }

    if (nearest == null) {
      setState(() {
        _tooltipName = null;
        _tooltipCategory = null;
      });
      return;
    }

    _tooltipTimer?.cancel();
    setState(() {
      _tooltipName = nearest!.name;
      _tooltipCategory = nearest.category;
    });
    _tooltipTimer = Timer(const Duration(seconds: 3), () {
      if (mounted)
        setState(() {
          _tooltipName = null;
          _tooltipCategory = null;
        });
    });
  }
}

// ── Heritage dot tooltip (M128) ───────────────────────────────────────────────

/// Semi-transparent pill shown at the bottom of the globe when the user taps
/// a heritage dot. Auto-dismissed after 3 seconds.
class _HeritageTooltip extends StatelessWidget {
  const _HeritageTooltip({required this.name, required this.category});

  final String name;
  final String category;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final categoryLabel =
        category == 'natural'
            ? 'Natural'
            : category == 'mixed'
            ? 'Mixed'
            : 'Cultural';
    final categoryColor =
        category == 'natural' ? Colors.green[400]! : Colors.amber[400]!;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.account_balance_outlined, size: 14, color: categoryColor),
          const SizedBox(width: 6),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  'UNESCO $categoryLabel Heritage Site',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: categoryColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Discovery feed (M121 — replaces split panel; M122 — compact chip rows) ─────

/// Vertical list of compact discovery chip rows, newest-first.
///
/// Existing countries (pre-scan) appear immediately as muted rows.
/// New discoveries slide in from the top as they are found (newest-first prepend).
class _DiscoveryFeed extends StatefulWidget {
  const _DiscoveryFeed({
    required this.liveNewEntries,
    required this.existingEntries,
    required this.reduceMotion,
  });

  final List<_DiscoveryEntry> liveNewEntries;
  final List<_DiscoveryEntry> existingEntries;
  final bool reduceMotion;

  @override
  State<_DiscoveryFeed> createState() => _DiscoveryFeedState();
}

class _DiscoveryFeedState extends State<_DiscoveryFeed> {
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void didUpdateWidget(_DiscoveryFeed oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Scroll to top to show newest chip when a new entry arrives.
    if (widget.liveNewEntries.length > oldWidget.liveNewEntries.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollCtrl.hasClients &&
            _scrollCtrl.position.minScrollExtent == 0) {
          _scrollCtrl.animateTo(
            0,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Newest-first: live new entries reversed, then existing entries reversed.
    final newReversed = widget.liveNewEntries.reversed.toList();
    final existingReversed = widget.existingEntries.reversed.toList();
    final allItems = [...newReversed, ...existingReversed];

    if (allItems.isEmpty) {
      return Center(
        child: Text(
          'Countries will appear here\u2026',
          style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
          textAlign: TextAlign.center,
        ),
      );
    }

    final newestCode =
        widget.liveNewEntries.isNotEmpty
            ? widget.liveNewEntries.last.isoCode
            : null;
    final newCodes = widget.liveNewEntries.map((e) => e.isoCode).toSet();

    return ListView.builder(
      controller: _scrollCtrl,
      itemCount: allItems.length,
      itemExtent: 40,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      itemBuilder: (context, index) {
        final entry = allItems[index];
        final isNew = newCodes.contains(entry.isoCode);
        return _DiscoveryChip(
          key: ValueKey(entry.isoCode),
          entry: entry,
          isNew: isNew,
          isNewest: entry.isoCode == newestCode,
          reduceMotion: widget.reduceMotion,
        );
      },
    );
  }
}

// ── Throttled photo thumbnail loading (M181 T2) ────────────────────────────────

/// Caps concurrent thumbnail loads across the scan screen so PhotoKit I/O
/// never contends with the scan isolate. A single batch can discover many
/// countries at once — their postcard photos load through this shared queue
/// rather than all firing simultaneously.
class _ThumbnailLoadQueue {
  _ThumbnailLoadQueue._();
  static final instance = _ThumbnailLoadQueue._();

  static const int _maxConcurrent = 3;
  int _active = 0;
  final List<Completer<void>> _waiting = [];

  Future<T> run<T>(Future<T> Function() task) async {
    if (_active >= _maxConcurrent) {
      final completer = Completer<void>();
      _waiting.add(completer);
      await completer.future;
    }
    _active++;
    try {
      return await task();
    } finally {
      _active--;
      if (_waiting.isNotEmpty) {
        _waiting.removeAt(0).complete();
      }
    }
  }
}

/// Small photo thumbnail loaded on demand from a local PHAsset, throttled via
/// [_ThumbnailLoadQueue]. Shows [fallback] (typically the flag emoji or a
/// transparent placeholder) while loading and on any failure — iCloud-only,
/// deleted, or permission-denied assets all degrade gracefully, matching the
/// existing [HeroImageView] fallback contract (M181, ADR-135).
class _ScanPhotoThumbnail extends StatefulWidget {
  const _ScanPhotoThumbnail({
    required this.assetId,
    required this.fallback,
    this.fetchSize = 84,
    this.width = 28.0,
    this.height = 28.0,
    this.borderRadius = 6.0,
    this.fit = BoxFit.cover,
  });

  /// PHAsset.localIdentifier. Null → shows [fallback] immediately, no load.
  final String? assetId;

  final Widget fallback;

  /// Requested PhotoKit thumbnail resolution in pixels (square) — independent
  /// of the rendered [width]/[height] so a full-bleed backdrop can request a
  /// much larger decode than a small chip without distorting either.
  final int fetchSize;
  final double width;
  final double height;
  final double borderRadius;
  final BoxFit fit;

  @override
  State<_ScanPhotoThumbnail> createState() => _ScanPhotoThumbnailState();
}

class _ScanPhotoThumbnailState extends State<_ScanPhotoThumbnail> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_ScanPhotoThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.assetId != widget.assetId) {
      _bytes = null;
      _load();
    }
  }

  Future<void> _load() async {
    final assetId = widget.assetId;
    if (assetId == null) return;
    try {
      final bytes = await _ThumbnailLoadQueue.instance.run(() async {
        final entity = await AssetEntity.fromId(assetId);
        return entity?.thumbnailDataWithOption(
          ThumbnailOption.ios(
            size: ThumbnailSize.square(widget.fetchSize),
            deliveryMode: DeliveryMode.opportunistic,
            resizeMode: ResizeMode.exact,
            resizeContentMode: ResizeContentMode.fill,
          ),
        );
      });
      if (!mounted) return;
      setState(() => _bytes = bytes);
    } catch (_) {
      // Swallow — _bytes stays null, fallback renders (iCloud-only, deleted,
      // or permission-denied assets all resolve here).
    }
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child:
            _bytes != null
                ? Image.memory(_bytes!, fit: widget.fit, gaplessPlayback: true)
                : widget.fallback,
      ),
    );
  }
}

// ── Ambient photo montage (M184) ────────────────────────────────────────────────

/// Slow ambient crossfade of recently-seen photos as the scan streams past —
/// a low-opacity band that gives the wait a "these are the memories we're
/// reading" mood, distinct from the per-country postcards in the discovery
/// feed. Shares [_ScanPhotoThumbnail]'s throttled load queue.
class _ScanMontage extends StatefulWidget {
  const _ScanMontage({required this.assetIds});

  /// Bounded FIFO of recent geotagged assetIds (see [extendMontageQueue]) —
  /// the montage cycles through these at roughly 1/second.
  final List<String> assetIds;

  @override
  State<_ScanMontage> createState() => _ScanMontageState();
}

class _ScanMontageState extends State<_ScanMontage>
    with SingleTickerProviderStateMixin {
  /// Below this many collected photos, a cycling montage would just repeat
  /// the same 1-2 images in a loop — reads as broken, not ambient (T3).
  static const int _sparseThreshold = 3;
  static const Duration _advanceInterval = Duration(seconds: 1);

  // Captured once at mount — reduce-motion toggling mid-scan isn't handled
  // live, matching this file's existing convention (e.g. GlobeReplayWidget).
  late final bool _reduceMotion;
  Timer? _advanceTimer;
  int _index = 0;
  AnimationController? _kenBurnsCtrl;

  @override
  void initState() {
    super.initState();
    _reduceMotion =
        WidgetsBinding
            .instance
            .platformDispatcher
            .accessibilityFeatures
            .reduceMotion;
    if (!_reduceMotion) {
      // Slow continuous drift rather than restarting per-image — a ~1s hold
      // is too short for its own noticeable Ken-Burns arc.
      _kenBurnsCtrl = AnimationController(
        vsync: this,
        duration: const Duration(seconds: 8),
      )..repeat(reverse: true);
      _maybeStartTimer();
    }
  }

  @override
  void didUpdateWidget(_ScanMontage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_reduceMotion) _maybeStartTimer();
    // The FIFO trims from the front as new photos arrive — keep the index
    // in range rather than pointing past the end.
    if (_index >= widget.assetIds.length) {
      _index = widget.assetIds.isEmpty ? 0 : widget.assetIds.length - 1;
    }
  }

  void _maybeStartTimer() {
    if (_advanceTimer != null) return;
    if (widget.assetIds.length < _sparseThreshold) return;
    _advanceTimer = Timer.periodic(_advanceInterval, (_) {
      if (!mounted || widget.assetIds.isEmpty) return;
      setState(() => _index = (_index + 1) % widget.assetIds.length);
    });
  }

  @override
  void dispose() {
    _advanceTimer?.cancel();
    _kenBurnsCtrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.assetIds.length < _sparseThreshold) {
      return const SizedBox.shrink();
    }

    final assetId =
        widget.assetIds[_index.clamp(0, widget.assetIds.length - 1)];

    Widget image = _ScanPhotoThumbnail(
      assetId: assetId,
      fetchSize: 400,
      width: double.infinity,
      height: double.infinity,
      borderRadius: 0,
      fit: BoxFit.cover,
      fallback: const SizedBox.shrink(),
    );

    final kenBurnsCtrl = _kenBurnsCtrl;
    if (kenBurnsCtrl != null) {
      image = AnimatedBuilder(
        animation: kenBurnsCtrl,
        builder:
            (context, child) => Transform.scale(
              scale: 1.0 + kenBurnsCtrl.value * 0.04,
              child: child,
            ),
        child: image,
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: 64,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _reduceMotion
                ? image
                : AnimatedSwitcher(
                  duration: const Duration(milliseconds: 600),
                  child: KeyedSubtree(key: ValueKey(assetId), child: image),
                ),
            // Dark scrim — ambient mood, never competes with the globe or
            // headline copy above it.
            const ColoredBox(color: Color(0x73000000)),
          ],
        ),
      ),
    );
  }
}

// ── Discovery chip (M122 — compact row replacing M121 card) ───────────────────

class _DiscoveryChip extends StatefulWidget {
  const _DiscoveryChip({
    super.key,
    required this.entry,
    required this.isNew,
    required this.isNewest,
    required this.reduceMotion,
  });

  final _DiscoveryEntry entry;
  final bool isNew;
  final bool isNewest;
  final bool reduceMotion;

  @override
  State<_DiscoveryChip> createState() => _DiscoveryChipState();
}

class _DiscoveryChipState extends State<_DiscoveryChip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration:
          widget.reduceMotion || !widget.isNew
              ? Duration.zero
              : const Duration(milliseconds: 200),
    );
    _opacity = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
    // Slide in from above (newest-first list, new items prepend at top).
    _slide = Tween<Offset>(
      begin: const Offset(0, -0.5),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entry = widget.entry;
    final flag = _flagEmoji(entry.isoCode);
    final name = kCountryNames[entry.isoCode] ?? entry.isoCode;
    final textColor =
        widget.isNew
            ? theme.colorScheme.onSurface
            : theme.colorScheme.onSurface.withValues(alpha: 0.4);

    final chip = Row(
      children: [
        // Left accent bar for newest entry.
        if (widget.isNewest)
          Container(
            width: 2,
            height: 24,
            margin: const EdgeInsets.only(right: 6),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary,
              borderRadius: BorderRadius.circular(1),
            ),
          )
        else
          const SizedBox(width: 8),
        // Postcard thumbnail — flag emoji fallback while loading/failed
        // (M181 T3).
        _ScanPhotoThumbnail(
          assetId: entry.representativeAssetId,
          width: 26,
          height: 26,
          borderRadius: 5,
          fallback: Center(
            child: Text(flag, style: const TextStyle(fontSize: 16)),
          ),
        ),
        const SizedBox(width: 8),
        // Country name.
        Expanded(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
        ),
        // Year label (if known).
        if (entry.firstSeenYear != null) ...[
          const SizedBox(width: 4),
          Text(
            _yearLabel(entry.firstSeenYear!),
            style: theme.textTheme.labelSmall?.copyWith(
              color: textColor.withValues(alpha: widget.isNew ? 0.7 : 0.6),
            ),
          ),
        ],
        // Heritage badge.
        if (entry.heritageSiteNames.isNotEmpty) ...[
          const SizedBox(width: 4),
          const Text('🏛', style: TextStyle(fontSize: 10)),
        ],
        // Photo count.
        if (entry.photoCount > 0) ...[
          const SizedBox(width: 6),
          Text(
            '${entry.photoCount}',
            style: theme.textTheme.labelSmall?.copyWith(
              color: textColor.withValues(alpha: widget.isNew ? 0.55 : 0.4),
            ),
          ),
          const SizedBox(width: 4),
        ] else
          const SizedBox(width: 8),
      ],
    );

    if (!widget.isNew || widget.reduceMotion) return chip;

    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(position: _slide, child: chip),
    );
  }

  static String _yearLabel(int year) {
    final now = DateTime.now().year;
    if (year == now) return 'This year';
    return 'Since $year';
  }
}

// ── First-country cinematic overlay (M121) ────────────────────────────────────

class _FirstCountryCinematic extends StatelessWidget {
  const _FirstCountryCinematic({required this.entry});

  final _DiscoveryEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final flag = _flagEmoji(entry.isoCode);
    final name = kCountryNames[entry.isoCode] ?? entry.isoCode;
    final assetId = entry.representativeAssetId;

    return Stack(
      fit: StackFit.expand,
      children: [
        // Photo backdrop (M181 T4) — falls back to a plain dark tile when no
        // photo was captured for this country in the scan. Reduce-motion
        // needs no special handling here: the image renders statically
        // either way, only the surrounding entrance transition animates.
        if (assetId != null)
          Opacity(
            opacity: 0.85,
            child: _ScanPhotoThumbnail(
              assetId: assetId,
              fetchSize: 1200,
              width: double.infinity,
              height: double.infinity,
              borderRadius: 0,
              fit: BoxFit.cover,
              fallback: const SizedBox.shrink(),
            ),
          ),
        // Dark scrim so the headline stays legible over a photo backdrop —
        // heavier when there's no photo (matches the original solid look).
        IgnorePointer(
          child: Container(
            color: Colors.black.withValues(
              alpha: assetId != null ? 0.55 : 0.75,
            ),
          ),
        ),
        Container(
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Welcome to your world.',
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w300,
                  letterSpacing: 0.5,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              Text(flag, style: const TextStyle(fontSize: 56)),
              const SizedBox(height: 12),
              Text(
                name,
                style: theme.textTheme.headlineMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 5-pointed star particle path for confetti.
Path _drawStar(Size size) {
  const n = 5;
  final cx = size.width / 2;
  final cy = size.height / 2;
  final outer = size.width / 2;
  final inner = outer * 0.4;
  final path = Path();
  for (var i = 0; i < n * 2; i++) {
    final r = i.isEven ? outer : inner;
    final angle = (i * math.pi / n) - math.pi / 2;
    final x = cx + r * math.cos(angle);
    final y = cy + r * math.sin(angle);
    if (i == 0) {
      path.moveTo(x, y);
    } else {
      path.lineTo(x, y);
    }
  }
  path.close();
  return path;
}

/// Returns the Unicode flag emoji for a 2-letter ISO country code.
String _flagEmoji(String code) {
  const base = 0x1F1E6 - 0x41;
  return String.fromCharCode(base + code.codeUnitAt(0)) +
      String.fromCharCode(base + code.codeUnitAt(1));
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(message, style: TextStyle(color: Colors.red.shade700)),
    );
  }
}

class _NoScanYetHint extends StatelessWidget {
  const _NoScanYetHint();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Your travel story is waiting.',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Tap "Scan my photos" to discover the countries hidden in your photo library.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: Colors.grey),
            ),
            const SizedBox(height: 8),
            Text(
              'Photos never leave your device.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: Colors.grey.shade400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyResultsHint extends StatelessWidget {
  const _EmptyResultsHint();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'No travel photos found yet.',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Make sure Location is enabled on your camera and try scanning again — '
              'or add countries manually using Review & Edit.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}

/// A compact pill button over the globe (M254: Skip / Stop during a scan).
class _ScanControlButton extends StatelessWidget {
  const _ScanControlButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.tonal(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: Colors.black54,
      foregroundColor: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      minimumSize: const Size(0, 36),
    ),
    child: Text(label, style: const TextStyle(fontSize: 13)),
  );
}
