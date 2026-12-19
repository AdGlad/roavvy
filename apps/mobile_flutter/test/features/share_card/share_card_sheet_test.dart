import 'dart:io';

import 'package:design_studio/design_studio.dart' show SignatureCatalog;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/commerce/commerce_flag.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/features/commerce_entry/commerce_entry.dart';
import 'package:mobile_flutter/features/share_card/lit_globe_style.dart';
import 'package:mobile_flutter/features/share_card/share_card_sheet.dart';
import 'package:mobile_flutter/features/share_card/share_card_style.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/my_tees_screen.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tees.dart';
import 'package:mobile_flutter/features/xp/xp_event.dart';
import 'package:mobile_flutter/features/xp/xp_notifier.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubXpNotifier extends StateNotifier<XpState> implements XpNotifier {
  _StubXpNotifier()
    : super(
        const XpState(
          totalXp: 900,
          level: 5,
          levelLabel: 'Globetrotter',
          progressFraction: 0.4,
          xpToNextLevel: 300,
        ),
      );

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

final _visits = [
  EffectiveVisitedCountry(
    countryCode: 'JP',
    hasPhotoEvidence: true,
    firstSeen: DateTime.utc(2016, 4, 1),
  ),
  EffectiveVisitedCountry(
    countryCode: 'FR',
    hasPhotoEvidence: true,
    firstSeen: DateTime.utc(2014, 6, 1),
  ),
];

List<Override> _overrides() => [
  effectiveVisitsProvider.overrideWith((ref) async => _visits),
  tripListProvider.overrideWith((ref) async => const <TripRecord>[]),
  xpNotifierProvider.overrideWith((_) => _StubXpNotifier()),
  authStateProvider.overrideWith((ref) => Stream.value(null)),
  shareCardStylesProvider.overrideWithValue([LitGlobeStyle(const [])]),
];

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('ShareCardSheet (M305)', () {
    testWidgets('opens on the Lit Globe story card and shares a PNG', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(430, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final sent = <(String, String)>[];
      var shared = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(),
          child: MaterialApp(
            home: Scaffold(
              body: ShareCardSheet(
                newCodes: const ['JP'],
                onShared: () => shared++,
                send: (path, text, _) async => sent.add((path, text)),
                tempDir: () async => Directory.systemTemp.createTemp('card'),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();

      expect(find.text('Share your travels'), findsOneWidget);
      expect(
        find.byKey(const Key('share-card-preview-lit_globe')),
        findsOneWidget,
      );
      // Level on by default; no name toggle without a name.
      final level = tester.widget<SwitchListTile>(
        find.byKey(const Key('share-card-show-level')),
      );
      expect(level.value, isTrue);
      expect(find.byKey(const Key('share-card-show-name')), findsNothing);

      // Switch to Post, then share.
      await tester.tap(find.text('Post 4:5'));
      await tester.pump();
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('share-card-share')));
        for (var i = 0; i < 40 && sent.isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      });
      await tester.pump();

      expect(sent, hasLength(1));
      expect(sent.single.$1, endsWith('roavvy-lit_globe-post.png'));
      expect(sent.single.$2, kShareCardText);
      expect(shared, 1);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('share_card.format'), ShareCardFormat.post.name);
    });
  });

  group('Honest empty states (M305)', () {
    testWidgets('Tees says designs are on the way when there are none', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ..._overrides(),
            signatureCatalogProvider.overrideWith(
              (ref) async => SignatureCatalog(const []),
            ),
            showDraftDesignsProvider.overrideWithValue(true),
            signatureTeeRenderServiceProvider.overrideWithValue(null),
          ],
          child: MaterialApp(home: MyTeesScreen(onOpenTee: (_, __) {})),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('my-tees-no-designs')), findsOneWidget);
      expect(find.byKey(const Key('my-tees-empty')), findsNothing);
    });

    testWidgets('"Make my travel shirt" explains when there is no design', (
      tester,
    ) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ..._overrides(),
            commerceEnabledProvider.overrideWithValue(true),
            signatureCatalogProvider.overrideWith(
              (ref) async => SignatureCatalog(const []),
            ),
            showDraftDesignsProvider.overrideWithValue(true),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (c) {
                  ctx = c;
                  return const SizedBox();
                },
              ),
            ),
          ),
        ),
      );
      await CommerceEntry.previewWearIt(ctx, const ['JP']);
      await tester.pump();
      expect(find.byKey(const Key('wear-it-no-designs')), findsOneWidget);
    });
  });
}
