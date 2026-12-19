import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/commerce/commerce_flag.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/features/celebration/celebration_queue.dart';
import 'package:mobile_flutter/features/journey/journey_flags.dart';
import 'package:mobile_flutter/features/journey/journey_reveal.dart';
import 'package:mobile_flutter/features/map/discovery_overlay.dart';
import 'package:mobile_flutter/features/scan/scan_summary_screen.dart';
import 'package:mobile_flutter/features/xp/xp_event.dart';
import 'package:mobile_flutter/features/xp/xp_notifier.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

EffectiveVisitedCountry _country(String code) => EffectiveVisitedCountry(
  countryCode: code,
  hasPhotoEvidence: true,
  photoCount: 1,
);

/// Stub XpNotifier that never reads from the database.
/// Starts at XpState.zero (level 1 — Traveller) and ignores awards.
class _StubXpNotifier extends StateNotifier<XpState> implements XpNotifier {
  _StubXpNotifier() : super(XpState.zero);

  @override
  Stream<int> get xpEarned => const Stream.empty();

  @override
  Stream<XpAwarded> get awards => const Stream.empty();

  @override
  Future<void> award(XpEvent event, {String source = 'unknown'}) async {}

  @override
  Future<int> awardOnce({
    required String key,
    required XpReason reason,
    required String source,
    int? amount,
    DateTime? at,
  }) async => 0;

  @override
  Future<int> awardRegionBonuses(
    Iterable<String> unlockedAchievementIds, {
    required String source,
  }) async => 0;
}

