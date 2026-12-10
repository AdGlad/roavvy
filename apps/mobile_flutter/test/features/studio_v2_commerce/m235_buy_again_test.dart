import 'dart:io';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:design_forge/design_forge.dart';
import 'package:design_forge_render/design_forge_render.dart';
import 'package:design_studio/design_studio.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/commerce/commerce_flag.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/features/merch/merch_orders_screen.dart';
import 'package:mobile_flutter/features/merch/merch_variant_lookup.dart';
import 'package:mobile_flutter/features/merch/shopify_pricing_repository.dart';
import 'package:mobile_flutter/features/studio_v2/commerce/garment_cart_request.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tee_screen.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tees.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/tee_reorder.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/studio_v2_cart_service.dart';
import 'package:shared_models/shared_models.dart';

/// M235 — "Buy again" from My orders.
///
/// The real `torn_flag` and `passport_stamp` packs are read from the package,
/// plus a test-only two-country pack (no pair pack ships yet). Nothing
/// renders and nothing reaches Firebase or Shopify.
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
    tripListProvider.overrideWith((ref) async => const <TripRecord>[]),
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

const _crestNoMark = PrintLayout(
  front: ZonePrint(PrintZone.leftChest),
  back: ZonePrint(PrintZone.fullBack, scale: 0.8),
  brandMark: false,
);

/// What the cart saves for a tee (M235): Japan, Torn Flag, crest +
/// back at 80%, no Roavvy mark, a Navy shirt, size L.
Map<String, Object?> _saved({
  String packId = 'torn_flag',
  List<String> countries = const ['JP'],
  PrintLayout layout = _crestNoMark,
}) => TeeReorder.forOrder(
  TeeReorder.designRef(
    packId: packId,
    countryCode: countries.first,
    pairWith: countries.length == 2 ? countries[1] : null,
  ),
  layout: layout,
  garmentHex: '#0F1830',
  garmentName: 'Navy',
  size: 'L',
  quantity: 1,
  title: 'Japan · Torn Flag',
);

/// A cart item from before M235: no teeDesign, the older fields only.
Map<String, dynamic> _legacyCartItem({
  String? title = 'Japan · Torn Flag',
  String? colour = 'Blue',
  String? size = 'XL',
  List<String> faces = const [],
}) => {
  'selectedCountryCodes': ['jp'],
  if (colour != null) 'colour': colour,
  if (size != null) 'size': size,
  if (title != null) 'title': title,
  'studioV2': {
    'garmentId': 'g1',
    'configId': 'c1',
    'faces': [
      for (final id in faces) {'placement': 'backFull', 'recipeId': id},
    ],
  },
};

