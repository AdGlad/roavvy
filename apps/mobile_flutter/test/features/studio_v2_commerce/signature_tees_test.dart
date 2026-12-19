import 'dart:io';
import 'dart:ui' as ui;

import 'package:design_forge/design_forge.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:design_forge_render/design_forge_render.dart';
import 'package:design_studio/design_studio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'tee_layout_helpers.dart';
import 'package:mobile_flutter/features/merch/merch_cart_screen.dart'
    show merchCartCountProvider;
import 'package:mobile_flutter/core/commerce/commerce_flag.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/data/achievement_repository.dart';
import 'package:mobile_flutter/data/db/roavvy_database.dart';
import 'package:mobile_flutter/data/heritage_repository.dart';
import 'package:mobile_flutter/data/region_repository.dart';
import 'package:mobile_flutter/data/trip_repository.dart';
import 'package:mobile_flutter/data/visit_repository.dart';
import 'package:mobile_flutter/features/commerce_entry/commerce_entry.dart';
import 'package:mobile_flutter/features/map/country_profile_screen.dart';
import 'package:mobile_flutter/features/map/country_stats.dart';
import 'package:mobile_flutter/features/map/country_visual_state.dart';
import 'package:mobile_flutter/features/merch/shopify_pricing_repository.dart';
import 'package:mobile_flutter/features/scan/hero_providers.dart';
import 'package:mobile_flutter/features/stats/stats_screen.dart';
import 'package:mobile_flutter/features/studio_v2/commerce/garment_cart_request.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/studio_v2_cart_adapter.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/studio_v2_cart_service.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/my_tees_screen.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tee_screen.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tees.dart';
import 'package:mobile_flutter/features/journey/journey_flags.dart';
import 'package:mobile_flutter/features/travel_timeline/trip_detail_sheet.dart';
import 'package:mobile_flutter/features/travel_timeline/trip_photos.dart';
import 'package:shared_models/shared_models.dart';

