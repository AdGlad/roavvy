import 'dart:async';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/commerce/commerce_flag.dart';
import 'package:mobile_flutter/core/globe_overlay.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/core/ux_v3_flags.dart';
import 'package:mobile_flutter/data/achievement_repository.dart';
import 'package:mobile_flutter/data/db/roavvy_database.dart';
import 'package:mobile_flutter/data/firestore_sync_service.dart';
import 'package:mobile_flutter/data/heritage_repository.dart';
import 'package:mobile_flutter/data/region_repository.dart';
import 'package:mobile_flutter/data/trip_repository.dart';
import 'package:mobile_flutter/data/visit_repository.dart';
import 'package:mobile_flutter/data/xp_repository.dart';
import 'package:mobile_flutter/features/celebration/celebration_mode.dart';
import 'package:mobile_flutter/features/globe_replay/journey_result.dart';
import 'package:mobile_flutter/features/journey/journey_flags.dart';
import 'package:mobile_flutter/features/journey/journey_reveal.dart';
import 'package:mobile_flutter/features/scan/scan_screen.dart';
import 'package:mobile_flutter/features/scan/scan_session.dart';
import 'package:mobile_flutter/features/xp/xp_event.dart';
import 'package:mobile_flutter/photo_scan_channel.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

// M358 — a scan you can leave (pill, progress, haptics) and a one-button
// result, behind ux_v3_first_run.

/// A minimal stand-in for MainShell: two tabs in an IndexedStack, and the
/// running scan hosted beside them (not in a route), as the shell does.
class _Host extends ConsumerStatefulWidget {
  const _Host({required this.batchResolver, required this.scanStarter});

  final Future<BatchResult> Function(List<PhotoRecord>) batchResolver;
  final Stream<ScanEvent> Function({int limit}) scanStarter;

  @override
  ConsumerState<_Host> createState() => _HostState();
}

class _HostState extends ConsumerState<_Host> {
  int tab = 0;
  int tabBTaps = 0;

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(scanSessionProvider);
    return Scaffold(
      body: Stack(
        children: [
          IndexedStack(
            index: tab,
            children: [
              const Center(child: Text('tab A')),
              Center(
                child: TextButton(
                  onPressed: () => setState(() => tabBTaps++),
                  child: Text('tab B $tabBTaps'),
                ),
              ),
            ],
          ),
          if (session.active)
            Positioned.fill(
              child: ScanScreen(
                key: ValueKey('hosted-${session.id}'),
                autoStart: true,
                initialForceFullScan: true,
                batchResolver: widget.batchResolver,
                scanStarter: widget.scanStarter,
                syncService: const NoOpSyncService(),
                onHostedClose:
                    () => ref.read(scanSessionProvider.notifier).end(),
                onOpenJourney: () => setState(() => tab = 1),
              ),
            ),
        ],
      ),
      bottomNavigationBar: Row(
        children: [
          TextButton(
            key: const Key('go-a'),
            onPressed: () => setState(() => tab = 0),
            child: const Text('A'),
          ),
          TextButton(
            key: const Key('go-b'),
            onPressed: () {
              // As the shell: leaving the full view collapses the scan.
              ref.read(scanSessionProvider.notifier).collapse();
              setState(() => tab = 1);
            },
            child: const Text('B'),
          ),
        ],
      ),
    );
  }
}

class _Harness {
  _Harness({
    required this.container,
    required this.events,
    required this.visitRepo,
    required this.xpRepo,
    required this.advance,
  });

  final ProviderContainer container;
  final StreamController<ScanEvent> events;
  final VisitRepository visitRepo;
  final XpRepository xpRepo;

  /// Moves the session clock on (and pumps the same time).
  final Future<void> Function(WidgetTester, Duration) advance;

  ScanSessionNotifier get session =>
      container.read(scanSessionProvider.notifier);
}

