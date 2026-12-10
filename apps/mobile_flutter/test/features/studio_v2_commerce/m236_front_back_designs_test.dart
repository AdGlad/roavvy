import 'dart:io';
import 'dart:ui' as ui;

import 'package:design_forge/design_forge.dart';
import 'package:design_forge_render/design_forge_render.dart';
import 'package:design_studio/design_studio.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/commerce/commerce_flag.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/features/merch/shopify_pricing_repository.dart';
import 'package:mobile_flutter/features/studio_v2/commerce/garment_cart_request.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tee_screen.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tees.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/tee_reorder.dart';
import 'package:shared_models/shared_models.dart';

/// M236 — a different design on the front and the back of a Signature tee.
///
/// The real `torn_flag` and `passport_stamp` packs are read from the package.
/// Nothing renders and nothing reaches Firebase or Shopify.
SignatureRecipe _load(String id) => SignaturePackCodec.decode(
  File(
    '../../packages/design_studio/assets/signature/$id.pack.json',
  ).readAsStringSync(),
);
final SignatureRecipe _torn = _load('torn_flag');
final SignatureRecipe _stamp = _load('passport_stamp');

SignatureRecipe _pairPack() {
  final json = deepCopyJson(_torn.base) as Map<String, Object?>;
  (json['content']! as Map<String, Object?>)['flags'] = [
    {'code': '{{countryA}}', 'weight': 1.0},
    {'code': '{{countryB}}', 'weight': 1.0},
  ];
  return SignatureRecipe(
    id: 'test_pair',
    title: 'Test Pair',
    version: 1,
    status: SignatureStatus.draft,
    base: json,
    countries: 2,
    samplePairs: const ['us+co'],
  );
}

final SignatureRecipe _pair = _pairPack();

class _NoRender implements AssetResolver {
  @override
  Future<ui.Image> resolveFlag(
    String code, {
    required int width,
    required int height,
  }) => Future.error(UnsupportedError('no rendering in widget tests'));
  @override
  Future<ui.Image?> resolveClipMask(
    ClipShape shape,
    String? code, {
    required int width,
    required int height,
  }) async => null;
  @override
  Future<ui.Image?> resolvePassportCollage(
    List<PassportStampRef> stamps, {
    required int width,
    required int height,
    int seed = 0,
    double scatter = 0.5,
    double stampScale = 1.0,
    PassportInk ink = PassportInk.flag,
  }) async => null;
}

List<Override> _overrides({
  bool commerce = true,
  bool legacy = false,
  bool markFreeSold = true,
}) {
  final user = MockUser(isAnonymous: false, uid: 'test-uid');
  final auth = MockFirebaseAuth(signedIn: true, mockUser: user);
  return [
    commerceBuildProvider.overrideWithValue(commerce),
    commerceRemoteSwitchProvider.overrideWithValue(true),
    legacyMerchBuildProvider.overrideWithValue(legacy),
    authStateProvider.overrideWith((_) => auth.authStateChanges()),
    signatureCatalogProvider.overrideWith(
      (ref) async => SignatureCatalog([_torn, _stamp, _pair]),
    ),
    signatureTeeRenderServiceProvider.overrideWithValue(
      RenderService(_NoRender()),
    ),
    shopifyPricingProvider.overrideWith(
      (ref) async =>
          markFreeSold
              ? const MerchPrices(
                tshirtFromPrice: r'$39.00',
                tshirtMoney: {'amount': '39.00', 'currencyCode': 'USD'},
                markFreeMoney: {'amount': '5.00', 'currencyCode': 'USD'},
              )
              : const MerchPrices(tshirtFromPrice: r'$39.00'),
    ),
    effectiveVisitsProvider.overrideWith((ref) async => const []),
    // A Japan trip, so Passport Stamp (which needs one) is offered too.
    tripListProvider.overrideWith(
      (ref) async => [
        TripRecord(
          id: 'jp1',
          countryCode: 'JP',
          startedOn: DateTime(2024, 3, 12),
          endedOn: DateTime(2024, 3, 26),
          photoCount: 40,
          isManual: false,
        ),
      ],
    ),
  ];
}

