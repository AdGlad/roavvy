import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:shared_models/shared_models.dart' show DailyChallengeProgress;

part 'roavvy_database.g.dart';

/// Singleton metadata table — always at most one row (id = 1).
///
/// Stores [lastScanAt] so the scan pipeline can pass an incremental
/// `sinceDate` predicate to the Swift bridge (ADR-012, ADR-022).
///
/// [bootstrapCompletedAt] is set the first time the existing-user bootstrap
/// runs (ADR-048). Null means bootstrap has not yet executed.
///
/// [hasSeenOnboardingAt] is set when the user completes or skips onboarding
/// (ADR-053). Null means onboarding has not yet been seen.
@DataClassName('ScanMetadataRow')
class ScanMetadata extends Table {
  IntColumn get id => integer()();
  TextColumn get lastScanAt => text().nullable()();
  TextColumn get bootstrapCompletedAt => text().nullable()();
  TextColumn get hasSeenOnboardingAt => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Stores one row per country from the scan pipeline.
///
/// Upserted after each scan run: [photoCount] accumulates, [firstSeen] keeps
/// the earliest value and [lastSeen] keeps the latest.
/// [isDirty] is 1 until the row has been successfully synced to Firestore.
@DataClassName('InferredVisitRow')
class InferredCountryVisits extends Table {
  TextColumn get countryCode => text()();
  DateTimeColumn get inferredAt => dateTime()();
  IntColumn get photoCount => integer()();
  DateTimeColumn get firstSeen => dateTime().nullable()();
  DateTimeColumn get lastSeen => dateTime().nullable()();
  IntColumn get isDirty => integer().withDefault(const Constant(1))();
  TextColumn get syncedAt => text().nullable()();

  @override
  Set<Column> get primaryKey => {countryCode};
}

/// Stores countries the user has explicitly added via the review screen.
///
/// Adding a country also deletes any matching row in [UserRemovedCountries]
/// ("un-delete" semantics per ADR-006).
/// [isDirty] is 1 until the row has been successfully synced to Firestore.
@DataClassName('AddedCountryRow')
class UserAddedCountries extends Table {
  TextColumn get countryCode => text()();
  DateTimeColumn get addedAt => dateTime()();
  IntColumn get isDirty => integer().withDefault(const Constant(1))();
  TextColumn get syncedAt => text().nullable()();

  @override
  Set<Column> get primaryKey => {countryCode};
}

/// Permanent tombstones: "I did not visit here."
///
/// Suppresses any [InferredCountryVisits] or [UserAddedCountries] row for the
/// same code — including future scan results — until the user explicitly
/// re-adds it.
/// [isDirty] is 1 until the row has been successfully synced to Firestore.
@DataClassName('RemovedCountryRow')
class UserRemovedCountries extends Table {
  TextColumn get countryCode => text()();
  DateTimeColumn get removedAt => dateTime()();
  IntColumn get isDirty => integer().withDefault(const Constant(1))();
  TextColumn get syncedAt => text().nullable()();

  @override
  Set<Column> get primaryKey => {countryCode};
}

/// Stores one row per unlocked achievement.
///
/// [achievementId] matches an [Achievement.id] from [kAchievements].
/// [unlockedAt] is the UTC timestamp when the achievement was first earned.
/// [isDirty] is 1 until the row has been successfully synced to Firestore.
/// Achievements are never cleared by [VisitRepository.clearAll] (ADR-036).
@DataClassName('UnlockedAchievementRow')
class UnlockedAchievements extends Table {
  TextColumn get achievementId => text()();
  DateTimeColumn get unlockedAt => dateTime()();
  IntColumn get isDirty => integer().withDefault(const Constant(1))();
  DateTimeColumn get syncedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {achievementId};
}

/// Singleton table storing the user's stable share token (ADR-041).
///
/// Always at most one row (id = 1). Never deleted by
/// [VisitRepository.clearAll] so that previously shared URLs remain valid
/// after the user resets their travel history.
@DataClassName('ShareTokenRow')
class ShareTokens extends Table {
  IntColumn get id => integer()();
  TextColumn get token => text()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Stores one row per (trip × region) pair.
///
/// Populated by the scan pipeline after trip inference runs. One row per
/// ISO 3166-2 region code that appears in a trip's photo set.
///
/// Composite primary key `{tripId, regionCode}` allows a single trip to span
/// multiple regions (e.g. a US road trip through CA, NV, and AZ).
///
/// [isDirty] is 1 until the row has been successfully synced to Firestore
/// (sync not implemented until a future milestone — ADR-051).
@DataClassName('RegionVisitRow')
class RegionVisits extends Table {
  TextColumn get tripId => text()();
  TextColumn get regionCode => text()();
  TextColumn get countryCode => text()();
  DateTimeColumn get firstSeen => dateTime()();
  DateTimeColumn get lastSeen => dateTime()();
  IntColumn get photoCount => integer().withDefault(const Constant(0))();
  IntColumn get isDirty => integer().withDefault(const Constant(1))();
  TextColumn get syncedAt => text().nullable()();

