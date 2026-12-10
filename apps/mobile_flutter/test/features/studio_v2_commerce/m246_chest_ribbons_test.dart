import 'dart:io';
import 'dart:ui' as ui;

import 'package:design_forge/design_forge.dart';
import 'package:design_forge_render/design_forge_render.dart';
import 'package:design_studio/design_studio.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'tee_layout_helpers.dart';
import 'package:mobile_flutter/core/commerce/commerce_flag.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/features/merch/shopify_pricing_repository.dart';
import 'package:mobile_flutter/features/studio_v2/commerce/garment_cart_request.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tee_screen.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tees.dart';
import 'package:shared_models/shared_models.dart';

/// M246 — Service Ribbons is the default design of a chest print; every
/// other design can still be chosen.
///
/// The real packs are read from the package. Nothing renders and nothing
/// reaches Firebase or Shopify.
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
final SignatureRecipe _ribbons = _load('service_ribbons');
final SignatureRecipe _grid = _load('flag_grid');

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
      (ref) async => SignatureCatalog([_torn, _stamp, _pair, _ribbons, _grid]),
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
  Future<List<GarmentCartRequest>> open(WidgetTester tester) async {
    await _tall(tester);
    final sent = <GarmentCartRequest>[];
    await tester.pumpWidget(
      _app(
        _overrides(),
        SignatureTeeScreen(
          countryCode: 'JP',
          packId: 'torn_flag',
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

  Future<void> tap(WidgetTester tester, String key) async {
    await _tapKey(tester, key);
    await tester.pumpAndSettle();
  }

  Future<void> preset(WidgetTester tester, PrintLayoutPreset p) =>
      setTeeLayout(tester, p);

  Future<GarmentCartRequest> addToCart(
    WidgetTester tester,
    List<GarmentCartRequest> sent,
  ) async {
    await tap(tester, 'tee-size-M');
    await tap(tester, 'tee-add-to-cart');
    return sent.last;
  }

  testWidgets('M266: opens on ribbons at the left chest, stamps on the back', (
    tester,
  ) async {
    await _tall(tester);
    final sent = <GarmentCartRequest>[];
    await tester.pumpWidget(
      _app(
        _overrides(),
        SignatureTeeScreen(
          countryCode: 'JP',
          onAddToCart: (context, req, o) async {
            sent.add(req);
            return true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final r = await addToCart(tester, sent);
    expect(r.layout!.front, const ZonePrint(PrintZone.leftChest));
    expect(r.layout!.back, const ZonePrint(PrintZone.fullBack));
    expect(r.designRef!['packId'], 'passport_stamp');
    expect(r.designRef!['frontPackId'], 'service_ribbons');
  });

  test('one country gets one ribbon; Flag Grid stays a group design', () {
    final tees = teesFor([_torn, _ribbons, _grid], 'JP');
    expect([for (final t in tees) t.pack.id], ['torn_flag', 'service_ribbons']);
    final ribbon = tees.last.recipe;
    expect([for (final f in ribbon.content.flags) f.code], ['jp']);
    expect(chestDefaultTee(tees)!.pack.id, kChestDefaultPackId);
  });

  test('a chest print is a left or right chest front', () {
    expect(printsOnChest(PrintLayoutPreset.crestAndBack.layout), isTrue);
    expect(printsOnChest(PrintLayoutPreset.crest.layout), isTrue);
    expect(printsOnChest(PrintLayoutPreset.frontAndBack.layout), isFalse);
    expect(printsOnChest(PrintLayoutPreset.back.layout), isFalse);
  });

  testWidgets('Crest + back: ribbons on the chest, the design on the back', (
    tester,
  ) async {
    final sent = await open(tester);
    await preset(tester, PrintLayoutPreset.crestAndBack);
    final r = await addToCart(tester, sent);
    expect(r.designRef!['packId'], 'torn_flag');
    expect(r.designRef!['frontPackId'], 'service_ribbons');
    expect(r.title, 'Japan · ${_torn.title} + ${_ribbons.title}');
  });

  testWidgets('Crest only: the ribbon; the back brings the design back', (
    tester,
  ) async {
    final sent = await open(tester);
    await preset(tester, PrintLayoutPreset.crest);
    var r = await addToCart(tester, sent);
    expect(r.designRef!['packId'], 'service_ribbons');
    expect(r.designRef!.containsKey('frontPackId'), isFalse);

    await preset(tester, PrintLayoutPreset.crestAndBack);
    r = await addToCart(tester, sent);
    expect(r.designRef!['packId'], 'torn_flag');
    expect(r.designRef!['frontPackId'], 'service_ribbons');
  });

  testWidgets('any other chest design can be chosen, and is kept', (
    tester,
  ) async {
    final sent = await open(tester);
    await preset(tester, PrintLayoutPreset.crestAndBack);
    await tap(tester, 'tee-design-side-front');
    await tap(tester, 'tee-design-passport_stamp');
    var r = await addToCart(tester, sent);
    expect(r.designRef!['frontPackId'], 'passport_stamp');

    // The same design on both faces is a choice too.
    await tap(tester, 'tee-design-torn_flag');
    r = await addToCart(tester, sent);
    expect(r.designRef!.containsKey('frontPackId'), isFalse);

    // Chosen once, the chest keeps the traveller's design.
    await preset(tester, PrintLayoutPreset.crest);
    r = await addToCart(tester, sent);
    expect(r.designRef!['packId'], 'torn_flag');
  });

  testWidgets('a new back design keeps the ribbons on the chest', (
    tester,
  ) async {
    final sent = await open(tester);
    await preset(tester, PrintLayoutPreset.crestAndBack);
    await tap(tester, 'tee-design-passport_stamp');
    final r = await addToCart(tester, sent);
    expect(r.designRef!['packId'], 'passport_stamp');
    expect(r.designRef!['frontPackId'], 'service_ribbons');
  });

  testWidgets('a full front is not a chest print: no ribbons default', (
    tester,
  ) async {
    final sent = await open(tester);
    await preset(tester, PrintLayoutPreset.frontAndBack);
    final r = await addToCart(tester, sent);
    expect(r.designRef!.containsKey('frontPackId'), isFalse);
  });
}
