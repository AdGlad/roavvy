// App Store / website screenshots of the purchase flow (M272).
//
// Runs the REAL tee screens on a simulator, so designs and shirts render as
// they do for travellers; prices, shipping and the cart are stand-ins (no
// Firebase, Shopify or Printful calls). Cart pictures are real Printful
// mockups made on dev.
//
//   flutter drive --driver=test_driver/screenshots_driver.dart \
//     --target=integration_test/screenshots/store_screenshots_test.dart \
//     -d <iPhone 17 Pro Max simulator>

import 'dart:convert';
import 'dart:io';

import 'package:design_forge/design_forge.dart';
import 'package:design_studio/design_studio.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mobile_flutter/core/commerce/commerce_flag.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/core/theme/roavvy_theme.dart';
import 'package:mobile_flutter/features/merch/merch_cart_item.dart';
import 'package:mobile_flutter/features/merch/merch_cart_screen.dart';
import 'package:mobile_flutter/features/merch/merch_post_purchase_screen.dart';
import 'package:mobile_flutter/features/merch/merch_variant_lookup.dart'
    show MerchProduct;
import 'package:mobile_flutter/features/merch/shipping_quote.dart';
import 'package:mobile_flutter/features/merch/shopify_pricing_repository.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tee_screen.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tees.dart';
import 'package:shared_models/shared_models.dart';

const _packs =
    '/Users/adglad/git/roavvy-m266/packages/design_studio/assets/signature';

List<SignatureRecipe> _allPacks() {
  final index =
      jsonDecode(File('$_packs/index.json').readAsStringSync())
          as Map<String, dynamic>;
  return [
    for (final id in (index['packs'] as List).cast<String>())
      SignaturePackCodec.decode(
        File('$_packs/$id.pack.json').readAsStringSync(),
      ),
  ];
}

final _quote = ShippingQuote.fromJson({
  'country': 'AU',
  'sold': true,
  'dutiesMayApply': false,
  'soldCountries': ['AU', 'GB', 'NZ'],
  'garments': {
    'tee': {
      'ships': true,
      'rate': '12.31',
      'currency': 'AUD',
      'minDays': 4,
      'maxDays': 7,
    },
    'tank': {
      'ships': true,
      'rate': '12.31',
      'currency': 'AUD',
      'minDays': 6,
      'maxDays': 10,
    },
    'rib': {
      'ships': true,
      'rate': '12.31',
      'currency': 'AUD',
      'minDays': 6,
      'maxDays': 10,
    },
  },
});

MerchCartItem _item(
  String id,
  String title,
  String type,
  String url,
  List<String> cc,
) => MerchCartItem(
  id: id,
  status: MerchCartItemStatus.mockupReady,
  productType: type,
  variantId: 'v',
  templateType: 'signature',
  colour: 'Black',
  size: 'M',
  frontPosition: 'left_chest',
  backPosition: 'center',
  selectedCountryCodes: cc,
  createdAt: DateTime.now().subtract(const Duration(hours: 1)),
  updatedAt: DateTime.now(),
  title: title,
  frontMockupUrl: url,
  checkoutUrl: 'https://shop.example/checkout',
);

final _cart = [
  _item(
    'a',
    'New Zealand · Passport Stamp + Service Ribbons',
    'tshirt',
    'https://printful-upload.s3-accelerate.amazonaws.com/tmp/8eb26a33cc4fd1e4718f54b6ee7541d8/unisex-basic-softstyle-t-shirt-black-front-and-back-6b1b5c1c89e28.png',
    ['nz'],
  ),
  _item(
    'b',
    'Australia, Canada, Spain & 13 more · Heart Wall + Service Ribbons',
    'tshirt',
    'https://printful-upload.s3-accelerate.amazonaws.com/tmp/ce6e41467398ba777e9feb10dd08fdca/unisex-basic-softstyle-t-shirt-black-front-and-back-6b18eae9382d5.png',
    ['au', 'ca', 'es'],
  ),
  _item(
    'c',
    'New Zealand · Passport Stamp + Service Ribbons · Micro-rib tank',
    'rib_tank',
    'https://firebasestorage.googleapis.com/v0/b/roavvy-dev.firebasestorage.app/o/mockup_collages%2F2f3431c1507b4818-1796950844376.png?alt=media&token=30cd0a00-4039-4d4f-9b18-993fcf17ef9d',
    ['nz'],
  ),
];

