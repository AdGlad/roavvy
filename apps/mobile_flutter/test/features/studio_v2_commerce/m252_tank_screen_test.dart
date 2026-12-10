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
import 'package:shared_models/shared_models.dart';

/// M252 — Service Ribbons is the default design of a chest print; every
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
  bool tank = false,
  bool rib = false,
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
      (ref) async => MerchPrices(
        tshirtFromPrice: r'$39.00',
        tshirtMoney: const {'amount': '39.00', 'currencyCode': 'USD'},
        markFreeMoney:
            markFreeSold
                ? const {'amount': '5.00', 'currencyCode': 'USD'}
                : null,
        tankMoney:
            tank ? const {'amount': '34.00', 'currencyCode': 'USD'} : null,
        ribMoney: rib ? const {'amount': '36.00', 'currencyCode': 'USD'} : null,
      ),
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
  /// M252 — the women's racerback tank on the tee page.
  Future<List<(GarmentCartRequest, String)>> open(
    WidgetTester tester, {
    required bool tank,
    bool rib = false,
  }) async {
    await _tall(tester);
    final sent = <(GarmentCartRequest, String)>[];
    await tester.pumpWidget(
      _app(
        _overrides(tank: tank, rib: rib),
        SignatureTeeScreen(
          countryCode: 'jp',
          onAddToCart: (context, r, o) async {
            sent.add((r, o.size));
            return true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    return sent;
  }

  testWidgets('no tank in the store: the tee page is unchanged', (
    tester,
  ) async {
    await open(tester, tank: false);
    expect(find.byKey(const Key('tee-garment')), findsNothing);
    expect(find.byKey(const Key('tee-size-XS')), findsNothing);
    expect(find.byKey(const Key('tee-colour-Hot Pink')), findsNothing);
  });

  testWidgets("the women's tank: its colours, XS, its price, its order", (
    tester,
  ) async {
    final sent = await open(tester, tank: true);
    expect(find.byKey(const Key('tee-garment')), findsOneWidget);
    expect(find.byKey(const Key('tee-size-XS')), findsNothing);

    await _tapKey(tester, 'tee-garment-tank');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tee-size-XS')), findsOneWidget);
    expect(find.byKey(const Key('tee-colour-Hot Pink')), findsOneWidget);
    expect(find.textContaining(r'$34.00'), findsWidgets);

    await _tapKey(tester, 'tee-colour-Hot Pink');
    await tester.pump();
    await _tapKey(tester, 'tee-size-XS');
    await tester.pump();
    await _tapKey(tester, 'tee-add-to-cart');
    await tester.pumpAndSettle();

    final (r, size) = sent.single;
    expect(r.kind, GarmentKind.tank);
    expect(r.garmentColourName, 'Hot Pink');
    expect(size, 'XS');
    expect(r.title, endsWith('· Racerback tank'));
  });

  testWidgets('back to the tee: an XS choice is cleared', (tester) async {
    await open(tester, tank: true);
    await _tapKey(tester, 'tee-garment-tank');
    await tester.pumpAndSettle();
    await _tapKey(tester, 'tee-size-XS');
    await tester.pump();
    await _tapKey(tester, 'tee-garment-tee');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tee-size-XS')), findsNothing);
    expect(find.text('Shirt size not chosen'), findsOneWidget);
  });

  testWidgets('M253: the micro-rib tank beside the tee and racerback', (
    tester,
  ) async {
    final sent = await open(tester, tank: true, rib: true);
    expect(find.byKey(const Key('tee-garment-tee')), findsOneWidget);
    expect(find.byKey(const Key('tee-garment-tank')), findsOneWidget);
    expect(find.byKey(const Key('tee-garment-rib')), findsOneWidget);

    await _tapKey(tester, 'tee-garment-rib');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tee-colour-Baby Blue')), findsOneWidget);
    expect(find.byKey(const Key('tee-colour-Hot Pink')), findsNothing);
    expect(find.textContaining(r'$36.00'), findsWidgets);

    await _tapKey(tester, 'tee-colour-Navy');
    await tester.pump();
    await _tapKey(tester, 'tee-size-XS');
    await tester.pump();
    await _tapKey(tester, 'tee-add-to-cart');
    await tester.pumpAndSettle();
    final (r, size) = sent.single;
    expect(r.kind, GarmentKind.rib);
    expect(r.garmentColourName, 'Navy');
    expect(size, 'XS');
  });

  testWidgets('only the rib tank sold: two choices, no racerback', (
    tester,
  ) async {
    await open(tester, tank: false, rib: true);
    expect(find.byKey(const Key('tee-garment-rib')), findsOneWidget);
    expect(find.byKey(const Key('tee-garment-tank')), findsNothing);
  });
}