/// M200 — signature tees in the app.
///
/// The real `torn_flag` and `passport_stamp` packs are read from the package
/// so the recipes under test are the ones that ship (passport_stamp is the
/// one that needs a dated trip). Nothing renders (the resolver refuses every
/// flag, so previews stay on their placeholder) and nothing reaches Firebase
/// or Shopify: every provider that would is overridden.
SignatureRecipe _load(String id) => SignaturePackCodec.decode(
  File(
    '../../packages/design_studio/assets/signature/$id.pack.json',
  ).readAsStringSync(),
);
final SignatureRecipe _pack = _load('torn_flag');
final SignatureRecipe _stamp = _load('passport_stamp');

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
  required bool commerce,
  bool pack = true,
  List<EffectiveVisitedCountry> visits = const [],
  List<TripRecord> trips = const [],
  bool markFreeSold = true,
}) => [
  commerceBuildProvider.overrideWithValue(commerce),
  commerceRemoteSwitchProvider.overrideWithValue(true),
  signatureCatalogProvider.overrideWith(
    (ref) async => SignatureCatalog(pack ? [_pack, _stamp] : const []),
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
  effectiveVisitsProvider.overrideWith((ref) async => visits),
  tripListProvider.overrideWith((ref) async => trips),
  // Celebration globe.
  polygonsProvider.overrideWithValue(const []),
  countryVisualStatesProvider.overrideWithValue(const {}),
  countryTripCountsProvider.overrideWith((_) async => const <String, int>{}),
];

Widget _app(List<Override> overrides, Widget home) =>
    ProviderScope(overrides: overrides, child: MaterialApp(home: home));

Future<void> _tall(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(430, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

EffectiveVisitedCountry _visit(String cc, [DateTime? first]) =>
    EffectiveVisitedCountry(
      countryCode: cc,
      hasPhotoEvidence: first != null,
      firstSeen: first,
      lastSeen: first,
    );

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  group('signature tees — model', () {
    test('a country gets the pack hero, lower-cased', () {
      final container = ProviderContainer(
        overrides: _overrides(commerce: true),
      );
      addTearDown(container.dispose);
      return container.read(signatureCatalogProvider.future).then((_) {
        final r =
            container
                .read(signatureTeeProvider((countryCode: 'FR', packId: null)))
                ?.recipe;
        expect(r, isNotNull);
        expect(r!.recipeId, SignatureResolver.hero(_pack, 'fr').recipeId);
        expect(r.content.flags.single.code, 'fr');
      });
    });

    test('no pack, no tee', () async {
      final container = ProviderContainer(
        overrides: _overrides(commerce: true, pack: false),
      );
      addTearDown(container.dispose);
      await container.read(signatureCatalogProvider.future);
      expect(
        container.read(signatureTeeProvider((countryCode: 'FR', packId: null))),
        isNull,
      );
      expect(container.read(signatureTeesProvider('FR')), isEmpty);
    });

    test('a trip-dated design needs a trip, and carries its dates', () {
      final trip = TripRecord(
        id: 'fr1',
        countryCode: 'FR',
        startedOn: DateTime(2019, 5, 1),
        endedOn: DateTime(2019, 5, 9),
        photoCount: 12,
        isManual: false,
      );
      expect(
        [
          for (final t in teesFor([_pack, _stamp], 'FR')) t.pack.id,
        ],
        ['torn_flag'],
      );
      final tees = teesFor([_pack, _stamp], 'FR', trip: trip);
      expect(
        [for (final t in tees) t.pack.id],
        ['torn_flag', 'passport_stamp'],
      );
      final stamp = tees.last.recipe;
      expect(
        stamp.recipeId,
        SignatureResolver.hero(
          _stamp,
          'fr',
          tokens: {'entry': '01 MAY 19', 'exit': '09 MAY 19'},
        ).recipeId,
      );
      expect(
        stamp.recipeId,
        isNot(SignatureResolver.hero(_stamp, 'fr').recipeId),
        reason: 'never the sample dates',
      );
    });

    test('the latest trip to the country fills the dates', () {
      TripRecord t(String cc, DateTime start) => TripRecord(
        id: '$cc$start',
        countryCode: cc,
        startedOn: start,
        endedOn: start.add(const Duration(days: 3)),
        photoCount: 1,
        isManual: false,
      );
      final trips = [
        t('FR', DateTime(2017, 2, 3)),
        t('fr', DateTime(2022, 11, 30)),
        t('JP', DateTime(2024, 1, 1)),
      ];
      expect(latestTrip(trips, 'FR')!.startedOn, DateTime(2022, 11, 30));
      expect(latestTrip(trips, 'IT'), isNull);
      expect(stampDate(DateTime(2022, 11, 30)), '30 NOV 22');
      expect(stampDate(DateTime(2005, 3, 4)), '04 MAR 05');
    });

    test('only a design whose ink follows the shirt takes its colour', () {
      final trip = TripRecord(
        id: 'fr1',
        countryCode: 'FR',
        startedOn: DateTime(2019, 5, 1),
        endedOn: DateTime(2019, 5, 9),
        photoCount: 1,
        isManual: false,
      );
      final tees = teesFor([_pack, _stamp], 'FR', trip: trip);
      final torn = tees.first, stamp = tees.last;
      expect(inkFollowsShirt(torn.recipe), isFalse);
      expect(teeRecipe(torn, '#000000'), same(torn.recipe));
      expect(inkFollowsShirt(stamp.recipe), isTrue);
      final onBlack = teeRecipe(stamp, '#000000');
      expect(onBlack.palette!.garmentColour, '#000000');
      expect(onBlack.recipeId, isNot(teeRecipe(stamp, '#FFFFFF').recipeId));
      // The cart prints that same shirt-specific design.
      final r = buildSignatureTeeCartRequest(
        service: RenderService(_NoRender()),
        tee: stamp,
        countryCode: 'FR',
        garment: ('#000000', 'Black'),
        trips: [trip],
      );
      expect(r.garment.back!.recipeId, onBlack.recipeId);
    });

    test('only orderable colours are offered', () {
      final names = [for (final g in teeGarments) g.$2];
      expect(names, isNot(contains('Orange')));
      expect(names, isNot(contains('Royal')));
      expect(names, containsAll(['Black', 'White', 'Navy', 'Red']));
      for (final n in names) {
        expect(StudioV2CartAdapter.v1ColourName(n), isNotNull, reason: n);
      }
    });

    test('My tees: newest first visit first, undated last by name', () {
      final order = orderTees([
        _visit('fr', DateTime(2018)),
        _visit('JP', DateTime(2024)),
        _visit('NZ'),
        _visit('BR', DateTime(2021)),
        _visit('AU'),
        _visit('FR', DateTime(2018)),
      ]);
      expect(order, ['JP', 'BR', 'FR', 'AU', 'NZ']);
    });

    test('the cart request carries the approved recipe untouched', () {
      final recipe = SignatureResolver.hero(_pack, 'fr');
      final r = buildSignatureTeeCartRequest(
        service: RenderService(_NoRender()),
        tee: (pack: _pack, recipe: recipe),
        countryCode: 'FR',
        garment: ('#0F1830', 'Navy'),
        trips: [
          TripRecord(
            id: 'fr1',
            countryCode: 'FR',
            startedOn: DateTime(2019, 5, 1),
            endedOn: DateTime(2019, 5, 9),
            photoCount: 12,
            isManual: false,
          ),
          TripRecord(
            id: 'jp1',
            countryCode: 'JP',
            startedOn: DateTime(2020, 5, 1),
            endedOn: DateTime(2020, 5, 9),
            photoCount: 3,
            isManual: false,
          ),
        ],
      );
      expect(r.session.hero.recipeId, recipe.recipeId);
      expect(r.garment.back!.recipeId, recipe.recipeId);
      expect(r.garmentColourName, 'Navy');
      expect(r.garmentColourHex, '#0F1830');
      expect(r.backPosition, 'center');
      expect(r.frontPosition, 'none');
      expect(r.renderFrontArtwork, isNull);
      expect(r.selectedCountryCodes, ['fr']);
      expect([for (final t in r.trips) t.countryCode], ['fr']);
      expect(r.aspectRatio, 4 / 5);
      expect(r.title, 'France · Torn Flag');
      expect(StudioV2CartAdapter.map(r).colourName, 'Blue');
    });
  });

  group('product page', () {
    testWidgets('offers only orderable colours; Add to cart sends the tee', (
      tester,
    ) async {
      await _tall(tester);
      final sent = <(GarmentCartRequest, StudioV2PurchaseOptions)>[];
      await tester.pumpWidget(
        _app(
          _overrides(commerce: true),
          SignatureTeeScreen(
            countryCode: 'jp',
            packId: 'torn_flag',
            onAddToCart: (context, r, o) async {
              sent.add((r, o));
              return true;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      // A back-only tee (the page opens on chest + back since M266).
      await setTeeLayout(tester, PrintLayoutPreset.back);

      for (final (_, name) in StudioController.garments) {
        final orderable = !StudioV2CartAdapter.unstockedColours.contains(name);
        expect(
          find.byKey(Key('tee-colour-$name')),
          orderable ? findsOneWidget : findsNothing,
          reason: name,
        );
      }
      expect(find.text(r'$39.00'), findsOneWidget);

      // M266: no size yet: Add to cart asks for one first.
      expect(find.text('Shirt size not chosen'), findsOneWidget);
      await _tapKey(tester, 'tee-add-to-cart');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tee-size-sheet')), findsOneWidget);
      expect(sent, isEmpty);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();

      await _tapKey(tester, 'tee-colour-White');
      await _tapKey(tester, 'tee-size-L');
      await tester.pump();
      expect(find.text('Size L'), findsOneWidget);
      await _tapKey(tester, 'tee-add-to-cart');
      await tester.pumpAndSettle();

      expect(sent, hasLength(1));
      final (r, o) = sent.single;
      expect(
        r.session.hero.recipeId,
        SignatureResolver.hero(_pack, 'jp').recipeId,
      );
      expect(r.garment.back!.recipeId, r.session.hero.recipeId);
      expect(r.garmentColourName, 'White');
      expect(r.backPosition, 'center');
      expect(r.renderFrontArtwork, isNull);
      expect(r.selectedCountryCodes, ['jp']);
      expect(o.size, 'L');
    });

    testWidgets('M265: once added, the page offers the cart', (tester) async {
      await _tall(tester);
      var opened = 0;
      var added = true;
      await tester.pumpWidget(
        _app(
          [
            ..._overrides(commerce: true),
            merchCartCountProvider.overrideWithValue(2),
          ],
          SignatureTeeScreen(
            countryCode: 'jp',
            onAddToCart: (context, r, o) async => added,
            onOpenCart: (_) => opened++,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // The cart is one tap away, with its count.
      expect(find.byKey(const Key('tee-cart')), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      await _tapKey(tester, 'tee-cart');
      expect(opened, 1);

      await _tapKey(tester, 'tee-size-L');
      await _tapKey(tester, 'tee-add-to-cart');
      await tester.pumpAndSettle();
      expect(find.text('Added to your cart'), findsOneWidget);
      // M280: the cart count, and the together-ships-cheaper nudge at 2+.
      expect(find.text('2 items in your cart'), findsOneWidget);
      expect(
        find.text('Extra items cost less to ship when you check out together.'),
        findsOneWidget,
      );
      expect(find.text('Checkout'), findsOneWidget);
      expect(find.text('Continue shopping'), findsOneWidget);
      await tester.tap(find.byKey(const Key('tee-added-checkout')));
      await tester.pumpAndSettle();
      expect(opened, 2);
      expect(find.text('Added to your cart'), findsNothing);

      // Continue shopping stays on the page.
      await _tapKey(tester, 'tee-add-to-cart');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tee-added-continue')));
      await tester.pumpAndSettle();
      expect(opened, 2);
      expect(find.byKey(const Key('tee-add-to-cart')), findsOneWidget);

      // Not added (failed, signed out): no offer.
      added = false;
      await _tapKey(tester, 'tee-add-to-cart');
      await tester.pumpAndSettle();
      expect(find.text('Added to your cart'), findsNothing);
    });

    testWidgets('switching design sends that design to the cart', (
      tester,
    ) async {
      await _tall(tester);
      final trip = TripRecord(
        id: 'jp1',
        countryCode: 'JP',
        startedOn: DateTime(2024, 3, 12),
        endedOn: DateTime(2024, 3, 26),
        photoCount: 40,
        isManual: false,
      );
      final sent = <GarmentCartRequest>[];
      await tester.pumpWidget(
        _app(
          _overrides(commerce: true, trips: [trip]),
          SignatureTeeScreen(
            countryCode: 'JP',
            packId: 'torn_flag',
            onAddToCart: (context, r, o) async {
              sent.add(r);
              return true;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await setTeeLayout(tester, PrintLayoutPreset.back);
      expect(find.text('Torn Flag · Japan'), findsOneWidget);
      expect(find.byKey(const Key('tee-design-torn_flag')), findsOneWidget);
      await tester.tap(find.byKey(const Key('tee-design-passport_stamp')));
      await tester.pump();
      expect(find.text('Passport Stamp · Japan'), findsOneWidget);
      await _tapKey(tester, 'tee-size-M');
      await tester.pump();
      await _tapKey(tester, 'tee-add-to-cart');
      await tester.pumpAndSettle();
      final stamp = (
        pack: _stamp,
        recipe: SignatureResolver.hero(_stamp, 'jp', tokens: tripTokens(trip)),
      );
      // Its ink follows the shirt (Black, the default colour).
      expect(
        sent.single.garment.back!.recipeId,
        teeRecipe(stamp, teeGarments.first.$1).recipeId,
      );
      expect(sent.single.title, 'Japan · Passport Stamp');
    });

    testWidgets('opens on the full back; Crest + back reaches the cart', (
      tester,
    ) async {
      await _tall(tester);
      final sent = <GarmentCartRequest>[];
      await tester.pumpWidget(
        _app(
          _overrides(commerce: true),
          SignatureTeeScreen(
            countryCode: 'jp',
            onAddToCart: (context, r, o) async {
              sent.add(r);
              return true;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      // The pack has no layout: a full back print (below the Roavvy mark),
      // shown from the back.
      expect(find.byKey(const Key('tee-brand-mark')), findsOneWidget);
      expect(find.byKey(const Key('tee-guide-back')), findsNothing);

      // M266: the front's spot, from the front design's choices; its size
      // limit is outlined.
      await setTeeLayout(tester, PrintLayoutPreset.crestAndBack);
      await chooseTeeSide(tester, PrintSide.front);
      expect(find.byKey(const Key('tee-guide-front')), findsOneWidget);
      // The print-size slider for the chosen side's spot.
      expect(find.byKey(const Key('layout-size-front')), findsOneWidget);
      expect(find.text('3.5″ × 3.5″', skipOffstage: false), findsOneWidget);

      await _tapKey(tester, 'tee-size-M');
      await tester.pump();
      await _tapKey(tester, 'tee-add-to-cart');
      await tester.pumpAndSettle();
      final r = sent.single;
      expect(r.layout, PrintLayoutPreset.crestAndBack.layout);
      expect(r.frontPosition, 'left_chest');
      expect(r.backPosition, 'center');
      expect(r.renderFrontArtwork, isNotNull);
      expect(r.layout!.printsMark, isTrue);
    });

    testWidgets(
      'M234: removing the Roavvy mark costs +\$5 and reaches the cart',
      (tester) async {
        await _tall(tester);
        final sent = <GarmentCartRequest>[];
        await tester.pumpWidget(
          _app(
            _overrides(commerce: true),
            SignatureTeeScreen(
              countryCode: 'jp',
              onAddToCart: (context, r, o) async {
                sent.add(r);
                return true;
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            r'A small roavvy.com · remove for +$5.00',
            skipOffstage: false,
          ),
          findsOneWidget,
        );
        expect(
          tester.widget<Text>(find.byKey(const Key('tee-price'))).data,
          r'$39.00',
        );
        await _tapKey(tester, 'tee-mark');
        await tester.pump();
        expect(find.byKey(const Key('tee-brand-mark')), findsNothing);
        // The shown price includes the add-on.
        expect(
          tester.widget<Text>(find.byKey(const Key('tee-price'))).data,
          r'$44.00',
        );
        await _tapKey(tester, 'tee-size-M');
        await tester.pump();
        await _tapKey(tester, 'tee-add-to-cart');
        await tester.pumpAndSettle();
        expect(sent.single.layout!.brandMark, isFalse);
        expect(sent.single.layout!.chargesMarkFree, isTrue);
      },
    );

    testWidgets(
      'M234: where the add-on is not sold (prod today) the mark stays on',
      (tester) async {
        await _tall(tester);
        await tester.pumpWidget(
          _app(
            _overrides(commerce: true, markFreeSold: false),
            const SignatureTeeScreen(countryCode: 'jp'),
          ),
        );
        await tester.pumpAndSettle();
        final sw = tester.widget<Switch>(
          find.byKey(const Key('tee-mark'), skipOffstage: false),
        );
        // M266: on = the mark prints.
        expect(sw.value, isTrue);
        expect(sw.onChanged, isNull);
        expect(find.byKey(const Key('tee-brand-mark')), findsOneWidget);
      },
    );

    testWidgets('M266: the shirt always shows both faces', (tester) async {
      await _tall(tester);
      await tester.pumpWidget(
        _app(
          _overrides(commerce: true),
          const SignatureTeeScreen(countryCode: 'jp'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tee-face-front')), findsOneWidget);
      expect(find.byKey(const Key('tee-face-back')), findsOneWidget);
      // M266: opens on the left chest and the full back.
      expect(find.text('Front · Left chest'), findsOneWidget);
      expect(find.text('Back · Full back'), findsOneWidget);
    });

    testWidgets(
      'the page opens on left chest + main back, whatever the pack\'s Lab layout',
      (tester) async {
        await _tall(tester);
        final crest = _pack.copyWith(
          layout:
              const PrintLayout(
                front: ZonePrint(PrintZone.leftChest),
                back: ZonePrint(PrintZone.upperBack, scale: 0.8),
              ).toJson(),
        );
        final sent = <GarmentCartRequest>[];
        await tester.pumpWidget(
          _app(
            [
              ..._overrides(commerce: true),
              signatureCatalogProvider.overrideWith(
                (ref) async => SignatureCatalog([crest]),
              ),
            ],
            SignatureTeeScreen(
              countryCode: 'jp',
              onAddToCart: (context, r, o) async {
                sent.add(r);
                return true;
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        // M266 (owner, 2026-12-11): the page's own default, not the pack's.
        final main = tester.widget<Semantics>(
          find
              .descendant(
                of: find.byKey(
                  const Key('layout-zone-back-fullBack'),
                  skipOffstage: false,
                ),
                matching: find.byType(Semantics),
                skipOffstage: false,
              )
              .first,
        );
        expect(main.properties.selected, isTrue);
        await _tapKey(tester, 'tee-size-S');
        await tester.pump();
        await _tapKey(tester, 'tee-add-to-cart');
        await tester.pumpAndSettle();
        expect(sent.single.layout!.back, const ZonePrint(PrintZone.fullBack));
        expect(sent.single.layout!.front, const ZonePrint(PrintZone.leftChest));
        expect(sent.single.backPosition, 'center');
      },
    );

    testWidgets('opens on the requested design', (tester) async {
      await _tall(tester);
      final trip = TripRecord(
        id: 'jp1',
        countryCode: 'JP',
        startedOn: DateTime(2024, 3, 12),
        endedOn: DateTime(2024, 3, 26),
        photoCount: 40,
        isManual: false,
      );
      await tester.pumpWidget(
        _app(
          _overrides(commerce: true, trips: [trip]),
          const SignatureTeeScreen(countryCode: 'JP', packId: 'passport_stamp'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Passport Stamp · Japan'), findsOneWidget);
    });

    testWidgets('a single design shows no design row', (tester) async {
      await _tall(tester);
      await tester.pumpWidget(
        _app(
          _overrides(commerce: true),
          const SignatureTeeScreen(countryCode: 'JP', packId: 'passport_stamp'),
        ),
      );
      await tester.pumpAndSettle();
      // No trip: the stamp isn't offered, so the default design shows.
      expect(find.text('Torn Flag · Japan'), findsOneWidget);
      expect(find.byKey(const Key('tee-designs')), findsNothing);
    });

    testWidgets('without the pack it says so instead of selling nothing', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          _overrides(commerce: true, pack: false),
          const SignatureTeeScreen(countryCode: 'JP'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text("This tee isn't available yet."), findsOneWidget);
      expect(find.byKey(const Key('tee-add-to-cart')), findsNothing);
    });
  });

  group('country page', () {
    CountryDetailState detail() => const CountryDetailState(
      trips: [],
      visitedRegionCodes: {},
      visitedSites: [],
      unvisitedSites: [],
      allSitesInCountry: [],
      photoAssetIds: [],
      stats: CountryStats(
        tripCount: 1,
        totalDays: 5,
        totalPhotos: 0,
        visitedRegions: 0,
        totalRegions: 0,
        visitedHeritageSites: 0,
        totalHeritageSites: 0,
      ),
      totalRegions: 0,
    );

    Future<void> pump(WidgetTester tester, {required bool commerce}) async {
      await _tall(tester);
      await tester.pumpWidget(
        _app([
          ..._overrides(commerce: commerce),
          countryDetailProvider('FR').overrideWith((ref) async => detail()),
          bestHeroForCountryProvider(
            'FR',
          ).overrideWith((ref) => Stream.value(null)),
        ], CountryProfileScreen(isoCode: 'FR', visit: _visit('FR'))),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows the tee when commerce is on, and opens it', (
      tester,
    ) async {
      await pump(tester, commerce: true);
      expect(find.text('Your France tees'), findsOneWidget);
      await tester.tap(find.byKey(const Key('signature-tee-card-open-FR')));
      await tester.pumpAndSettle();
      expect(find.byType(SignatureTeeScreen), findsOneWidget);
    });

    testWidgets('shows nothing when commerce is off', (tester) async {
      await pump(tester, commerce: false);
      expect(find.text('Your France tees'), findsNothing);
      expect(find.byKey(const Key('signature-tee-card-FR')), findsNothing);
    });
  });

  group('trip detail sheet', () {
    final trip = TripRecord(
      id: 'it1',
      countryCode: 'IT',
      startedOn: DateTime(2023, 4, 2),
      endedOn: DateTime(2023, 4, 9),
      photoCount: 20,
      isManual: false,
    );

    Future<void> pump(
      WidgetTester tester, {
      required bool commerce,
      bool memory = false,
    }) async {
      await _tall(tester);
      await tester.pumpWidget(
        _app(
          [
            ..._overrides(commerce: commerce),
            journeyFlagsProvider.overrideWithValue(
              JourneyFlags(phase1: true, phase2: memory),
            ),
            tripPhotoIdsProvider.overrideWith((ref, t) async => const []),
            tripPlaceCountProvider.overrideWith((ref, t) async => 0),
            visitedHeritageProvider.overrideWith((ref) async => const []),
          ],
          Scaffold(
            body: Builder(
              builder:
                  (context) => TextButton(
                    onPressed:
                        () => showModalBottomSheet<void>(
                          context: context,
                          isScrollControlled: true,
                          builder:
                              (_) => TripDetailSheet(
                                trip: trip,
                                isFirstVisit: false,
                              ),
                        ),
                    child: const Text('open'),
                  ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('shows the tee when commerce is on; tap closes and opens it', (
      tester,
    ) async {
      await pump(tester, commerce: true);
      expect(find.byKey(const Key('signature-tee-card-IT')), findsOneWidget);
      await tester.tap(find.byKey(const Key('signature-tee-card-open-IT')));
      await tester.pumpAndSettle();
      expect(find.byType(TripDetailSheet), findsNothing);
      expect(find.byType(SignatureTeeScreen), findsOneWidget);
    });

    testWidgets('shows nothing when commerce is off', (tester) async {
      await pump(tester, commerce: false);
      expect(find.byType(TripDetailSheet), findsOneWidget);
      expect(find.byKey(const Key('signature-tee-card-IT')), findsNothing);
      expect(find.text('Your Italy tees'), findsNothing);
    });

    // M333 trip memory sheet: one compact tee row, last, commerce only.
    testWidgets('memory sheet: one tee row when commerce is on; opens it', (
      tester,
    ) async {
      await pump(tester, commerce: true, memory: true);
      expect(find.byKey(const Key('signature-tee-card-IT')), findsNothing);
      final row = find.byKey(const Key('trip-tee-row'), skipOffstage: false);
      expect(row, findsOneWidget);
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.byType(TripDetailSheet), findsNothing);
      expect(find.byType(SignatureTeeScreen), findsOneWidget);
    });

    testWidgets('memory sheet: no tee row when commerce is off', (
      tester,
    ) async {
      await pump(tester, commerce: false, memory: true);
      expect(find.byType(TripDetailSheet), findsOneWidget);
      expect(
        find.byKey(const Key('trip-tee-row'), skipOffstage: false),
        findsNothing,
      );
    });
  });

  // The celebration's inline tee strip moved to the "Wear it" sheet
  // after it (M222): test/features/studio_v2_commerce/wear_it_test.dart.

  group('My tees', () {
    final visits = [
      _visit('FR', DateTime(2018)),
      _visit('JP', DateTime(2024)),
      _visit('BR', DateTime(2021)),
    ];

    for (final commerce in [true, false]) {
      testWidgets('Stats card only with commerce ($commerce)', (tester) async {
        await tester.pumpWidget(
          _app(
            _overrides(commerce: commerce, visits: visits),
            Scaffold(body: CommerceEntry.myTeesCard()),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('my-tees-card')),
          commerce ? findsOneWidget : findsNothing,
        );
        if (commerce) expect(find.textContaining('all 3 countries'), findsOne);
      });
    }

    testWidgets('lists one tee per country, newest first; tap opens it', (
      tester,
    ) async {
      await _tall(tester);
      await tester.pumpWidget(
        _app(
          _overrides(commerce: true, visits: visits),
          Scaffold(body: CommerceEntry.myTeesCard()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('my-tees-card')));
      await tester.pumpAndSettle();
      expect(find.byType(MyTeesScreen), findsOneWidget);

      final tiles =
          tester
              .widgetList<Material>(
                find.byWidgetPredicate(
                  (w) =>
                      w is Material &&
                      w.key is ValueKey<String> &&
                      (w.key! as ValueKey<String>).value.startsWith('my-tee-'),
                ),
              )
              .map((m) => (m.key! as ValueKey<String>).value)
              .toList();
      expect(tiles, ['my-tee-JP', 'my-tee-BR', 'my-tee-FR']);

      await tester.tap(find.byKey(const Key('my-tee-BR')));
      await tester.pumpAndSettle();
      expect(find.byType(SignatureTeeScreen), findsOneWidget);
      expect(find.text('Brazil'), findsWidgets);
    });

    testWidgets('empty state when nothing is visited', (tester) async {
      await tester.pumpWidget(
        _app(_overrides(commerce: true), MyTeesScreen(onOpenTee: (_, __) {})),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Scan your photos'), findsOneWidget);
    });
  });

  testWidgets('tee openers push nothing when commerce is off', (tester) async {
    await tester.pumpWidget(
      _app(
        _overrides(commerce: false),
        Scaffold(
          body: Builder(
            builder:
                (context) => Column(
                  children: [
                    TextButton(
                      onPressed:
                          () => CommerceEntry.openSignatureTee(context, 'FR'),
                      child: const Text('tee'),
                    ),
                    TextButton(
                      onPressed: () => CommerceEntry.openMyTees(context),
                      child: const Text('tees'),
                    ),
                  ],
                ),
          ),
        ),
      ),
    );
    for (final label in ['tee', 'tees']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(find.byType(SignatureTeeScreen), findsNothing);
      expect(find.byType(MyTeesScreen), findsNothing);
    }
  });

  group('Stats screen', () {
    for (final commerce in [true, false]) {
      testWidgets('My tees card only with commerce ($commerce)', (
        tester,
      ) async {
        await tester.binding.setSurfaceSize(const Size(800, 4000));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final db = RoavvyDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        await tester.pumpWidget(
          _app([
            ..._overrides(commerce: commerce, visits: [_visit('FR')]),
            roavvyDatabaseProvider.overrideWithValue(db),
            visitRepositoryProvider.overrideWithValue(VisitRepository(db)),
            achievementRepositoryProvider.overrideWithValue(
              AchievementRepository(db),
            ),
            regionRepositoryProvider.overrideWithValue(RegionRepository(db)),
            tripRepositoryProvider.overrideWithValue(TripRepository(db)),
            heritageRepositoryProvider.overrideWithValue(
              HeritageRepository(db),
            ),
          ], const Scaffold(body: StatsScreen())),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
        expect(
          find.byKey(const Key('my-tees-card')),
          commerce ? findsOneWidget : findsNothing,
        );
      });
    }
  });
}

/// Taps [key] after scrolling it into view — the product page's controls
/// scroll under the shirt.
Future<void> _tapKey(WidgetTester tester, String key) async {
  final f = find.byKey(Key(key), skipOffstage: false);
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
}