  @override
  Set<Column> get primaryKey => {tripId, regionCode};
}

/// Per-photo country + timestamp records (ADR-048).
///
/// One row per geotagged photo; populated during scanning.
/// Composite primary key `{countryCode, capturedAt}` prevents duplicate rows
/// on incremental re-scans.
///
/// Stores [countryCode], [capturedAt], optional [regionCode], and optional
/// [assetId] — no GPS coordinates (ADR-002).
/// Used by the trip inference engine to cluster photos into trips.
@DataClassName('PhotoDateRow')
class PhotoDateRecords extends Table {
  TextColumn get countryCode => text()();
  DateTimeColumn get capturedAt => dateTime()();

  /// ISO 3166-2 region code resolved during scanning. Null when the coordinate
  /// falls in open water, a micro-state with no admin1 divisions, or for rows
  /// created before schema v7.
  TextColumn get regionCode => text().nullable()();

  /// PHAsset.localIdentifier — opaque on-device UUID (ADR-060).
  /// Stored locally for photo gallery access; never written to Firestore.
  /// Null for rows created before schema v9.
  TextColumn get assetId => text().nullable()();

  @override
  Set<Column> get primaryKey => {countryCode, capturedAt};
}

/// Hero image candidates for each trip (M89, ADR-134).
///
/// One row per candidate (rank 1-3) per trip. rank=1 is the selected hero;
/// rank=-1 is a tombstone (asset no longer available on device).
///
/// [assetId] is a PHAsset.localIdentifier — stored locally only, never
/// written to Firestore (extends ADR-002, ADR-060).
///
/// Array fields (activity, mood, subjects) are stored as JSON strings.
@DataClassName('HeroImageRow')
class HeroImages extends Table {
  /// `"hero_{tripId}"` for rank-1; `"hero_{tripId}_2"` / `"_3"` for candidates.
  TextColumn get id => text()();
  TextColumn get assetId => text()();
  TextColumn get tripId => text()();
  TextColumn get countryCode => text()();

  /// UTC milliseconds since epoch.
  IntColumn get capturedAt => integer()();

  /// Roavvy vocabulary labels (nullable — labelling may not have run yet).
  TextColumn get primaryScene => text().nullable()();
  TextColumn get secondaryScene => text().nullable()();

  /// JSON arrays, e.g. '["boat"]'. Null when empty.
  TextColumn get activity => text().nullable()();
  TextColumn get mood => text().nullable()();
  TextColumn get subjects => text().nullable()();
  TextColumn get landmark => text().nullable()();

  RealColumn get labelConfidence => real().withDefault(const Constant(0.0))();
  RealColumn get qualityScore => real().withDefault(const Constant(0.0))();
  RealColumn get heroScore => real().withDefault(const Constant(0.0))();

  /// 1 = selected hero, 2-3 = candidates, -1 = tombstone.
  IntColumn get rank => integer().withDefault(const Constant(1))();

  /// 1 = user explicitly chose this image; never overwritten by auto-analysis.
  IntColumn get isUserSelected => integer().withDefault(const Constant(0))();

