import 'dart:async';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/commerce/commerce_flag.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/core/ux_v3_flags.dart';
import 'package:mobile_flutter/data/achievement_repository.dart';
import 'package:mobile_flutter/data/db/roavvy_database.dart';
import 'package:mobile_flutter/data/visit_repository.dart';
import 'package:mobile_flutter/features/journey/journey_flags.dart';
import 'package:mobile_flutter/features/settings/privacy_account_screen.dart';
import 'package:shared_models/shared_models.dart';

RoavvyDatabase _makeDb() => RoavvyDatabase(NativeDatabase.memory());
VisitRepository _makeRepo() => VisitRepository(_makeDb());

Widget _pumpScreen(
  VisitRepository repo, {
  MockUser? mockUser,
  Future<void> Function(String uid, {String? shareToken})?
  deleteAccountOverride,
  bool commerce = false,
  UxV3Flags uxV3 = UxV3Flags.off,
  JourneyFlags journeyFlags = const JourneyFlags(phase1: true),
}) {
  final user = mockUser ?? MockUser(isAnonymous: false, uid: 'apple-uid');
  final mockAuth = MockFirebaseAuth(signedIn: true, mockUser: user);
  return ProviderScope(
    overrides: [
      commerceBuildProvider.overrideWithValue(commerce),
      commerceRemoteSwitchProvider.overrideWithValue(true),
      // Phase 2 adds Journey switches; these tests cover the rest.
      journeyFlagsProvider.overrideWithValue(journeyFlags),
      // M366 adds a Notifications row with ux_v3_structure; pinned off here.
      uxV3FlagsProvider.overrideWithValue(uxV3),
      visitRepositoryProvider.overrideWithValue(repo),
      achievementRepositoryProvider.overrideWithValue(
        AchievementRepository(_makeDb()),
      ),
      polygonsProvider.overrideWithValue(const []),
      effectiveVisitsProvider.overrideWith(
        (_) async => <EffectiveVisitedCountry>[],
      ),
      authStateProvider.overrideWith((_) => mockAuth.authStateChanges()),
    ],
    child: MaterialApp(
      home: PrivacyAccountScreen(deleteAccountOverride: deleteAccountOverride),
    ),
  );
}

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  // ── Orders (ADR-180: hidden without commerce) ─────────────────────────────

  for (final commerce in [false, true]) {
    testWidgets('My orders ${commerce ? 'shown' : 'hidden'} when commerce is '
        '${commerce ? 'on' : 'off'}', (tester) async {
      tester.view.physicalSize = const Size(800, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_pumpScreen(_makeRepo(), commerce: commerce));
      await tester.pumpAndSettle();
      expect(find.text('Terms & Conditions'), findsOneWidget);
      expect(find.text('My orders'), commerce ? findsOneWidget : findsNothing);
    });
  }

  // M355 B10: Celebrations Full/Calm/Off no longer needs the Journey flag.
  for (final phase1 in [false, true]) {
    testWidgets('Celebrations setting shown with Journey phase1=$phase1', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _pumpScreen(_makeRepo(), journeyFlags: JourneyFlags(phase1: phase1)),
      );
      await tester.pumpAndSettle();
      expect(find.text('CELEBRATIONS'), findsOneWidget);
      expect(find.byKey(const Key('celebration-mode')), findsOneWidget);
    });
  }

  // ── Sharing section — inactive state ──────────────────────────────────────

  testWidgets('M365: Notifications moved to You (not here) with the flag on', (
    tester,
  ) async {
    await tester.pumpWidget(
      _pumpScreen(_makeRepo(), uxV3: const UxV3Flags(structure: true)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('notification-settings')), findsNothing);
  });

  testWidgets('M366: no Notifications row with the flag off', (tester) async {
    await tester.pumpWidget(_pumpScreen(_makeRepo()));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('notification-settings')), findsNothing);
  });

  testWidgets('hides Share your map while map sharing is off for v1.0', (
    tester,
  ) async {
    final repo = _makeRepo();

    await tester.pumpWidget(_pumpScreen(repo));
    await tester.pumpAndSettle();

    expect(find.text('Share your map'), findsNothing);
    expect(find.text('Create link'), findsNothing);
    expect(find.text('Your map is shared'), findsNothing);
  });

  // ── Sharing section — active state ────────────────────────────────────────

  testWidgets('shows Your map is shared when token exists', (tester) async {
    final repo = _makeRepo();
    await repo.saveShareToken('abcd1234-efgh-ijkl-mnop-qrstuvwxyz12');

    await tester.pumpWidget(_pumpScreen(repo));
    await tester.pumpAndSettle();

    expect(find.text('Your map is shared'), findsOneWidget);
    expect(find.text('Remove link'), findsOneWidget);
    expect(find.text('Share your map'), findsNothing);
  });

  // ── Remove link confirmation dialog ──────────────────────────────────────

  testWidgets('tapping Remove link shows confirmation dialog', (tester) async {
    final repo = _makeRepo();
    await repo.saveShareToken('abcd1234-efgh-ijkl-mnop-qrstuvwxyz12');

    await tester.pumpWidget(_pumpScreen(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Remove link'));
    await tester.pumpAndSettle();

    expect(find.text('Remove your sharing link?'), findsOneWidget);
    expect(find.text('Remove Link'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
  });

  testWidgets('cancelling removal keeps the active sharing state', (
    tester,
  ) async {
    final repo = _makeRepo();
    await repo.saveShareToken('abcd1234-efgh-ijkl-mnop-qrstuvwxyz12');

    await tester.pumpWidget(_pumpScreen(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Remove link'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('Your map is shared'), findsOneWidget);
  });

  testWidgets('confirming removal removes the sharing section (v1.0)', (
    tester,
  ) async {
    final repo = _makeRepo();
    await repo.saveShareToken('abcd1234-efgh-ijkl-mnop-qrstuvwxyz12');

    await tester.pumpWidget(_pumpScreen(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Remove link'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Remove Link'));
    await tester.pumpAndSettle();

    // Creating new links is off for v1.0, so nothing replaces it.
    expect(find.text('Share your map'), findsNothing);
    expect(find.text('Your map is shared'), findsNothing);
  });

  // ── Account section ───────────────────────────────────────────────────────

  testWidgets('M247: shows the account id, and copies it on tap', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    await tester.pumpWidget(_pumpScreen(_makeRepo()));
    await tester.pumpAndSettle();
    expect(find.text('apple-uid'), findsOneWidget);
    await tester.tap(find.byKey(const Key('account-id')));
    await tester.pumpAndSettle();
    expect(copied, 'apple-uid');
    expect(find.text('Account ID copied'), findsOneWidget);
  });

  testWidgets('shows Delete account row in Account section', (tester) async {
    await tester.pumpWidget(_pumpScreen(_makeRepo()));
    await tester.pumpAndSettle();

    expect(find.text('Delete account'), findsOneWidget);
  });

  testWidgets('tapping Delete account shows first confirmation dialog', (
    tester,
  ) async {
    await tester.pumpWidget(_pumpScreen(_makeRepo()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Delete account'));
    await tester.pumpAndSettle();

    expect(find.text('Delete your account?'), findsOneWidget);
    expect(find.text('Continue to delete…'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
  });

  testWidgets('tapping Continue to delete shows second confirmation dialog', (
    tester,
  ) async {
    await tester.pumpWidget(_pumpScreen(_makeRepo()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Delete account'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continue to delete…'));
    await tester.pumpAndSettle();

    expect(find.text('Are you sure?'), findsOneWidget);
    expect(find.text('Delete Account'), findsOneWidget);
  });

  testWidgets('tapping Delete Account shows loading dialog', (tester) async {
    // Use a Completer so deleteAccount never resolves during this test —
    // keeping the loading dialog visible for assertion.
    final completer = Completer<void>();

    await tester.pumpWidget(
      _pumpScreen(
        _makeRepo(),
        deleteAccountOverride: (uid, {shareToken}) => completer.future,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Delete account'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continue to delete…'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Delete Account'));
    await tester.pump(); // one frame to open the loading dialog

    expect(find.text('Deleting your account…'), findsOneWidget);

    // Complete the future so the test can finish cleanly.
    completer.complete();
    await tester.pumpAndSettle();
  });
}