Future<_Harness> _start(
  WidgetTester tester, {
  required List<Map<String, CountryAccum>> batches,
  List<String> existing = const [],
  bool commerce = true,
}) async {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(const MethodChannel('roavvy/photo_scan'), (
        call,
      ) async {
        if (call.method == 'requestPermission') return 3;
        return null;
      });
  final db = RoavvyDatabase(NativeDatabase.memory());
  final visitRepo = VisitRepository(db);
  final xpRepo = XpRepository(db);
  if (existing.isNotEmpty) {
    await tester.runAsync(
      () => visitRepo.saveAllInferred([
        for (final c in existing)
          InferredCountryVisit(
            countryCode: c,
            inferredAt: DateTime.utc(2024),
            photoCount: 3,
          ),
      ]),
    );
  }
  var now = DateTime(2026, 12, 19, 10);
  final events = StreamController<ScanEvent>();
  var call = 0;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        uxV3FlagsProvider.overrideWithValue(UxV3Flags.allOn),
        journeyFlagsProvider.overrideWithValue(
          const JourneyFlags(phase1: true, phase2: true),
        ),
        commerceBuildProvider.overrideWithValue(commerce),
        commerceRemoteSwitchProvider.overrideWithValue(commerce),
        scanSessionProvider.overrideWith(
          (_) => ScanSessionNotifier(clock: () => now),
        ),
        roavvyDatabaseProvider.overrideWithValue(db),
        visitRepositoryProvider.overrideWithValue(visitRepo),
        achievementRepositoryProvider.overrideWithValue(
          AchievementRepository(db),
        ),
        tripRepositoryProvider.overrideWithValue(TripRepository(db)),
        regionRepositoryProvider.overrideWithValue(RegionRepository(db)),
        heritageRepositoryProvider.overrideWithValue(HeritageRepository(db)),
        xpRepositoryProvider.overrideWithValue(xpRepo),
        currentUidProvider.overrideWithValue(null),
        polygonsProvider.overrideWithValue(const []),
      ],
      child: MaterialApp(
        home: _Host(
          batchResolver:
              (_) async => BatchResult(
                accum: call < batches.length ? batches[call++] : const {},
                photoDates: [],
                photoGps: [],
              ),
          scanStarter: ({int limit = 2000}) => events.stream,
        ),
      ),
    ),
  );
  final container = ProviderScope.containerOf(
    tester.element(find.byType(_Host)),
  );
  container.read(scanSessionProvider.notifier).start(forceFullScan: true);
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  Future<void> advance(WidgetTester t, Duration d) async {
    now = now.add(d);
    await t.pump(d);
    await t.pump(const Duration(milliseconds: 600));
  }

  return _Harness(
    container: container,
    events: events,
    visitRepo: visitRepo,
    xpRepo: xpRepo,
    advance: advance,
  );
}

