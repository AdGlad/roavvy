// M298 (ADR-192): the tee page's price follows the options — one side or
// both, the shirt size, the mark — with each option's difference shown, and
// "What's included" itemising it. An older server (no price table) keeps
// the single price.
//
// Harness as in m236_front_back_designs_test: the real packs, nothing
// renders, nothing reaches Firebase or Shopify.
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
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tee_screen.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tees.dart';
import 'package:shared_models/shared_models.dart';

import 'tee_layout_helpers.dart';

/// A current server's answer for an Australian buyer (pricing.json).
MerchPrices _table() {
  Map<String, String> band(String low, String high) => {
    for (final s in const ['S', 'M', 'L', 'XL', '2XL'])
      s: s == '2XL' ? high : low,
  };
  return MerchPrices.fromJson({
    'tshirtPrice': {'amount': '49.99', 'currencyCode': 'AUD'},
    'markFreePrice': {'amount': '5.00', 'currencyCode': 'AUD'},
    'currency': 'AUD',
    'garments': {
      'tee': {'one': band('39.99', '44.99'), 'both': band('49.99', '54.99')},
    },
    'markFree': '5.00',
  });
}

/// An older server: one "from" price and the add-on.
const _old = MerchPrices(
  tshirtFromPrice: r'$39.00',
  tshirtMoney: {'amount': '39.00', 'currencyCode': 'USD'},
  markFreeMoney: {'amount': '5.00', 'currencyCode': 'USD'},
);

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

List<Override> _overrides(MerchPrices prices) {
  const commerce = true, legacy = false;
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
    shopifyPricingProvider.overrideWith((ref) async => prices),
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
  Future<void> open(WidgetTester tester, MerchPrices prices) async {
    await _tall(tester);
    await tester.pumpWidget(
      _app(
        _overrides(prices),
        SignatureTeeScreen(
          countryCode: 'JP',
          packId: 'torn_flag',
          onAddToCart: (context, req, o) async => true,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    await _tapKey(tester, key);
    await tester.pumpAndSettle();
  }

  String text(WidgetTester tester, String key) =>
      tester.widget<Text>(find.byKey(Key(key), skipOffstage: false)).data!;

  String price(WidgetTester tester) => text(tester, 'tee-price');

  testWidgets('toggling the back moves A\$39.99 <-> A\$49.99', (tester) async {
    await open(tester, _table());
    await setTeeLayout(tester, PrintLayoutPreset.back);
    expect(price(tester), 'AU\$39.99');
    expect(text(tester, 'tee-bar-sides'), 'One side · ');

    // The blank front's spots say what printing it adds.
    await chooseTeeSide(tester, PrintSide.front);
    expect(text(tester, 'layout-zone-delta-front-leftChest'), '+AU\$10.00');
    await tap(tester, 'layout-zone-front-leftChest');
    expect(price(tester), 'AU\$49.99');
    expect(text(tester, 'tee-bar-sides'), 'Front & back · ');
    // Now "None" says what clearing it saves.
    expect(text(tester, 'layout-zone-delta-front-none'), 'Save AU\$10.00');
    expect(
      find.byKey(const Key('layout-zone-delta-front-fullFront')),
      findsNothing,
    );

    await tap(tester, 'layout-zone-front-none');
    expect(price(tester), 'AU\$39.99');
  });

  testWidgets('2XL adds A\$5; removing the mark adds A\$5; the sheet adds up', (
    tester,
  ) async {
    await open(tester, _table());
    await setTeeLayout(tester, PrintLayoutPreset.crestAndBack);
    expect(price(tester), 'AU\$49.99');

    expect(text(tester, 'tee-size-delta-2XL'), '+AU\$5.00');
    expect(find.byKey(const Key('tee-size-delta-L')), findsNothing);
    await tap(tester, 'tee-size-L');
    expect(price(tester), 'AU\$49.99');
    await tap(tester, 'tee-size-2XL');
    expect(price(tester), 'AU\$54.99');

    await tap(tester, 'tee-mark');
    expect(price(tester), 'AU\$59.99');

    await tap(tester, 'tee-whats-included');
    expect(find.byKey(const Key('tee-included-sheet')), findsOneWidget);
    expect(text(tester, 'tee-included-base'), 'AU\$39.99');
    expect(text(tester, 'tee-included-back'), '+AU\$10.00');
    expect(text(tester, 'tee-included-size'), '+AU\$5.00');
    expect(text(tester, 'tee-included-mark'), '+AU\$5.00');
    expect(text(tester, 'tee-included-total'), 'AU\$59.99');
    expect(
      find.textContaining('Shipping calculated at checkout'),
      findsWidgets,
    );
  });

  testWidgets('an older server: the single price, no option prices', (
    tester,
  ) async {
    await open(tester, _old);
    await setTeeLayout(tester, PrintLayoutPreset.crestAndBack);
    expect(price(tester), r'$39.00');
    await tap(tester, 'tee-size-2XL');
    expect(price(tester), r'$39.00');
    expect(find.byKey(const Key('tee-size-delta-2XL')), findsNothing);
    expect(find.byKey(const Key('layout-zone-delta-back-none')), findsNothing);
    expect(find.byKey(const Key('tee-whats-included')), findsNothing);
    await tap(tester, 'tee-mark');
    expect(price(tester), r'$44.00');
  });
}
