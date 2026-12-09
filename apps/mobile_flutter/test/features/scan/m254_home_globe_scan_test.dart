import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/globe_overlay.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/data/achievement_repository.dart';
import 'package:mobile_flutter/data/db/roavvy_database.dart';
import 'package:mobile_flutter/data/firestore_sync_service.dart';
import 'package:mobile_flutter/data/heritage_repository.dart';
import 'package:mobile_flutter/data/region_repository.dart';
import 'package:mobile_flutter/data/trip_repository.dart';
import 'package:mobile_flutter/data/visit_repository.dart';
import 'package:mobile_flutter/data/xp_repository.dart';
import 'package:mobile_flutter/features/globe_replay/journey_result.dart';
import 'package:mobile_flutter/features/scan/scan_screen.dart';
import 'package:mobile_flutter/photo_scan_channel.dart';

/// M254 — the scan on the home globe (autoStart): live stats, then, after
/// the globe's finale, a result panel tied to what this scan found.
class _Harness {
  _Harness(this.container, this.visitRepo);
  final ProviderContainer container;
  final VisitRepository visitRepo;
}

Future<_Harness> _startScan(
  WidgetTester tester, {
  required List<ScanEvent> events,
  required Map<String, CountryAccum> accum,
  int permission = 3,
}) async {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(const MethodChannel('roavvy/photo_scan'), (
        call,
      ) async {
        if (call.method == 'requestPermission') return permission;
        return null;
      });
  final db = RoavvyDatabase(NativeDatabase.memory());
  final visitRepo = VisitRepository(db);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        roavvyDatabaseProvider.overrideWithValue(db),
        visitRepositoryProvider.overrideWithValue(visitRepo),
        achievementRepositoryProvider.overrideWithValue(
          AchievementRepository(db),
        ),
        tripRepositoryProvider.overrideWithValue(TripRepository(db)),
        regionRepositoryProvider.overrideWithValue(RegionRepository(db)),
        heritageRepositoryProvider.overrideWithValue(HeritageRepository(db)),
        xpRepositoryProvider.overrideWithValue(XpRepository(db)),
        currentUidProvider.overrideWithValue(null),
        polygonsProvider.overrideWithValue(const []),
      ],
      child: MaterialApp(
        home: Builder(
          builder:
              (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    child: const Text('host'),
                    onPressed:
                        () => Navigator.of(context).push(
                          PageRouteBuilder<void>(
                            opaque: false,
                            pageBuilder:
                                (_, __, ___) => ScanScreen(
                                  autoStart: true,
                                  initialForceFullScan: true,
                                  batchResolver:
                                      (_) async => BatchResult(
                                        accum: accum,
                                        photoDates: [],
                                        photoGps: [],
                                      ),
                                  scanStarter:
                                      ({int limit = 2000}) =>
                                          Stream.fromIterable(events),
                                  syncService: const NoOpSyncService(),
                                ),
                          ),
                        ),
                  ),
                ),
              ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('host'));
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  final container = ProviderScope.containerOf(
    tester.element(find.byType(ScanScreen)),
  );
  return _Harness(container, visitRepo);
}

/// The globe's finale ends (in the app, GlobeReplayWidget calls this).
Future<void> _finishPresentation(WidgetTester tester, _Harness h) async {
  h.container.read(globeOverlayProvider).onScanComplete?.call();
  await tester.pump();
  await tester.pump();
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

  testWidgets('first scan: the count, share and shirt, after the finale', (
    tester,
  ) async {
    final h = await _startScan(
      tester,
      events: [
        const ScanStartedEvent(estimatedTotal: 40),
        ScanBatchEvent(photos: [PhotoRecord(lat: 51.5, lng: -0.12)]),
        const ScanDoneEvent(inspected: 40, withLocation: 12),
      ],
      accum: {
        'GB': CountryAccum(photoCount: 5),
        'FR': CountryAccum(photoCount: 4),
        'JP': CountryAccum(photoCount: 3),
      },
    );

    // Photos are done; the globe is still presenting — the strip says so.
    final stats = h.container.read(scanProgressProvider);
    expect(stats?.photosDone, isTrue);
    expect(stats?.countries, 3);
    expect(find.byKey(const Key('journey-result-panel')), findsNothing);

    await _finishPresentation(tester, h);
    expect(find.text('3 countries in your camera roll'), findsOneWidget);
    expect(find.byKey(const Key('journey-share')), findsOneWidget);
    expect(find.text('Your travel map is ready.'), findsOneWidget);

    // Closing returns to the globe.
    await tester.tap(find.byKey(const Key('journey-result-close')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(ScanScreen), findsNothing);
    expect(h.container.read(globeOverlayProvider).isActive, isFalse);
    expect(h.container.read(scanProgressProvider), isNull);
  });

  testWidgets('zero results: a distinct message, nothing to share', (
    tester,
  ) async {
    final h = await _startScan(
      tester,
      events: [const ScanDoneEvent(inspected: 20, withLocation: 0)],
      accum: const {},
    );
    await _finishPresentation(tester, h);
    expect(find.text('No travel photos found'), findsOneWidget);
    expect(find.byKey(const Key('journey-share')), findsNothing);
  });

  testWidgets('limited photo access is called out with a way to fix it', (
    tester,
  ) async {
    // 4 = PHAuthorizationStatus.limited.
    final h = await _startScan(
      tester,
      permission: 4,
      events: [
        ScanBatchEvent(photos: [PhotoRecord(lat: 48.8, lng: 2.3)]),
        const ScanDoneEvent(inspected: 3, withLocation: 1),
      ],
      accum: {'FR': CountryAccum(photoCount: 1)},
    );
    await _finishPresentation(tester, h);
    expect(
      find.textContaining('only see the photos you selected'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('journey-open-settings')), findsOneWidget);
  });

  testWidgets('skip hides the presentation, never the results', (tester) async {
    final h = await _startScan(
      tester,
      events: [
        ScanBatchEvent(photos: [PhotoRecord(lat: 51.5, lng: -0.12)]),
        const ScanDoneEvent(inspected: 10, withLocation: 5),
      ],
      accum: {'GB': CountryAccum(photoCount: 5)},
    );
    // The overlay is told to skip; the scan's results are saved regardless.
    h.container.read(globeOverlayProvider.notifier).skipPresentation();
    expect(h.container.read(globeOverlayProvider).presentationSkipped, isTrue);
    final saved = await h.visitRepo.loadInferred();
    expect(saved.map((v) => v.countryCode), contains('GB'));
    await _finishPresentation(tester, h);
    expect(find.text('1 country in your camera roll'), findsOneWidget);
  });
}