Widget _app(List<Override> overrides, Widget home) =>
    ProviderScope(overrides: overrides, child: MaterialApp(home: home));

Future<void> _tall(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(430, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  final f = find.byKey(Key(key), skipOffstage: false);
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
}

void main() {
  Future<List<GarmentCartRequest>> open(
    WidgetTester tester, {
    TeeReorder? reorder,
  }) async {
    await _tall(tester);
    final sent = <GarmentCartRequest>[];
    await tester.pumpWidget(
      _app(
        _overrides(),
        SignatureTeeScreen(
          countryCode: reorder?.countryCode ?? 'JP',
          packId: reorder?.packId ?? 'torn_flag',
          reorder: reorder,
          onAddToCart: (context, req, o) async {
            sent.add(req);
            return true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    return sent;
  }

  Future<void> preset(WidgetTester tester, PrintLayoutPreset p) async {
    await _tapKey(tester, 'layout-preset-${p.name}');
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    await _tapKey(tester, key);
    await tester.pumpAndSettle();
  }

  Future<GarmentCartRequest> addToCart(
    WidgetTester tester,
    List<GarmentCartRequest> sent,
  ) async {
    await tap(tester, 'tee-size-M');
    await tap(tester, 'tee-add-to-cart');
    return sent.last;
  }

  bool selected(WidgetTester tester, String packId) =>
      tester
          .widget<Semantics>(
            find
                .descendant(
                  of: find.byKey(
                    Key('tee-design-$packId'),
                    skipOffstage: false,
                  ),
                  matching: find.byType(Semantics),
                  skipOffstage: false,
                )
                .first,
          )
          .properties
          .selected ??
      false;

  String? hero(GarmentCartRequest r) => r.session.hero.recipeId;
  String? front(GarmentCartRequest r) => r.session.frontFace.recipeId;

  final both = '${_torn.title} + ${_stamp.title}';

  testWidgets('one face printing: one design, no front/back choice', (
    tester,
  ) async {
    final sent = await open(tester);
    await preset(tester, PrintLayoutPreset.back);
    expect(find.byKey(const Key('tee-design-side')), findsNothing);
    final r = await addToCart(tester, sent);
    expect(r.designRef!.containsKey('frontPackId'), isFalse);
    expect(r.title, 'Japan · ${_torn.title}');
  });

  testWidgets('front + back: the front gets its own design', (tester) async {
    final sent = await open(tester);
    await preset(tester, PrintLayoutPreset.crestAndBack);
    expect(find.byKey(const Key('tee-design-side')), findsOneWidget);

    await tap(tester, 'tee-design-side-front');
    // The front is what's being chosen for, and shows on the shirt.
    expect(find.byKey(const Key('tee-face-front')), findsOneWidget);
    await tap(tester, 'tee-design-passport_stamp');
    expect(selected(tester, 'passport_stamp'), isTrue);
    expect(find.text('$both · Japan'), findsOneWidget);

    // The back still has Torn Flag.
    await tap(tester, 'tee-design-side-back');
    expect(selected(tester, 'torn_flag'), isTrue);
    expect(find.byKey(const Key('tee-face-back')), findsOneWidget);

    final r = await addToCart(tester, sent);
    expect(r.title, 'Japan · $both');
    expect(r.layout!.preset, PrintLayoutPreset.crestAndBack);
    expect(hero(r), isNot(front(r)));
    expect(r.designRef!['packId'], 'torn_flag');
    expect(r.designRef!['frontPackId'], 'passport_stamp');
  });

  testWidgets('a new back design keeps the front and the layout', (
    tester,
  ) async {
    final sent = await open(tester);
    await preset(tester, PrintLayoutPreset.frontAndBack);
    final before = await addToCart(tester, sent);
    // Back is chosen for by default.
    await tap(tester, 'tee-design-passport_stamp');
    final r = await addToCart(tester, sent);
    expect(r.layout!.preset, PrintLayoutPreset.frontAndBack);
    expect(r.designRef!['packId'], 'passport_stamp');
    expect(r.designRef!['frontPackId'], 'torn_flag');
    expect(front(r), front(before));
    expect(hero(r), isNot(hero(before)));
  });

  testWidgets('choosing the same design again: one design on both', (
    tester,
  ) async {
    final sent = await open(tester);
    await preset(tester, PrintLayoutPreset.frontAndBack);
    await tap(tester, 'tee-design-side-front');
    await tap(tester, 'tee-design-passport_stamp');
    await tap(tester, 'tee-design-torn_flag');
    final r = await addToCart(tester, sent);
    expect(r.designRef!.containsKey('frontPackId'), isFalse);
    expect(r.title, 'Japan · ${_torn.title}');
  });

  testWidgets('down to the front only: the front design is kept', (
    tester,
  ) async {
    final sent = await open(tester);
    await preset(tester, PrintLayoutPreset.crestAndBack);
    await tap(tester, 'tee-design-side-front');
    await tap(tester, 'tee-design-passport_stamp');
    await preset(tester, PrintLayoutPreset.crest);
    expect(find.byKey(const Key('tee-design-side')), findsNothing);
    final r = await addToCart(tester, sent);
    expect(r.designRef!['packId'], 'passport_stamp');
    expect(r.designRef!.containsKey('frontPackId'), isFalse);
    expect(r.layout!.preset, PrintLayoutPreset.crest);
    expect(r.title, 'Japan · ${_stamp.title}');
  });

  testWidgets('down to the back only: the back design is kept', (tester) async {
    final sent = await open(tester);
    await preset(tester, PrintLayoutPreset.crestAndBack);
    await tap(tester, 'tee-design-side-front');
    await tap(tester, 'tee-design-passport_stamp');
    await preset(tester, PrintLayoutPreset.back);
    final r = await addToCart(tester, sent);
    expect(r.designRef!['packId'], 'torn_flag');
    expect(r.designRef!.containsKey('frontPackId'), isFalse);
    expect(r.renderFrontArtwork, isNull);
  });

  group('Buy again', () {
    test('saves and reads the front design', () {
      final saved = TeeReorder.forOrder(
        TeeReorder.designRef(
          packId: 'torn_flag',
          countryCode: 'JP',
          frontPackId: 'passport_stamp',
        ),
        layout: PrintLayoutPreset.crestAndBack.layout,
        garmentHex: '#0E0E0E',
        garmentName: 'Black',
        size: 'L',
        quantity: 1,
      );
      final r = TeeReorder.fromJson(saved)!;
      expect(r.packId, 'torn_flag');
      expect(r.frontPackId, 'passport_stamp');
      // One design on both faces saves no front design.
      expect(
        TeeReorder.designRef(
          packId: 'torn_flag',
          countryCode: 'JP',
          frontPackId: 'torn_flag',
        ).containsKey('frontPackId'),
        isFalse,
      );
    });

    testWidgets('reopens with both designs', (tester) async {
      final reorder =
          TeeReorder.fromJson(
            TeeReorder.forOrder(
              TeeReorder.designRef(
                packId: 'torn_flag',
                countryCode: 'JP',
                frontPackId: 'passport_stamp',
              ),
              layout: PrintLayoutPreset.crestAndBack.layout,
              garmentHex: '#0E0E0E',
              garmentName: 'Black',
              size: 'L',
              quantity: 1,
            ),
          )!;
      final sent = await open(tester, reorder: reorder);
      expect(find.text('$both · Japan'), findsOneWidget);
      await tap(tester, 'tee-add-to-cart');
      final r = sent.single;
      expect(r.designRef!['frontPackId'], 'passport_stamp');
      expect(hero(r), isNot(front(r)));
    });
  });
}