List<PhotoRecord> _photos(int n) => [
  for (var i = 0; i < n; i++) PhotoRecord(lat: 51.5, lng: -0.12),
];

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// The globe's finale ends (in the app, GlobeReplayWidget calls this).
Future<void> _finish(WidgetTester tester, _Harness h) async {
  h.events.add(const ScanDoneEvent(inspected: 100, withLocation: 50));
  await h.events.close();
  await _settle(tester);
  h.container.read(globeOverlayProvider).onScanComplete?.call();
  await tester.pump();
  await tester.pump();
}

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('roavvy/photo_scan'),
          null,
        );
  });

  group('rules', () {
    test('collapse after 3 countries (min dwell) or 10 s', () {
      expect(
        shouldCollapseReveal(countriesFound: 0, elapsed: Duration.zero),
        isFalse,
      );
      expect(
        shouldCollapseReveal(
          countriesFound: 3,
          elapsed: const Duration(seconds: 1),
        ),
        isFalse,
      );
      expect(
        shouldCollapseReveal(
          countriesFound: 3,
          elapsed: const Duration(seconds: 3),
        ),
        isTrue,
      );
      expect(
        shouldCollapseReveal(
          countriesFound: 2,
          elapsed: const Duration(seconds: 9),
        ),
        isFalse,
      );
      expect(
        shouldCollapseReveal(
          countriesFound: 0,
          elapsed: const Duration(seconds: 10),
        ),
        isTrue,
      );
    });

    test('pill text: percent, time left, countries', () {
      const s = ScanProgressSnapshot(
        processed: 420,
        estimatedTotal: 1000,
        countries: 9,
      );
      // 42% in 84 s → about 116 s left.
      expect(
        scanPillText(s, const Duration(seconds: 84)),
        'Scanning · 42% · about 2 min · 9 countries',
      );
      expect(
        scanPillText(
          const ScanProgressSnapshot(processed: 900, estimatedTotal: 1000),
          const Duration(seconds: 90),
        ),
        'Scanning · 90% · under a minute · 0 countries',
      );
      // No estimate yet: no percentage or time.
      expect(
        scanPillText(
          const ScanProgressSnapshot(countries: 1),
          const Duration(seconds: 5),
        ),
        'Scanning · 1 country',
      );
      expect(
        scanPillText(
          const ScanProgressSnapshot(countries: 4, photosDone: true),
          Duration.zero,
        ),
        'Finishing · 4 countries',
      );
    });

    test('haptics: light, throttled to one per 250 ms, none when Off', () {
      var now = DateTime(2026);
      var fired = 0;
      final h = CountryFoundHaptics(
        clock: () => now,
        impact: () async => fired++,
      );
      expect(h.countriesFound(2, CelebrationMode.full), isTrue);
      now = now.add(const Duration(milliseconds: 100));
      expect(h.countriesFound(1, CelebrationMode.full), isFalse);
      now = now.add(const Duration(milliseconds: 200));
      expect(h.countriesFound(1, CelebrationMode.calm), isTrue);
      now = now.add(const Duration(seconds: 1));
      expect(h.countriesFound(1, CelebrationMode.off), isFalse);
      expect(h.countriesFound(0, CelebrationMode.full), isFalse);
      expect(fired, 2);
    });

    test('one scan at a time; the clock pauses in the background', () {
      var now = DateTime(2026);
      final s = ScanSessionNotifier(clock: () => now);
      expect(s.start(), isTrue);
      expect(s.start(), isFalse);
      now = now.add(const Duration(seconds: 5));
      s.pause();
      now = now.add(const Duration(minutes: 3));
      s.resume();
      now = now.add(const Duration(seconds: 5));
      expect(s.elapsed, const Duration(seconds: 10));
      s.end();
      expect(s.state.active, isFalse);
      expect(s.start(), isTrue);
    });
  });

  testWidgets('the reveal collapses to a pill after 10 s', (tester) async {
    final h = await _start(tester, batches: []);
    expect(find.byKey(const Key('scan-pill')), findsNothing);
    await h.advance(tester, const Duration(seconds: 6));
    expect(find.byKey(const Key('scan-pill')), findsNothing);
    await h.advance(tester, const Duration(seconds: 5));
    expect(find.byKey(const Key('scan-pill')), findsOneWidget);
    expect(h.container.read(globeOverlayProvider).presentationSkipped, isTrue);
    await _finish(tester, h);
  });

  testWidgets('the reveal collapses once 3 countries are found', (
    tester,
  ) async {
    final h = await _start(
      tester,
      batches: [
        {
          'GB': CountryAccum(photoCount: 2),
          'FR': CountryAccum(photoCount: 2),
          'JP': CountryAccum(photoCount: 2),
        },
      ],
    );
    h.events.add(const ScanStartedEvent(estimatedTotal: 100));
    h.events.add(ScanBatchEvent(photos: _photos(42)));
    await _settle(tester);
    // Found, but the reveal gets its minimum moment first.
    expect(find.byKey(const Key('scan-pill')), findsNothing);
    await h.advance(tester, const Duration(seconds: 3));
    expect(find.byKey(const Key('scan-pill')), findsOneWidget);
    // Progress from processed / total.
    final text = tester.widget<Text>(find.byKey(const Key('scan-pill-text')));
    expect(text.data, startsWith('Scanning · 42% · '));
    expect(text.data, endsWith('3 countries'));
    await _finish(tester, h);
  });

  testWidgets('the scan keeps running across tab switches and completes', (
    tester,
  ) async {
    final h = await _start(
      tester,
      batches: [
        {'GB': CountryAccum(photoCount: 2)},
        {'FR': CountryAccum(photoCount: 2)},
      ],
    );
    h.events.add(const ScanStartedEvent(estimatedTotal: 100));
    h.events.add(ScanBatchEvent(photos: _photos(10)));
    await _settle(tester);

    // Leave for tab B: the scan collapses to the pill, the tab takes taps.
    await tester.tap(find.byKey(const Key('go-b')));
    await tester.pump();
    expect(find.byKey(const Key('scan-pill')), findsOneWidget);
    await tester.tap(find.text('tab B 0'));
    await tester.pump();
    expect(find.text('tab B 1'), findsOneWidget);
    await tester.tap(find.byKey(const Key('go-a')));
    await tester.pump();

    // More photos arrive while away; the scan finishes.
    h.events.add(ScanBatchEvent(photos: _photos(10)));
    await _finish(tester, h);
    final saved = await tester.runAsync(() => h.visitRepo.loadInferred());
    expect(saved!.map((v) => v.countryCode).toSet(), {'GB', 'FR'});
    // The pill says the result is waiting; tapping it opens the result.
    expect(h.container.read(scanSessionProvider).resultReady, isTrue);
    expect(find.textContaining('See result'), findsOneWidget);
    await tester.tap(find.byKey(const Key('scan-pill')));
    await tester.pump();
    expect(find.byKey(const Key('journey-result-panel')), findsOneWidget);
  });

  testWidgets('result: one primary button, share, real XP, no tee', (
    tester,
  ) async {
    final h = await _start(
      tester,
      batches: [
        {
          'GB': CountryAccum(photoCount: 2),
          'FR': CountryAccum(photoCount: 2),
        },
      ],
    );
    h.events.add(ScanBatchEvent(photos: _photos(5)));
    await _finish(tester, h);
    final panel = find.byKey(const Key('journey-result-panel'));
    expect(panel, findsOneWidget);
    expect(find.text('2 countries in your camera roll'), findsOneWidget);
    expect(
      find.descendant(
        of: panel,
        matching: find.byWidgetPredicate((w) => w is FilledButton),
      ),
      findsOneWidget,
    );
    expect(find.text('See it on your Journey'), findsOneWidget);
    expect(find.text('Share my map'), findsOneWidget);
    expect(find.byKey(const Key('journey-shirt')), findsNothing);
    expect(find.byKey(const Key('journey-highlights')), findsNothing);
    final expected =
        scanXpFor(newTripCount: 0, newCountryCount: 2) +
        2 * xpAmountFor(XpReason.newCountry);
    expect(find.text('+$expected XP'), findsOneWidget);

    // The button plays the Journey reveal and closes the scan.
    await tester.tap(find.byKey(const Key('journey-see-on-journey')));
    await _settle(tester);
    expect(h.container.read(scanSessionProvider).active, isFalse);
    final reveal = h.container.read(journeyRevealProvider);
    expect(reveal?.newCodes, ['FR', 'GB']);
  });

  testWidgets('nothing new: one Journey button, no auto close', (
    tester,
  ) async {
    final h = await _start(
      tester,
      existing: ['GB'],
      batches: [
        {'GB': CountryAccum(photoCount: 1)},
      ],
    );
    h.events.add(ScanBatchEvent(photos: _photos(3)));
    await _finish(tester, h);
    expect(find.text('Nothing new this time'), findsOneWidget);
    expect(find.text('Go to your Journey'), findsOneWidget);
    expect(find.byKey(const Key('journey-share')), findsNothing);
    // The old panel closed itself after 4 s; this one waits.
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('Nothing new this time'), findsOneWidget);
    await tester.tap(find.text('Go to your Journey'));
    await _settle(tester);
    expect(h.container.read(scanSessionProvider).active, isFalse);
    expect(find.text('tab B 0'), findsOneWidget);
  });

  testWidgets('backgrounding and a second start never award XP twice', (
    tester,
  ) async {
    final h = await _start(
      tester,
      batches: [
        {'JP': CountryAccum(photoCount: 4)},
      ],
    );
    h.events.add(ScanBatchEvent(photos: _photos(5)));
    await _settle(tester);
    // The app goes to the background and comes back mid-scan, and Scan is
    // tapped again: still one scan.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(h.session.start(), isFalse);
    await _finish(tester, h);
    await _settle(tester);
    final total = await tester.runAsync(() => h.xpRepo.totalXp());
    final expected =
        scanXpFor(newTripCount: 0, newCountryCount: 1) +
        xpAmountFor(XpReason.newCountry);
    expect(total, expected);
    expect(find.text('+$expected XP'), findsOneWidget);
  });
}