void main() {
  group('TeeReorder: what an order saves', () {
    test('round-trips the design, layout, mark, shirt and size', () {
      final r = TeeReorder.fromJson(_saved())!;
      expect(r.complete, isTrue);
      expect(r.packId, 'torn_flag');
      expect(r.countries, ['JP']);
      expect(r.pairWith, isNull);
      expect(r.layout, _crestNoMark);
      expect(r.layout!.chargesMarkFree, isTrue);
      expect(r.garmentIn(teeGarments), ('#0F1830', 'Navy'));
      expect(r.sizeToOffer, 'L');
      expect(r.title, 'Japan · Torn Flag');
    });

    test('a pair keeps its print order', () {
      final r =
          TeeReorder.fromJson(
            _saved(packId: 'test_pair', countries: ['gr', 'it']),
          )!;
      expect(r.countries, ['GR', 'IT']);
      expect(r.countryCode, 'GR');
      expect(r.pairWith, 'IT');
    });

    test('the order wins over its cart item; either is enough', () {
      final fromOrder = TeeReorder.fromSaved(
        config: {TeeReorder.field: _saved()},
        cartItem: {TeeReorder.field: _saved(packId: 'passport_stamp')},
      );
      expect(fromOrder!.packId, 'torn_flag');
      final fromCart = TeeReorder.fromSaved(
        config: const {},
        cartItem: {TeeReorder.field: _saved(packId: 'passport_stamp')},
      );
      expect(fromCart!.packId, 'passport_stamp');
    });

    test('malformed saved data is not a reorder', () {
      expect(TeeReorder.fromJson(null), isNull);
      expect(TeeReorder.fromJson({'countries': []}), isNull);
      // More countries than any design shows (M241 allows groups).
      expect(
        TeeReorder.fromJson({
          'countries': [
            for (var i = 0; i < TeeReorder.maxCountries + 1; i++)
              String.fromCharCodes([65 + i % 26, 65 + i ~/ 26]),
          ],
        }),
        isNull,
      );
    });

    test('a size the store no longer sells is not preselected', () {
      final r = TeeReorder.fromJson({..._saved(), 'size': '5XL'})!;
      expect(r.sizeToOffer, isNull);
    });
  });

  group('TeeReorder: orders from before M235', () {
    test('rebuilt from the cart item, marked incomplete', () {
      final r =
          TeeReorder.fromSaved(
            config: const {'quantity': 1},
            cartItem: _legacyCartItem(),
          )!;
      expect(r.complete, isFalse);
      expect(r.packId, isNull);
      expect(r.layout, isNull);
      expect(r.countries, ['JP']);
      // 'Blue' is the store's name for Navy.
      expect(r.garmentIn(teeGarments), ('#0F1830', 'Navy'));
      expect(r.sizeToOffer, 'XL');
    });

    test('colour and size from the variant when the cart item lacks them', () {
      final gid = tshirtGids[('White', 'M')]!;
      final r =
          TeeReorder.fromSaved(
            config: {'variantId': gid},
            cartItem: _legacyCartItem(colour: null, size: null),
          )!;
      expect(r.storeColour, 'White');
      expect(r.sizeToOffer, 'M');
    });

    test('a legacy (V1) order — no Studio V2 design — is not re-buyable', () {
      expect(
        TeeReorder.fromSaved(
          config: const {
            'selectedCountryCodes': ['JP'],
            'variantId': 'gid://x',
          },
          cartItem: const {
            'colour': 'Black',
            'size': 'M',
            'selectedCountryCodes': ['JP'],
          },
        ),
        isNull,
      );
      expect(TeeReorder.fromSaved(), isNull);
    });
  });

  group('TeeReorder.teeIn: finding the design', () {
    late List<SignatureTee> tees;
    setUp(() => tees = teesFor([_torn, _stamp], 'JP'));

    test('by pack id; a pack no longer offered is null', () {
      expect(TeeReorder.fromJson(_saved())!.teeIn(tees)!.pack.id, 'torn_flag');
      expect(
        TeeReorder.fromJson(_saved(packId: 'retired'))!.teeIn(tees),
        isNull,
      );
    });

    test('an older order: by a printed recipe id', () {
      final torn = tees.firstWhere((t) => t.pack.id == 'torn_flag');
      final r =
          TeeReorder.fromSaved(
            cartItem: _legacyCartItem(
              title: null,
              faces: [torn.recipe.recipeId],
            ),
          )!;
      expect(r.teeIn(tees)!.pack.id, 'torn_flag');
    });

    test('an older order: by the pack title in its title', () {
      final r = TeeReorder.fromSaved(cartItem: _legacyCartItem())!;
      expect(r.teeIn(tees)!.pack.id, 'torn_flag');
    });
  });

  group('the tee page, bought again', () {
    Future<(List<GarmentCartRequest>, List<StudioV2PurchaseOptions>)> open(
      WidgetTester tester,
      TeeReorder r, {
      bool markFreeSold = true,
    }) async {
      await _tall(tester);
      final sent = <GarmentCartRequest>[];
      final opts = <StudioV2PurchaseOptions>[];
      await tester.pumpWidget(
        _app(
          _overrides(markFreeSold: markFreeSold),
          SignatureTeeScreen(
            countryCode: r.countryCode,
            pairWith: r.pairWith,
            packId: r.packId,
            reorder: r,
            onAddToCart: (context, req, o) async {
              sent.add(req);
              opts.add(o);
              return true;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      return (sent, opts);
    }

    testWidgets('opens exactly as ordered and adds it through the cart', (
      tester,
    ) async {
      final (sent, opts) = await open(tester, TeeReorder.fromJson(_saved())!);
      expect(
        find.textContaining('Buying again: same design, shirt and size'),
        findsOneWidget,
      );
      expect(find.text('Colour  Navy', findRichText: true), findsOneWidget);
      expect(
        tester.widget<ChoiceChip>(find.byKey(const Key('tee-size-L'))).selected,
        isTrue,
      );
      // Mark removed: the shown price includes the add-on.
      expect(
        tester.widget<Text>(find.byKey(const Key('tee-price'))).data,
        r'$44.00',
      );
      // The size is preselected, so it can go straight to the cart.
      await _tapKey(tester, 'tee-add-to-cart');
      await tester.pumpAndSettle();
      final r = sent.single;
      expect(r.title, 'Japan · Torn Flag');
      expect(r.garmentColourName, 'Navy');
      expect(r.layout, _crestNoMark);
      expect(opts.single.size, 'L');
      // And it is saved again, so it can be bought again.
      expect(r.designRef!['packId'], 'torn_flag');
    });

    testWidgets('anything can be changed first', (tester) async {
      final (sent, opts) = await open(tester, TeeReorder.fromJson(_saved())!);
      await _tapKey(tester, 'tee-colour-White');
      await _tapKey(tester, 'tee-size-M');
      await tester.pump();
      await _tapKey(tester, 'tee-add-to-cart');
      await tester.pumpAndSettle();
      expect(sent.single.garmentColourName, 'White');
      expect(opts.single.size, 'M');
    });

    testWidgets('an older order opens on its matched design, softly noted', (
      tester,
    ) async {
      final (sent, opts) = await open(
        tester,
        TeeReorder.fromSaved(cartItem: _legacyCartItem())!,
      );
      expect(find.textContaining("we've matched your design"), findsOneWidget);
      expect(find.text('Colour  Navy', findRichText: true), findsOneWidget);
      await _tapKey(tester, 'tee-add-to-cart');
      await tester.pumpAndSettle();
      expect(sent.single.title, 'Japan · Torn Flag');
      expect(opts.single.size, 'XL');
    });

    testWidgets('a design no longer offered: the current one, kindly said', (
      tester,
    ) async {
      await open(tester, TeeReorder.fromJson(_saved(packId: 'retired'))!);
      expect(
        find.textContaining('That design is no longer available'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('tee-add-to-cart')), findsOneWidget);
    });

    testWidgets('mark-free where removal is not sold: the mark is back on', (
      tester,
    ) async {
      final (sent, _) = await open(
        tester,
        TeeReorder.fromJson(_saved())!,
        markFreeSold: false,
      );
      expect(find.textContaining('The Roavvy mark is back on'), findsOneWidget);
      await _tapKey(tester, 'tee-add-to-cart');
      await tester.pumpAndSettle();
      expect(sent.single.layout!.brandMark, isTrue);
      expect(sent.single.layout!.chargesMarkFree, isFalse);
    });

    testWidgets('a pair opens as the same pair, in the same order', (
      tester,
    ) async {
      final (sent, _) = await open(
        tester,
        TeeReorder.fromJson(
          _saved(
            packId: 'test_pair',
            countries: ['GR', 'IT'],
            layout: PrintLayout.standard,
          ),
        )!,
      );
      expect(find.byKey(const Key('tee-pair-a')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('tee-pair-a'))).data,
        'Greece',
      );
      await _tapKey(tester, 'tee-add-to-cart');
      await tester.pumpAndSettle();
      expect(sent.single.designRef!['countries'], ['GR', 'IT']);
      expect(sent.single.designRef!['packId'], 'test_pair');
    });
  });

  group('My orders: Buy again', () {
    MerchOrderSummary order({TeeReorder? reorder}) => MerchOrderSummary(
      configId: 'cfg-1',
      productName: 'Japan · Torn Flag',
      countryCount: 1,
      createdAt: DateTime(2026, 12, 2),
      status: 'ordered',
      selectedCountryCodes: const ['JP'],
      reorder: reorder,
    );

    Future<void> pumpOrders(
      WidgetTester tester,
      MerchOrderSummary o, {
      bool commerce = true,
      bool legacy = false,
    }) async {
      await _tall(tester);
      await tester.pumpWidget(
        _app([
          ..._overrides(commerce: commerce, legacy: legacy),
          merchOrdersProvider.overrideWith((_) async => [o]),
        ], const MerchOrdersScreen()),
      );
      await tester.pumpAndSettle();
    }

    test('the summary reads the design from the order, and its title', () {
      final s = MerchOrderSummary.fromDoc('cfg-1', {
        'variantId': tshirtGids[('Blue', 'L')]!,
        'selectedCountryCodes': ['JP'],
        'createdAt': Timestamp.fromDate(DateTime(2026, 12, 2)),
        'status': 'ordered',
        TeeReorder.field: _saved(),
      });
      expect(s.reorder!.packId, 'torn_flag');
      expect(s.productName, 'Japan · Torn Flag');
    });

    test('an older order finds its design through its cart item', () {
      final s = MerchOrderSummary.fromDoc('cfg-1', {
        'selectedCountryCodes': ['JP'],
        'status': 'ordered',
      }, cartItem: _legacyCartItem());
      expect(s.reorder, isNotNull);
      expect(s.reorder!.complete, isFalse);
      expect(s.productName, 'Japan · Torn Flag');
    });

    testWidgets('from the list: opens the tee page prefilled', (tester) async {
      await pumpOrders(tester, order(reorder: TeeReorder.fromJson(_saved())));
      await tester.tap(find.byKey(const Key('order-buy-again-cfg-1')));
      await tester.pumpAndSettle();
      final page = tester.widget<SignatureTeeScreen>(
        find.byType(SignatureTeeScreen),
      );
      expect(page.countryCode, 'JP');
      expect(page.packId, 'torn_flag');
      expect(page.reorder!.layout, _crestNoMark);
      expect(find.text('Colour  Navy', findRichText: true), findsOneWidget);
    });

    testWidgets('from the order: Buy again, not the legacy Design again', (
      tester,
    ) async {
      await pumpOrders(tester, order(reorder: TeeReorder.fromJson(_saved())));
      await tester.tap(find.text('Japan · Torn Flag'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('order-buy-again')), findsOneWidget);
      expect(find.text('Design again with these countries'), findsNothing);
      await tester.tap(find.byKey(const Key('order-buy-again')));
      await tester.pumpAndSettle();
      expect(find.byType(SignatureTeeScreen), findsOneWidget);
    });

    testWidgets('commerce off: no Buy again', (tester) async {
      await pumpOrders(
        tester,
        order(reorder: TeeReorder.fromJson(_saved())),
        commerce: false,
      );
      expect(find.text('Buy again'), findsNothing);
    });

    testWidgets('a legacy order: no Buy again; Design again only with legacy', (
      tester,
    ) async {
      await pumpOrders(tester, order());
      expect(find.text('Buy again'), findsNothing);
      await tester.tap(find.text('Japan · Torn Flag'));
      await tester.pumpAndSettle();
      expect(find.text('Design again with these countries'), findsNothing);
    });

    testWidgets('a legacy order with legacy merch on keeps Design again', (
      tester,
    ) async {
      await pumpOrders(tester, order(), legacy: true);
      await tester.tap(find.text('Japan · Torn Flag'));
      await tester.pumpAndSettle();
      expect(find.text('Design again with these countries'), findsOneWidget);
    });
  });
}
