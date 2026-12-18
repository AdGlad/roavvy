import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/core/ux_v3_flags.dart';
import 'package:mobile_flutter/data/achievement_repository.dart';
import 'package:mobile_flutter/data/db/roavvy_database.dart';
import 'package:mobile_flutter/data/firestore_sync_service.dart';
import 'package:mobile_flutter/data/visit_repository.dart';
import 'package:mobile_flutter/data/xp_repository.dart';
import 'package:mobile_flutter/features/journey/year_in_travel_providers.dart';
import 'package:mobile_flutter/features/journey/year_recap_flags.dart';
import 'package:mobile_flutter/features/map/map_banner_slot.dart';
import 'package:mobile_flutter/features/map/map_screen.dart';
import 'package:mobile_flutter/features/map/rovy_bubble.dart';
import 'package:mobile_flutter/features/memory/memory_anniversary_photo.dart';
import 'package:mobile_flutter/features/year_in_review/year_in_review_providers.dart';
import 'package:mobile_flutter/features/year_in_review/year_in_review_service.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

RoavvyDatabase _makeDb() => RoavvyDatabase(NativeDatabase.memory());

final _trip = TripRecord(
  id: 'a',
  countryCode: 'GB',
  startedOn: DateTime(2026, 4, 1),
  endedOn: DateTime(2026, 4, 10),
  photoCount: 3,
  isManual: false,
);

const _bannerKeys = {
  MapBanner.scanNudge: Key('map_banner_scan_nudge'),
  MapBanner.memory: Key('map_banner_memory'),
  MapBanner.challenge: Key('map_challenge_chips'),
  MapBanner.recap: Key('map_banner_recap'),
};

/// Every banner's own data is present (old scan, a memory, an unplayed
/// challenge, December recap data), so with the flag off all four show.
/// [candidates] overrides the slot's input to test each combination.
Future<void> _pump(
  WidgetTester tester, {
  required UxV3Flags flags,
  Set<MapBanner>? candidates,
}) async {
  final db = _makeDb();
  final repo = VisitRepository(db);
  await repo.clearAndSaveAllInferred([
    InferredCountryVisit(
      countryCode: 'GB',
      inferredAt: DateTime.utc(2024),
      photoCount: 5,
    ),
  ]);
  await repo.saveLastScanAt(
    DateTime.now().toUtc().subtract(const Duration(days: 31)),
  );
  final mockAuth = MockFirebaseAuth(
    signedIn: true,
    mockUser: MockUser(isAnonymous: true, uid: 'anon-test-uid'),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        roavvyDatabaseProvider.overrideWithValue(db),
        visitRepositoryProvider.overrideWithValue(repo),
        achievementRepositoryProvider.overrideWithValue(
          AchievementRepository(db),
        ),
        xpRepositoryProvider.overrideWithValue(XpRepository(db)),
        polygonsProvider.overrideWithValue(const []),
        authStateProvider.overrideWith((_) => mockAuth.authStateChanges()),
        onboardingCompleteProvider.overrideWith((_) async => false),
        todaysMemoriesProvider.overrideWith(
          (ref) async => [
            MemoryAnniversaryPhoto(
              assetId: 'a1',
              capturedAt: DateTime(DateTime.now().year - 2),
              countryCode: 'GB',
            ),
          ],
        ),
        uxV3FlagsProvider.overrideWithValue(flags),
        yearRecapV2Provider.overrideWithValue(false),
        yearInTravelClockProvider.overrideWithValue(
          () => DateTime(2026, 12, 17),
        ),
        yearInReviewDataProvider.overrideWith(
          (ref, year) async => YearInReviewData(
            year: year,
            trips: [_trip],
            heroByTripId: const {},
            countryCount: 1,
            tripCount: 1,
            totalPhotos: 3,
          ),
        ),
        if (candidates != null)
          mapBannerCandidatesProvider.overrideWithValue(candidates),
      ],
      child: const MaterialApp(home: MapScreen(syncService: NoOpSyncService())),
    ),
  );
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Set<MapBanner> _visible() => {
  for (final e in _bannerKeys.entries)
    if (find.byKey(e.value).evaluate().isNotEmpty) e.key,
};

void _ignorePhotoErrors() {
  final onError = FlutterError.onError;
  // The memory thumbnail needs the photo library, which tests do not have.
  FlutterError.onError = (d) {
    if (!d.toString().contains('photo_manager') &&
        !d.toString().contains('MissingPluginException')) {
      onError?.call(d);
    }
  };
  addTearDown(() => FlutterError.onError = onError);
}

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const on = UxV3Flags(progress: true);

  // All 16 combinations of eligible banners.
  for (var mask = 0; mask < 16; mask++) {
    final eligible = {
      for (final b in MapBanner.values)
        if (mask & (1 << b.index) != 0) b,
    };
    final expected = mapBannerSlot.pick(eligible, now: DateTime.now());
    testWidgets('flag on, eligible ${eligible.map((b) => b.name).toList()}: '
        'shows ${expected?.name ?? 'nothing'} only', (tester) async {
      _ignorePhotoErrors();
      await _pump(tester, flags: on, candidates: eligible);
      final visible = _visible();
      expect(visible.length, lessThanOrEqualTo(1));
      expect(visible, expected == null ? isEmpty : {expected});
      // Rovy never stacks on a banner.
      expect(
        find.byType(RovyBubble),
        expected == null ? findsOneWidget : findsNothing,
      );
    });
  }

  testWidgets('flag on, real data: the scan nudge wins the slot', (
    tester,
  ) async {
    _ignorePhotoErrors();
    await _pump(tester, flags: on);
    expect(_visible(), {MapBanner.scanNudge});
  });

  testWidgets('flag on: dismissing the scan nudge hands the slot to memory', (
    tester,
  ) async {
    _ignorePhotoErrors();
    await _pump(tester, flags: on);
    // The first-scan prompt sheet covers the map here, so press the
    // banner's close button directly.
    tester
        .widget<IconButton>(
          find.descendant(
            of: find.byKey(_bannerKeys[MapBanner.scanNudge]!),
            matching: find.byType(IconButton),
          ),
        )
        .onPressed!();
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(_visible(), {MapBanner.memory});
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('banner_slot_v1:map:scanNudge'), isNotNull);
  });

  testWidgets('flag off: every banner follows its own rules (unchanged)', (
    tester,
  ) async {
    _ignorePhotoErrors();
    await _pump(tester, flags: UxV3Flags.off);
    expect(_visible(), MapBanner.values.toSet());
    expect(find.byType(RovyBubble), findsOneWidget);
    expect(find.byKey(const Key('map_world_share_chip')), findsNothing);
  });

  testWidgets('flag on: "% of the world" chip next to the level chip', (
    tester,
  ) async {
    _ignorePhotoErrors();
    await _pump(tester, flags: on, candidates: const {});
    final chip = find.byKey(const Key('map_world_share_chip'));
    expect(chip, findsOneWidget);
    // 1 country of 195 rounds to 1%.
    expect(
      find.descendant(of: chip, matching: find.text('1% of the world')),
      findsOneWidget,
    );
    final level = tester.getRect(find.byKey(const Key('xp_level_chip')));
    final world = tester.getRect(chip);
    expect(world.left, greaterThan(level.right));
    expect((world.center.dy - level.center.dy).abs(), lessThan(8));
  });
}
