import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/heritage_flags.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/core/ux_v3_flags.dart';
import 'package:mobile_flutter/data/achievement_repository.dart';
import 'package:mobile_flutter/data/db/roavvy_database.dart';
import 'package:mobile_flutter/data/firestore_sync_service.dart';
import 'package:mobile_flutter/data/visit_repository.dart';
import 'package:mobile_flutter/data/xp_repository.dart';
import 'package:mobile_flutter/features/map/map_screen.dart';
import 'package:mobile_flutter/features/memory/memory_anniversary_photo.dart';
import 'package:mobile_flutter/features/memory/memory_pulse_card.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

RoavvyDatabase _makeDb() => RoavvyDatabase(NativeDatabase.memory());

VisitRepository _makeRepo() => VisitRepository(_makeDb());

/// Pumps a [MapScreen] with all required providers overridden.
///
/// [mockUser] defaults to an anonymous user. Pass [signInWithAppleOverride]
/// to intercept the sign-in flow in tests (avoids platform channel).
/// [NoOpSyncService] is always injected to prevent real Firestore calls.
Widget _pumpMapScreen(
  VisitRepository repo, {
  MockUser? mockUser,
  Future<void> Function()? signInWithAppleOverride,
  List<MemoryAnniversaryPhoto> memories = const [],
  // M365 moves account/settings items to You (ux_v3_structure); these tests
  // cover the legacy menu unless they pass the flag.
  UxV3Flags uxV3 = const UxV3Flags(firstRun: true, habit: true),
}) {
  final user = mockUser ?? MockUser(isAnonymous: true, uid: 'anon-test-uid');
  final mockAuth = MockFirebaseAuth(signedIn: true, mockUser: user);
  final helperDb = _makeDb();
  return ProviderScope(
    overrides: [
      // M374 renames the chip with heritage_v2; these tests pin it off.
      heritageV2Provider.overrideWithValue(false),
      roavvyDatabaseProvider.overrideWithValue(helperDb),
      visitRepositoryProvider.overrideWithValue(repo),
      achievementRepositoryProvider.overrideWithValue(
        AchievementRepository(_makeDb()),
      ),
      xpRepositoryProvider.overrideWithValue(XpRepository(_makeDb())),
      polygonsProvider.overrideWithValue(const []),
      // M364 adds the banner slot / Stats story behind ux_v3_progress; these
      // tests cover the legacy layout.
      uxV3FlagsProvider.overrideWithValue(uxV3),
      authStateProvider.overrideWith((_) => mockAuth.authStateChanges()),
      // Prevent _ScanPromptGate from showing a modal that blocks overflow menu
      onboardingCompleteProvider.overrideWith((_) async => false),
      // Prevent photo_manager platform channel calls in tests
      todaysMemoriesProvider.overrideWith(
        (ref) => Future<List<MemoryAnniversaryPhoto>>.value(memories),
      ),
    ],
    child: MaterialApp(
      home: MapScreen(
        signInWithAppleOverride: signInWithAppleOverride,
        syncService: const NoOpSyncService(),
      ),
    ),
  );
}

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('MapScreen renders with empty repository; no crash', (
    tester,
  ) async {
    await tester.pumpWidget(_pumpMapScreen(_makeRepo()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(MapScreen), findsOneWidget);
  });

  // M355 B8: the memory card used to sit 4 px below the chips' top (+52 vs
  // +48) and covered the Daily Challenge chip.
  testWidgets('memory card sits below the Daily Challenge chip', (
    tester,
  ) async {
    final onError = FlutterError.onError;
    // The card's thumbnail needs the photo library, which tests do not have.
    FlutterError.onError = (d) {
      if (!d.toString().contains('photo_manager') &&
          !d.toString().contains('MissingPluginException')) {
        onError?.call(d);
      }
    };
    addTearDown(() => FlutterError.onError = onError);
    final repo = _makeRepo();
    await repo.clearAndSaveAllInferred([
      InferredCountryVisit(
        countryCode: 'GB',
        inferredAt: DateTime.utc(2024),
        photoCount: 5,
      ),
    ]);
    await tester.pumpWidget(
      _pumpMapScreen(
        repo,
        memories: [
          MemoryAnniversaryPhoto(
            assetId: 'a1',
            capturedAt: DateTime(DateTime.now().year - 2),
            countryCode: 'GB',
          ),
        ],
      ),
    );
    // Let the card's slide-in finish.
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    final chip = tester.getRect(find.text('Daily Challenge'));
    final card = tester.getRect(find.byType(MemoryPulseCard));
    expect(card.top, greaterThanOrEqualTo(chip.bottom));
    expect(card.overlaps(chip), isFalse);
    expect(
      kMapMemoryCardTop,
      greaterThanOrEqualTo(kMapChipRowTop + kMapChipRowHeight),
    );
    FlutterError.onError = onError;
  });

  testWidgets('MapScreen shows loading indicator before data resolves', (
    tester,
  ) async {
    await tester.pumpWidget(_pumpMapScreen(_makeRepo()));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  });
  // Note: tap-through-FlutterMap tests are not reliable in the test runner
  // because flutter_map's internal gesture recognizer does not respond to
  // tester.tap(). The tap → bottom sheet → display name flow is covered by
  // country_detail_sheet_test.dart, which exercises CountryDetailSheet directly.

  // ── Task 15: Map empty state ───────────────────────────────────────────────

  testWidgets('shows empty state overlay when no visits exist', (tester) async {
    await tester.pumpWidget(_pumpMapScreen(_makeRepo()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(
      find.text("Scan your photos to see where you've been"),
      findsOneWidget,
    );
    expect(find.text('Scan Photos'), findsOneWidget);
  });

  testWidgets('hides empty state when visits exist', (tester) async {
    final repo = _makeRepo();
    await repo.clearAndSaveAllInferred([
      InferredCountryVisit(
        countryCode: 'GB',
        inferredAt: DateTime.utc(2024),
        photoCount: 5,
      ),
    ]);

    await tester.pumpWidget(_pumpMapScreen(repo));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(
      find.text("Scan your photos to see where you've been"),
      findsNothing,
    );
  });

  // ── Task 14: Delete travel history ────────────────────────────────────────

  testWidgets('overflow menu is visible after map loads', (tester) async {
    await tester.pumpWidget(_pumpMapScreen(_makeRepo()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byIcon(Icons.more_vert), findsOneWidget);
  });

  testWidgets('tapping overflow shows Clear travel history item', (
    tester,
  ) async {
    await tester.pumpWidget(_pumpMapScreen(_makeRepo()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Clear travel history'), findsOneWidget);
  });

  testWidgets('confirming delete clears visits and shows empty state', (
    tester,
  ) async {
    // Use a taller surface so the overflow menu (8+ items when visits exist) fits.
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final repo = _makeRepo();
    await repo.clearAndSaveAllInferred([
      InferredCountryVisit(
        countryCode: 'GB',
        inferredAt: DateTime.utc(2024),
        photoCount: 5,
      ),
    ]);

    await tester.pumpWidget(_pumpMapScreen(repo));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(
      find.text("Scan your photos to see where you've been"),
      findsNothing,
    );

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.text('Clear travel history'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Delete all travel history?'), findsOneWidget);

    await tester.tap(find.text('Delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(
      find.text("Scan your photos to see where you've been"),
      findsOneWidget,
    );
  });

  // ── Task 18: Sign in with Apple ───────────────────────────────────────────

  testWidgets('overflow menu shows Sign in with Apple when anonymous', (
    tester,
  ) async {
    await tester.pumpWidget(_pumpMapScreen(_makeRepo()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Sign in with Apple'), findsOneWidget);
  });

  testWidgets('overflow menu shows Signed in with Apple when not anonymous', (
    tester,
  ) async {
    final signedInUser = MockUser(isAnonymous: false, uid: 'apple-uid');
    await tester.pumpWidget(
      _pumpMapScreen(_makeRepo(), mockUser: signedInUser),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Signed in with Apple'), findsOneWidget);
    expect(find.text('Sign in with Apple'), findsNothing);
  });

  testWidgets('tapping Sign in with Apple invokes sign-in callback', (
    tester,
  ) async {
    var invoked = false;
    await tester.pumpWidget(
      _pumpMapScreen(
        _makeRepo(),
        signInWithAppleOverride: () async => invoked = true,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.text('Sign in with Apple'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(invoked, isTrue);
  });

  // ── Task 26: Sign out ──────────────────────────────────────────────────────

  testWidgets('overflow menu shows Sign out item', (tester) async {
    await tester.pumpWidget(_pumpMapScreen(_makeRepo()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Sign out'), findsOneWidget);
  });

  // ── Task 28: Share travel card ─────────────────────────────────────────────

  testWidgets('overflow menu shows Share travel card when visits exist', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final repo = _makeRepo();
    await repo.clearAndSaveAllInferred([
      InferredCountryVisit(
        countryCode: 'GB',
        inferredAt: DateTime.utc(2024),
        photoCount: 1,
      ),
    ]);

    await tester.pumpWidget(_pumpMapScreen(repo));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Share travel card'), findsOneWidget);
  });

  testWidgets('overflow menu hides Share travel card when no visits', (
    tester,
  ) async {
    await tester.pumpWidget(_pumpMapScreen(_makeRepo()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Share travel card'), findsNothing);
  });

  // ── Task 31: Privacy & account ────────────────────────────────────────────

  testWidgets('overflow menu shows Privacy & account item', (tester) async {
    await tester.pumpWidget(_pumpMapScreen(_makeRepo()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Privacy & account'), findsOneWidget);
  });

  testWidgets('M365: with ux_v3_structure on the menu keeps map actions only', (
    tester,
  ) async {
    final repo = _makeRepo();
    await repo.clearAndSaveAllInferred([
      InferredCountryVisit(
        countryCode: 'GB',
        inferredAt: DateTime.utc(2024),
        photoCount: 1,
      ),
    ]);
    await tester.pumpWidget(
      _pumpMapScreen(repo, uxV3: const UxV3Flags(structure: true)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Share travel card'), findsOneWidget);
    for (final moved in [
      'Privacy & account',
      'Sign out',
      'Dark mode',
      'Light mode',
      'Clear travel history',
      'Sign in with Apple',
      'Signed in with Apple',
    ]) {
      expect(find.text(moved), findsNothing, reason: moved);
    }
  });

  testWidgets('Share my map link is no longer in the overflow menu', (
    tester,
  ) async {
    final repo = _makeRepo();
    await repo.clearAndSaveAllInferred([
      InferredCountryVisit(
        countryCode: 'GB',
        inferredAt: DateTime.utc(2024),
        photoCount: 1,
      ),
    ]);
    final signedInUser = MockUser(isAnonymous: false, uid: 'apple-uid');

    await tester.pumpWidget(_pumpMapScreen(repo, mockUser: signedInUser));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Share my map link'), findsNothing);
  });

  // ── M29: Commerce entry points ─────────────────────────────────────────────

  testWidgets('overflow menu shows Create card when visits exist', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final repo = _makeRepo();
    await repo.clearAndSaveAllInferred([
      InferredCountryVisit(
        countryCode: 'GB',
        inferredAt: DateTime.utc(2024),
        photoCount: 1,
      ),
    ]);

    await tester.pumpWidget(_pumpMapScreen(repo));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Create card'), findsOneWidget);
  });

  testWidgets('overflow menu hides Create card when no visits', (tester) async {
    await tester.pumpWidget(_pumpMapScreen(_makeRepo()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Create card'), findsNothing);
  });

  // ── M29: 30-day scan nudge banner ──────────────────────────────────────────

  testWidgets(
    'nudge banner shown when lastScanAt > 30 days ago and has visits',
    (tester) async {
      final repo = _makeRepo();
      await repo.clearAndSaveAllInferred([
        InferredCountryVisit(
          countryCode: 'GB',
          inferredAt: DateTime.utc(2024),
          photoCount: 1,
        ),
      ]);
      await repo.saveLastScanAt(
        DateTime.now().toUtc().subtract(const Duration(days: 31)),
      );

      await tester.pumpWidget(_pumpMapScreen(repo));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(
        find.text("It's been a while — time for a new scan"),
        findsOneWidget,
      );
      expect(
        find.text('Scan now'),
        findsWidgets,
      ); // nudge banner + scan prompt both show
    },
  );

  testWidgets('nudge banner not shown when lastScanAt is recent', (
    tester,
  ) async {
    final repo = _makeRepo();
    await repo.clearAndSaveAllInferred([
      InferredCountryVisit(
        countryCode: 'GB',
        inferredAt: DateTime.utc(2024),
        photoCount: 1,
      ),
    ]);
    await repo.saveLastScanAt(
      DateTime.now().toUtc().subtract(const Duration(days: 5)),
    );

    await tester.pumpWidget(_pumpMapScreen(repo));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text("It's been a while — time for a new scan"), findsNothing);
  });

  testWidgets('nudge banner not shown when no visits', (tester) async {
    final repo = _makeRepo();
    await repo.saveLastScanAt(
      DateTime.now().toUtc().subtract(const Duration(days: 31)),
    );

    await tester.pumpWidget(_pumpMapScreen(_makeRepo()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text("It's been a while — time for a new scan"), findsNothing);
  });

  testWidgets('tapping X on nudge banner dismisses it', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final repo = _makeRepo();
    await repo.clearAndSaveAllInferred([
      InferredCountryVisit(
        countryCode: 'GB',
        inferredAt: DateTime.utc(2024),
        photoCount: 1,
      ),
    ]);
    await repo.saveLastScanAt(
      DateTime.now().toUtc().subtract(const Duration(days: 31)),
    );

    await tester.pumpWidget(_pumpMapScreen(repo));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(
      find.text("It's been a while — time for a new scan"),
      findsOneWidget,
    );

    // _GlobeRotationToggle overlaps the close button's tap area, so invoke
    // the button directly instead of using tester.tap().
    final dismissBtn = tester.widget<IconButton>(
      find.byWidgetPredicate((w) => w is IconButton && w.tooltip == 'Dismiss'),
    );
    dismissBtn.onPressed!();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text("It's been a while — time for a new scan"), findsNothing);
  });

  // ── M43: DiscoverNewCountriesSheet ─────────────────────────────────────────

  group('DiscoverNewCountriesSheet widget', () {
    Future<void> pumpSheet(
      WidgetTester tester, {
      VoidCallback? onScanNow,
      VoidCallback? onLater,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DiscoverNewCountriesSheet(
              onScanNow: onScanNow ?? () {},
              onLater: onLater ?? () {},
            ),
          ),
        ),
      );
    }

    testWidgets('shows headline and body text', (tester) async {
      await pumpSheet(tester);
      expect(find.text('New countries may be waiting'), findsOneWidget);
      expect(
        find.textContaining("You haven't scanned in a while"),
        findsOneWidget,
      );
    });

    testWidgets('shows Scan now and Later buttons', (tester) async {
      await pumpSheet(tester);
      expect(find.text('Scan now'), findsOneWidget);
      expect(find.text('Later'), findsOneWidget);
    });

    testWidgets('Scan now calls onScanNow', (tester) async {
      var called = false;
      await pumpSheet(tester, onScanNow: () => called = true);
      await tester.tap(find.text('Scan now'));
      expect(called, isTrue);
    });

    testWidgets('Later calls onLater', (tester) async {
      var called = false;
      await pumpSheet(tester, onLater: () => called = true);
      await tester.tap(find.text('Later'));
      expect(called, isTrue);
    });
  });

  // ── M43: _ScanPromptGate integration ───────────────────────────────────────

  Widget pumpMapScreenWithPrompt({
    required bool onboardingDone,
    required DateTime? lastScanAt,
  }) {
    final mockAuth = MockFirebaseAuth(
      signedIn: true,
      mockUser: MockUser(isAnonymous: true, uid: 'anon'),
    );
    final helperDb = _makeDb();
    return ProviderScope(
      overrides: [
        heritageV2Provider.overrideWithValue(false),
        roavvyDatabaseProvider.overrideWithValue(helperDb),
        visitRepositoryProvider.overrideWithValue(_makeRepo()),
        achievementRepositoryProvider.overrideWithValue(
          AchievementRepository(_makeDb()),
        ),
        xpRepositoryProvider.overrideWithValue(XpRepository(_makeDb())),
        polygonsProvider.overrideWithValue(const []),
        authStateProvider.overrideWith((_) => mockAuth.authStateChanges()),
        onboardingCompleteProvider.overrideWith((_) async => onboardingDone),
        lastScanAtProvider.overrideWith((_) async => lastScanAt),
        todaysMemoriesProvider.overrideWith(
          (ref) => Future<List<MemoryAnniversaryPhoto>>.value([]),
        ),
      ],
      child: const MaterialApp(home: MapScreen(syncService: NoOpSyncService())),
    );
  }

  testWidgets('scan prompt shown when onboarding done and lastScanAt is null', (
    tester,
  ) async {
    await tester.pumpWidget(
      pumpMapScreenWithPrompt(onboardingDone: true, lastScanAt: null),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('New countries may be waiting'), findsOneWidget);
  });

  testWidgets('scan prompt shown when lastScanAt > 7 days ago', (tester) async {
    await tester.pumpWidget(
      pumpMapScreenWithPrompt(
        onboardingDone: true,
        lastScanAt: DateTime.now().subtract(const Duration(days: 10)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('New countries may be waiting'), findsOneWidget);
  });

  testWidgets('scan prompt not shown when lastScanAt is recent', (
    tester,
  ) async {
    await tester.pumpWidget(
      pumpMapScreenWithPrompt(
        onboardingDone: true,
        lastScanAt: DateTime.now().subtract(const Duration(days: 3)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('New countries may be waiting'), findsNothing);
  });

  testWidgets('scan prompt not shown when onboarding not complete', (
    tester,
  ) async {
    await tester.pumpWidget(
      pumpMapScreenWithPrompt(onboardingDone: false, lastScanAt: null),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('New countries may be waiting'), findsNothing);
  });

  testWidgets('scan prompt not shown when dismissed today', (tester) async {
    SharedPreferences.setMockInitialValues({
      'scan_prompt_dismissed_at': DateTime.now().toIso8601String(),
    });
    await tester.pumpWidget(
      pumpMapScreenWithPrompt(onboardingDone: true, lastScanAt: null),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('New countries may be waiting'), findsNothing);
  });
}