  /// Device-local cache path for a persisted thumbnail; never synced.
  TextColumn get thumbnailLocalPath => text().nullable()();

  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// XP award events (M22 / ADR-068).
///
/// One row per award. Used by [XpNotifier] to compute total XP and level.
/// Never deleted by [VisitRepository.clearAll] — XP is not part of travel
/// history and should survive a history reset.
@DataClassName('XpEventRow')
class XpEvents extends Table {
  /// UUID v4 identifier.
  TextColumn get id => text()();

  /// XpReason enum value stored as its name string.
  TextColumn get reason => text()();

  IntColumn get amount => integer()();
  DateTimeColumn get awardedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Stores one row per trip (inferred or manual).
///
/// **Identity (ADR-047):**
/// - Inferred: `id = "${countryCode}_${startedOn.toIso8601String()}"`
/// - Manual:   `id = "manual_${8-char random hex}"`
///
/// [isDirty] is 1 until the row has been successfully synced to Firestore.
@DataClassName('TripRow')
class Trips extends Table {
  TextColumn get id => text()();
  TextColumn get countryCode => text()();
  DateTimeColumn get startedOn => dateTime()();
  DateTimeColumn get endedOn => dateTime()();
  IntColumn get photoCount => integer()();

  /// 1 = manually created/edited; 0 = inferred from photos.
  IntColumn get isManual => integer().withDefault(const Constant(0))();
  IntColumn get isDirty => integer().withDefault(const Constant(1))();
  TextColumn get syncedAt => text().nullable()();

  /// GPS of the first geotagged photo in this trip (ADR-157). Null when
  /// unavailable (manual trips, pre-v12 data, or photos without GPS).
  /// Never synced to Firestore — on-device only.
  RealColumn get firstLat => real().nullable()();
  RealColumn get firstLng => real().nullable()();

  /// GPS of the last geotagged photo in this trip (ADR-157).
  RealColumn get lastLat => real().nullable()();
  RealColumn get lastLng => real().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Local progress state for the Daily Heritage Challenge (M133).
///
/// One row per UTC date (`YYYY-MM-DD`). Tracks clues revealed, wrong guesses,
/// and solved state. Never synced to Firestore — private per-device state
/// (ADR-002). The server-side challenge document is read from the top-level
/// `daily_challenge/{date}` Firestore collection.
@DataClassName('DailyChallengeProgressRow')
class DailyChallengeProgressTable extends Table {
  /// UTC date string `YYYY-MM-DD`. Primary key.
  TextColumn get date => text()();

  /// Matches [WorldHeritageSite.siteId] in the bundled whs_sites.json.
  TextColumn get siteId => text()();

  /// Number of clues revealed so far (1–5). Starts at 1.
  IntColumn get cluesRevealed => integer().withDefault(const Constant(1))();

  /// JSON-encoded list of wrong guess strings. e.g. `'["Taj Mahal","Agra"]'`.
  TextColumn get guesses => text().withDefault(const Constant('[]'))();

  /// 1 if the user has correctly identified the site, 0 otherwise.
  IntColumn get solved => integer().withDefault(const Constant(0))();

  /// Which clue index (1–5) was showing when the user solved. Null until solved.
  IntColumn get solvedAtClue => integer().nullable()();

  /// 1 if the user exhausted all 5 guesses without solving, 0 otherwise.
  IntColumn get failed => integer().withDefault(const Constant(0))();

  /// Clues revealed by hand (M371 H3). Before v17 these were empty `''`
  /// entries in [guesses]; the v17 migration moves them here.
  IntColumn get reveals => integer().withDefault(const Constant(0))();

  /// 1 when this past day is played from the practice archive (M377), 0 for
  /// the day's own daily game. Practice never counts for the streak.
  IntColumn get practice => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {date};
}

/// Aggregate challenge stats per UTC date (M135).
///
/// One row per day the user played. Used to compute streaks and averages.
/// Never synced to Firestore (ADR-002).
@DataClassName('ChallengeStatsRow')
class ChallengeStatsTable extends Table {
  /// UTC date `YYYY-MM-DD`. Primary key.
  TextColumn get date => text()();

  /// Matches [WorldHeritageSite.siteId].
  TextColumn get siteId => text()();