Future<void> pumpSummary(
  WidgetTester tester, {
  List<EffectiveVisitedCountry> newCountries = const [],
  List<String> newAchievementIds = const [],
  List<String> newCodes = const [],
  VoidCallback? onDone,
  DateTime? lastScanAt,
  bool commerce = false,
  bool? phase2,
  int? xpPerCountry,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        xpNotifierProvider.overrideWith((_) => _StubXpNotifier()),
        commerceBuildProvider.overrideWithValue(commerce),
        // Legacy merch CTAs are behind ROAVVY_LEGACY_MERCH (M216).
        legacyMerchBuildProvider.overrideWithValue(true),
        commerceRemoteSwitchProvider.overrideWithValue(true),
        if (phase2 != null)
          journeyFlagsProvider.overrideWithValue(
            JourneyFlags(phase1: phase2, phase2: phase2),
          ),
      ],
      child: MaterialApp(
        home: ScanSummaryScreen(
          newCountries: newCountries,
          newAchievementIds: newAchievementIds,
          newCodes: newCodes,
          onDone: onDone ?? () {},
          lastScanAt: lastScanAt,
          xpPerCountry: xpPerCountry,
        ),
      ),
    ),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  group('ScanSummaryScreen — State A (new discoveries)', () {
    testWidgets('shows hero count for one new country', (tester) async {
      await pumpSummary(tester, newCountries: [_country('GB')]);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('new country discovered'), findsOneWidget);
    });

    testWidgets('shows hero count for multiple new countries', (tester) async {
      await pumpSummary(
        tester,
        newCountries: [_country('GB'), _country('JP'), _country('US')],
      );
      expect(find.text('3'), findsOneWidget);
      expect(find.text('new countries discovered'), findsOneWidget);
    });

    testWidgets('shows country names in list', (tester) async {
      await pumpSummary(tester, newCountries: [_country('DE'), _country('FR')]);
      expect(find.textContaining('Germany'), findsOneWidget);
      expect(find.textContaining('France'), findsOneWidget);
    });

    testWidgets('shows continent badge for first country on a continent', (
      tester,
    ) async {
      // GB = Europe, JP = Asia — each first on their continent
      await pumpSummary(tester, newCountries: [_country('GB'), _country('JP')]);
      expect(find.textContaining('First country in Europe'), findsOneWidget);
      expect(find.textContaining('First country in Asia'), findsOneWidget);
    });

    testWidgets(
      'does not show continent badge for second country on same continent',
      (tester) async {
        // FR and DE are both Europe — only one continent badge
        await pumpSummary(
          tester,
          newCountries: [_country('FR'), _country('DE')],
        );
        expect(find.textContaining('First country in Europe'), findsOneWidget);
      },
    );

    testWidgets('shows the Celebrate CTA', (tester) async {
      await pumpSummary(tester, newCountries: [_country('GB')]);
      expect(find.text('Celebrate'), findsOneWidget);
    });

    // M355 B6: the celebration shows the XP the scan awarded, not "+50".
    testWidgets('Celebrate shows the real awarded XP', (tester) async {
      await pumpSummary(
        tester,
        newCountries: [_country('GB')],
        newCodes: const ['GB'],
        xpPerCountry: 70,
      );
      // The overlay's globe needs map data this test does not load; only
      // the XP it is given matters here.
      final onError = FlutterError.onError;
      FlutterError.onError = (_) {};
      addTearDown(() => FlutterError.onError = onError);
      await tester.tap(find.text('Celebrate'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      final overlay = tester.widget<DiscoveryOverlay>(
        find.byType(DiscoveryOverlay),
      );
      expect(overlay.xpEarned, 70);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
      FlutterError.onError = onError;
    });

    testWidgets('CTA calls onDone when newCodes is empty', (tester) async {
      bool called = false;
      await pumpSummary(
        tester,
        newCountries: [_country('GB')],
        newCodes: const [],
        onDone: () => called = true,
      );
      await tester.tap(find.text('Celebrate'));
      await tester.pump();
      expect(called, isTrue);
    });

    testWidgets('achievements section hidden when no achievements', (
      tester,
    ) async {
      await pumpSummary(tester, newCountries: [_country('GB')]);
      expect(find.text('Achievement unlocked'), findsNothing);
      expect(find.text('Achievements unlocked'), findsNothing);
    });

    testWidgets('shows achievement chip when achievement unlocked', (
      tester,
    ) async {
      final achievementId = kAchievements.first.id;
      await pumpSummary(
        tester,
        newCountries: [_country('GB')],
        newAchievementIds: [achievementId],
      );
      expect(find.text('Achievement unlocked'), findsOneWidget);
      expect(find.text(kAchievements.first.title), findsOneWidget);
    });

    testWidgets('shows plural header for multiple achievements', (
      tester,
    ) async {
      final ids = kAchievements.take(2).map((a) => a.id).toList();
      await pumpSummary(
        tester,
        newCountries: [_country('GB')],
        newAchievementIds: ids,
      );
      expect(find.text('Achievements unlocked'), findsOneWidget);
    });
  });

  group('ScanSummaryScreen — Task 52 animation (Task 52)', () {
    testWidgets('confetti widget absent in nothing-new variant', (
      tester,
    ) async {
      await pumpSummary(tester); // newCountries empty
      await tester.pumpAndSettle();
      expect(find.byType(ConfettiWidget), findsNothing);
    });

    testWidgets('confetti widget absent when disableAnimations is true', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: MaterialApp(
              home: ScanSummaryScreen(
                newCountries: [_country('GB')],
                newAchievementIds: const [],
                newCodes: const [],
                onDone: () {},
              ),
            ),
          ),
        ),
      );
      // initAnimations runs post-frame
      await tester.pump();
      expect(find.byType(ConfettiWidget), findsNothing);
    });

    testWidgets('confetti widget present when new countries exist', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: ScanSummaryScreen(
              newCountries: [_country('GB')],
              newAchievementIds: const [],
              newCodes: const [],
              onDone: () {},
            ),
          ),
        ),
      );
      // Post-frame callback runs after first pump
      await tester.pump();
      expect(find.byType(ConfettiWidget), findsOneWidget);
    });
  });

  group('ScanSummaryScreen — State B (nothing new)', () {
    testWidgets('shows All up to date title', (tester) async {
      await pumpSummary(tester);
      expect(find.text('All up to date'), findsOneWidget);
      expect(find.text('No new countries found this time.'), findsOneWidget);
    });

    testWidgets('shows last scan date when provided', (tester) async {
      await pumpSummary(tester, lastScanAt: DateTime(2026, 3, 15));
      expect(find.text('Last scanned 15 Mar 2026'), findsOneWidget);
    });

    testWidgets('omits last scan line when lastScanAt is null', (tester) async {
      await pumpSummary(tester);
      expect(find.textContaining('Last scanned'), findsNothing);
    });

    testWidgets('shows Back to map CTA', (tester) async {
      await pumpSummary(tester);
      expect(find.text('Back to map'), findsOneWidget);
    });

    testWidgets('Back to map calls onDone', (tester) async {
      bool called = false;
      await pumpSummary(tester, onDone: () => called = true);
      await tester.tap(find.text('Back to map'));
      await tester.pumpAndSettle();
      expect(called, isTrue);
    });
  });

  group('ScanSummaryScreen — commerce entry point (M29)', () {
    testWidgets('no poster CTA when commerce is off (ADR-180)', (tester) async {
      await pumpSummary(
        tester,
        newCountries: [_country('GB')],
        newCodes: ['GB'],
      );
      expect(
        find.textContaining('Get a poster with your new discoveries'),
        findsNothing,
      );
      expect(find.textContaining('Create a travel card'), findsNothing);
    });

    testWidgets('shows Get a poster CTA in State A', (tester) async {
      await pumpSummary(
        tester,
        newCountries: [_country('GB')],
        newCodes: ['GB'],
        commerce: true,
      );
      expect(
        find.textContaining('Get a poster with your new discoveries'),
        findsOneWidget,
      );
    });

    testWidgets('Get a poster CTA not shown in State B', (tester) async {
      await pumpSummary(tester); // no new countries
      expect(
        find.textContaining('Get a poster with your new discoveries'),
        findsNothing,
      );
    });
  });

  group('ScanSummaryScreen — no travel-card nudge (celebrate, then tee)', () {
    testWidgets('no Create a travel card CTA in State A', (tester) async {
      await pumpSummary(
        tester,
        newCountries: [_country('GB')],
        newCodes: ['GB'],
      );
      expect(find.text('Create a travel card →'), findsNothing);
      expect(find.byKey(const Key('scan-celebrate')), findsOneWidget);
    });

    testWidgets('Create a travel card CTA not shown in State B', (
      tester,
    ) async {
      await pumpSummary(tester); // no new countries
      expect(find.text('Create a travel card →'), findsNothing);
    });
  });

  group('ScanSummaryScreen — flag timeline (M43)', () {
    testWidgets('shows flag emoji for GB in State A', (tester) async {
      await pumpSummary(tester, newCountries: [_country('GB')]);
      // 🇬🇧 rendered as large emoji in _FlagTimelineList
      expect(find.text('🇬🇧'), findsOneWidget);
    });

    testWidgets('shows flag emoji for each new country', (tester) async {
      await pumpSummary(tester, newCountries: [_country('GB'), _country('JP')]);
      expect(find.text('🇬🇧'), findsOneWidget);
      expect(find.text('🇯🇵'), findsOneWidget);
    });

    testWidgets('still shows country names in flag cards', (tester) async {
      await pumpSummary(tester, newCountries: [_country('DE'), _country('FR')]);
      expect(find.textContaining('Germany'), findsOneWidget);
      expect(find.textContaining('France'), findsOneWidget);
    });
  });

  group('ScanSummaryScreen — Journey reveal (M332)', () {
    testWidgets('no "See it on your Journey" with phase 2 off', (tester) async {
      await pumpSummary(
        tester,
        newCountries: [_country('JP')],
        newCodes: ['JP'],
        phase2: false,
      );
      await tester.pump();
      expect(find.byKey(const Key('scan-see-journey')), findsNothing);
    });

    testWidgets('"See it on your Journey" leaves the scan and posts a reveal', (
      tester,
    ) async {
      var done = 0;
      await pumpSummary(
        tester,
        newCountries: [_country('JP')],
        newCodes: ['JP'],
        phase2: true,
        onDone: () => done++,
      );
      await tester.pump();
      final button = find.byKey(const Key('scan-see-journey'));
      await tester.ensureVisible(button);
      await tester.tap(button);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(done, 1);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ScanSummaryScreen)),
      );
      final request = container.read(journeyRevealProvider);
      expect(request, isNotNull);
      expect(request!.newCodes, ['JP']);
      expect(container.read(celebrationQueueProvider).pending, isNotEmpty);
    });
  });
}
