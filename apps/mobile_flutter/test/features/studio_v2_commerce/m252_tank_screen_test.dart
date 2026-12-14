import 'dart:io';
import 'dart:ui' as ui;

import 'package:design_forge/design_forge.dart';
import 'package:design_forge_render/design_forge_render.dart';
import 'package:design_studio/design_studio.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/commerce/commerce_access.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/studio_v2_cart_service.dart'
    show StudioV2PurchaseOptions;
import 'package:mobile_flutter/features/merch/shipping_quote.dart';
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

  group('M270: ship-to, shipping and delivery', () {
    ShippingQuote quote(
      String cc, {
      bool sold = true,
      bool tankShips = true,
      bool duties = false,
    }) => ShippingQuote.fromJson({
      'country': cc,
      'sold': sold,
      'dutiesMayApply': duties,
      'soldCountries': ['AU', 'DE', 'UA', 'CH'],
      'garments': {
        'tee': {
          'ships': true,
          'rate': '7.69',
          'currency': 'AUD',
          'minDays': 3,
          'maxDays': 6,
        },
        'tank': {
          'ships': tankShips,
          'rate': tankShips ? '7.69' : null,
          'currency': 'AUD',
        },
        'rib': {
          'ships': true,
          'rate': '7.69',
          'currency': 'AUD',
          'minDays': 4,
          'maxDays': 6,
        },
      },
    });

    Future<List<StudioV2PurchaseOptions>> openIn(
      WidgetTester tester,
      String country,
      ShippingQuote Function(String) quoteFor,
    ) async {
      await _tall(tester);
      final sent = <StudioV2PurchaseOptions>[];
      await tester.pumpWidget(
        _app(
          [
            ..._overrides(tank: true, rib: true),
            shipToCountryProvider.overrideWith(
              (ref) => ShipToCountry(initial: country),
            ),
            shippingQuoteProvider.overrideWith((ref, cc) async => quoteFor(cc)),
          ],
          SignatureTeeScreen(
            countryCode: 'jp',
            onAddToCart: (context, r, o) async {
              sent.add(o);
              return true;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      return sent;
    }

    testWidgets(
      'M280: shipping at checkout, the delivery time and the country',
      (tester) async {
        final sent = await openIn(tester, 'DE', (cc) => quote(cc));
        // M280: no per-shirt shipping amount; it is worked out at checkout.
        expect(find.text(' · Shipping calculated at checkout'), findsOneWidget);
        expect(find.textContaining('7.69'), findsNothing);
        expect(find.byKey(const Key('tee-ship-to')), findsOneWidget);
        expect(find.text('Arrives in about 3–6 days'), findsOneWidget);
        expect(find.text('Ship to Germany ▾'), findsOneWidget);
        await _tapKey(tester, 'tee-size-M');
        await tester.pump();
        await _tapKey(tester, 'tee-add-to-cart');
        await tester.pumpAndSettle();
        // The order goes to the chosen country.
        expect(sent.single.shipTo, 'DE');
      },
    );

    testWidgets('a country the store does not ship to: no Add to cart', (
      tester,
    ) async {
      await openIn(tester, 'ZA', (cc) => quote(cc, sold: false));
      expect(find.text("We don't ship to South Africa yet."), findsOneWidget);
      final add = tester.widget<FilledButton>(
        find.byKey(const Key('tee-add-to-cart')),
      );
      expect(add.onPressed, isNull);
      expect(find.byKey(const Key('tee-shipping')), findsNothing);
    });

    testWidgets('the racerback to Ukraine: off, the tee still on', (
      tester,
    ) async {
      await openIn(tester, 'UA', (cc) => quote(cc, tankShips: false));
      FilledButton add() =>
          tester.widget<FilledButton>(find.byKey(const Key('tee-add-to-cart')));
      expect(add().onPressed, isNotNull);
      await _tapKey(tester, 'tee-garment-tank');
      await tester.pumpAndSettle();
      expect(
        find.textContaining("racerback tank can't be shipped to Ukraine"),
        findsOneWidget,
      );
      expect(add().onPressed, isNull);
    });

    testWidgets(
      'M271: a ship-to outside the flag\'s countries: no Add to cart',
      (tester) async {
        await _tall(tester);
        await tester.pumpWidget(
          _app([
            ..._overrides(tank: true, rib: true),
            shipToCountryProvider.overrideWith(
              (ref) => ShipToCountry(initial: 'US'),
            ),
            shippingQuoteProvider.overrideWith((ref, cc) async => quote(cc)),
            commerceAccessProvider.overrideWithValue(
              const CommerceAccess(
                open: true,
                allowedCountries: ['AU', 'GB', 'NZ'],
              ),
            ),
          ], const SignatureTeeScreen(countryCode: 'jp')),
        );
        await tester.pumpAndSettle();
        expect(
          find.text("We don't ship to United States yet."),
          findsOneWidget,
        );
        expect(
          tester
              .widget<FilledButton>(find.byKey(const Key('tee-add-to-cart')))
              .onPressed,
          isNull,
        );
      },
    );

    testWidgets('import tax is flagged where it may apply', (tester) async {
      await openIn(tester, 'CH', (cc) => quote(cc, duties: true));
      expect(
        find.text('Arrives in about 3–6 days · import tax may apply'),
        findsOneWidget,
      );
    });

    testWidgets('changing the ship-to country re-quotes', (tester) async {
      final asked = <String>[];
      await openIn(tester, 'DE', (cc) {
        asked.add(cc);
        return quote(cc, sold: cc != 'ZA');
      });
      await tester.tap(find.byKey(const Key('tee-ship-to')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('ship-to-search')),
        'South Africa',
      );
      await tester.pumpAndSettle();
      expect(find.text('Not shipping here yet'), findsOneWidget);
      await tester.tap(find.byKey(const Key('ship-to-ZA')));
      await tester.pumpAndSettle();
      expect(asked, contains('ZA'));
      expect(find.text('Ship to South Africa ▾'), findsOneWidget);
      expect(find.text("We don't ship to South Africa yet."), findsOneWidget);
    });
  });
}