  /// 1 if the user solved the challenge, 0 otherwise.
  IntColumn get solved => integer().withDefault(const Constant(0))();

  /// Number of wrong guesses used (0–5).
  IntColumn get guessesUsed => integer().withDefault(const Constant(0))();

  /// Number of clues revealed (1–5).
  IntColumn get cluesUsed => integer().withDefault(const Constant(1))();

  /// Seconds elapsed from game open to solve/fail. 0 if not tracked.
  IntColumn get durationSecs => integer().withDefault(const Constant(0))();

  /// 1 when the day was finished in the practice archive (M377). Practice
  /// rows are stamps and practice stats, never streak or win-rate rows.
  IntColumn get practice => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {date};
}

/// Stores one row per visited UNESCO World Heritage Site (M119, ADR-163).
///
/// Primary key is [siteId] (UNESCO `id_no` as a string) so each site appears
/// exactly once regardless of how many photos matched it or from how many
/// member countries a transboundary site was discovered.
///
/// [confidence] is the strongest match level ever observed: `"strong"` (≤ 2 km)
/// or `"nearby"` (≤ 10 km). (ADR-165)
///
/// Never synced to Firestore in MVP — local-only.
/// GPS coordinate cache for geotagged photos (M155, ADR-160).
///
/// ADR-002 discards lat/lng after country-code resolution during scanning.
/// This table stores them back after a one-time background fetch via
/// [PhotoGpsFetchService], so map thumbnails can be placed at exact locations.
///
/// Only photos whose [AssetEntity] exposes non-null lat/lng are stored.
@DataClassName('PhotoGpsCacheRow')
class PhotoGpsCache extends Table {
  TextColumn get assetId => text()();
  RealColumn get lat => real()();
  RealColumn get lng => real()();

  @override
  Set<Column> get primaryKey => {assetId};
}

@DataClassName('VisitedHeritageSiteRow')
class VisitedHeritageSites extends Table {
  TextColumn get siteId => text()();
  TextColumn get name => text()();
  TextColumn get countryCode => text()();
  TextColumn get category => text()();
  RealColumn get latitude => real()();
  RealColumn get longitude => real()();
  IntColumn get inscriptionYear => integer().withDefault(const Constant(0))();
  DateTimeColumn get firstSeen => dateTime()();
  DateTimeColumn get lastSeen => dateTime()();
  IntColumn get photoCount => integer().withDefault(const Constant(0))();
  TextColumn get confidence => text()();
  RealColumn get nearestDistanceKm => real()();

  @override
  Set<Column> get primaryKey => {siteId};
}

@DriftDatabase(
  tables: [
    ScanMetadata,
    InferredCountryVisits,
    UserAddedCountries,
    UserRemovedCountries,
    UnlockedAchievements,
    ShareTokens,
    RegionVisits,
    PhotoDateRecords,
    Trips,
    XpEvents,
    HeroImages,
    VisitedHeritageSites,
    DailyChallengeProgressTable,
    ChallengeStatsTable,
    PhotoGpsCache,
  ],
)
class RoavvyDatabase extends _$RoavvyDatabase {
  RoavvyDatabase(super.e);