List<Override> _overrides() {
  final auth = MockFirebaseAuth(
    signedIn: true,
    mockUser: MockUser(isAnonymous: false, uid: 'shots'),
  );
  final packs = _allPacks();
  return [
    commerceBuildProvider.overrideWithValue(true),
    commerceRemoteSwitchProvider.overrideWithValue(true),
    authStateProvider.overrideWith((_) => auth.authStateChanges()),
    currentUidProvider.overrideWithValue('shots'),
    signatureCatalogProvider.overrideWith(
      (ref) async => SignatureCatalog(packs),
    ),
    shopifyPricingProvider.overrideWith(
      (ref) async => const MerchPrices(
        tshirtFromPrice: r'AU$29.99',
        tshirtMoney: {'amount': '29.99', 'currencyCode': 'AUD'},
        markFreeMoney: {'amount': '5.00', 'currencyCode': 'AUD'},
        tankMoney: {'amount': '29.99', 'currencyCode': 'AUD'},
        ribMoney: {'amount': '29.99', 'currencyCode': 'AUD'},
      ),
    ),
    effectiveVisitsProvider.overrideWith((ref) async => const []),
    tripListProvider.overrideWith(
      (ref) async => [
        TripRecord(
          id: 'nz1',
          countryCode: 'NZ',
          startedOn: DateTime(2025, 1, 13),
          endedOn: DateTime(2025, 1, 18),
          photoCount: 42,
          isManual: false,
        ),
      ],
    ),
    shipToCountryProvider.overrideWith((ref) => ShipToCountry(initial: 'AU')),
    shippingQuoteProvider.overrideWith((ref, cc) async => _quote),
    merchCartProvider.overrideWith((ref) => Stream.value(_cart)),
  ];
}

Widget _app(Widget home) => ProviderScope(
  overrides: _overrides(),
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: roavvyLightTheme,
    darkTheme: roavvyDarkTheme,
    themeMode: ThemeMode.dark,
    home: home,
  ),
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> settle(WidgetTester tester, [int seconds = 4]) async {
    for (var i = 0; i < seconds * 2; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final f = find.byKey(Key(key));
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await settle(tester, 1);
  }

  // The controls list scrolled to its top.
  Future<void> top(WidgetTester tester) async {
    final list = find.byKey(const Key('tee-controls'));
    for (var i = 0; i < 4; i++) {
      await tester.drag(list, const Offset(0, 1500));
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  // [key] scrolled to the top of the controls list.
  Future<void> reveal(WidgetTester tester, String key) async {
    await Scrollable.ensureVisible(
      tester.element(find.byKey(Key(key))),
      alignment: 0.0,
    );
    await tester.pump(const Duration(milliseconds: 300));
  }

  // The host watcher (scripts/capture_store_screenshots.sh) sees the
  // marker in the log and takes the simulator's screenshot, status bar
  // included, while the screen is held.
  Future<void> shot(WidgetTester tester, String name) async {
    // ignore: avoid_print
    print('STORE_SHOT:$name');
    await settle(tester, 5);
  }

  testWidgets('tee designer', (tester) async {
    await tester.pumpWidget(_app(const SignatureTeeScreen(countryCode: 'NZ')));
    await settle(tester, 8);
    await tap(tester, 'tee-size-M');
    await top(tester);
    await settle(tester, 3);
    await shot(tester, '10_tee_designer');

    // Where the front design prints, with the print size.
    await tap(tester, 'tee-design-side-front');
    await reveal(tester, 'tee-where');
    await settle(tester, 4);
    await shot(tester, '11_tee_where_it_prints');

    // The micro-rib tank.
    await tap(tester, 'tee-garment-rib');
    await tap(tester, 'tee-design-side-back');
    await top(tester);
    await settle(tester, 6);
    await shot(tester, '12_tee_rib_tank');
  });

  testWidgets('cart', (tester) async {
    await tester.pumpWidget(_app(const MerchCartScreen()));
    await settle(tester, 8);
    await shot(tester, '13_cart');
  });

  // M279: the per-item checkout screen is gone (the cart checks out as a
  // whole); the shot shows the order's thank-you instead.
  testWidgets('checkout', (tester) async {
    await tester.pumpWidget(
      _app(
        MerchPostPurchaseScreen(
          product: MerchProduct.tshirt,
          countryCount: 2,
          orderName: '#1042',
          items: [
            for (final i in _cart)
              PurchasedLine(
                title: i.title ?? 'T-shirt',
                detail: 'T-shirt · ${i.colour} · ${i.size}',
                quantity: i.quantity,
                frontMockupUrl: i.frontMockupUrl,
              ),
          ],
        ),
      ),
    );
    await settle(tester, 8);
    await shot(tester, '14_checkout');
  });
}