  @override
  int get schemaVersion => 18;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.createTable(scanMetadata);
      }
      if (from < 3) {
        await m.addColumn(inferredCountryVisits, inferredCountryVisits.isDirty);
        await m.addColumn(
          inferredCountryVisits,
          inferredCountryVisits.syncedAt,
        );
        await m.addColumn(userAddedCountries, userAddedCountries.isDirty);
        await m.addColumn(userAddedCountries, userAddedCountries.syncedAt);
        await m.addColumn(userRemovedCountries, userRemovedCountries.isDirty);
        await m.addColumn(userRemovedCountries, userRemovedCountries.syncedAt);
      }
      if (from < 4) {
        await m.createTable(unlockedAchievements);
      }
      if (from < 5) {
        await m.createTable(shareTokens);
      }
      if (from < 6) {
        await m.createTable(photoDateRecords);
        await m.createTable(trips);
        await m.addColumn(scanMetadata, scanMetadata.bootstrapCompletedAt);
      }
      if (from < 7) {
        await m.addColumn(photoDateRecords, photoDateRecords.regionCode);
        await m.createTable(regionVisits);
      }
      if (from < 8) {
        await m.addColumn(scanMetadata, scanMetadata.hasSeenOnboardingAt);
      }
      if (from < 9) {
        await m.addColumn(photoDateRecords, photoDateRecords.assetId);
      }
      if (from < 10) {
        await m.createTable(xpEvents);
      }
      if (from < 11) {
        await m.createTable(heroImages);
      }
      if (from < 12) {
        await m.addColumn(trips, trips.firstLat);
        await m.addColumn(trips, trips.firstLng);
        await m.addColumn(trips, trips.lastLat);
        await m.addColumn(trips, trips.lastLng);
      }
      if (from < 13) {
        await m.createTable(visitedHeritageSites);
      }
      if (from < 14) {
        await m.createTable(dailyChallengeProgressTable);
      }
      if (from < 15) {
        await m.addColumn(
          dailyChallengeProgressTable,
          dailyChallengeProgressTable.failed,
        );
        await m.createTable(challengeStatsTable);
      }
      if (from < 16) {
        await m.createTable(photoGpsCache);
      }
      if (from < 18) {
        // M377: practice archive rows. Tables created above already have the
        // column. Added before the v17 data step, which reads whole rows.
        if (from >= 14) {
          await m.addColumn(
            dailyChallengeProgressTable,
            dailyChallengeProgressTable.practice,
          );
        }
        if (from >= 15) {
          await m.addColumn(challengeStatsTable, challengeStatsTable.practice);
        }
      }
      if (from < 17) {
        // M371 H3: hand reveals move out of the guess list. Tables created
        // above (from < 14) already have the column.
        if (from >= 14) {
          await m.addColumn(
            dailyChallengeProgressTable,
            dailyChallengeProgressTable.reveals,
          );
        }
        await migrateChallengeRevealsV17();
      }
    },
  );

  /// Returns `true` if onboarding has been marked complete (ADR-053).
  Future<bool> hasSeenOnboarding() async {
    final row =
        await (select(scanMetadata)
          ..where((t) => t.id.equals(1))).getSingleOrNull();
    return row?.hasSeenOnboardingAt != null;
  }

  /// M371 H3 (schema v17): moves the empty `''` reveal entries out of each
  /// day's stored guesses into `reveals`, and corrects that day's stats row
  /// so Avg Guesses counts real guesses only. Dates and solved state are not
  /// touched, so history and streaks are unchanged. Idempotent.
  Future<void> migrateChallengeRevealsV17() async {
    final rows = await select(dailyChallengeProgressTable).get();
    for (final row in rows) {
      final stored = (jsonDecode(row.guesses) as List<dynamic>).cast<String>();
      final split = DailyChallengeProgress.splitLegacyGuesses(stored);
      if (split.reveals == 0) continue;
      await (update(dailyChallengeProgressTable)
        ..where((t) => t.date.equals(row.date))).write(
        DailyChallengeProgressTableCompanion(
          guesses: Value(jsonEncode(split.guesses)),
          reveals: Value(row.reveals + split.reveals),
        ),
      );
      await (update(challengeStatsTable)
        ..where((t) => t.date.equals(row.date))).write(
        ChallengeStatsTableCompanion(guessesUsed: Value(split.guesses.length)),
      );
    }
  }

  /// Clears the onboarding-seen flag so the user is returned to onboarding.
  Future<void> resetOnboarding() async {
    await (update(scanMetadata)..where(
      (t) => t.id.equals(1),
    )).write(const ScanMetadataCompanion(hasSeenOnboardingAt: Value(null)));
  }

  /// Marks onboarding as seen by writing the current UTC timestamp.
  ///
  /// Creates the singleton row (id=1) if it does not yet exist (ADR-053).
  Future<void> markOnboardingComplete() async {
    final now = DateTime.now().toUtc().toIso8601String();
    await into(scanMetadata).insertOnConflictUpdate(
      ScanMetadataCompanion.insert(
        id: const Value(1),
        hasSeenOnboardingAt: Value(now),
      ),
    );
  }
}
