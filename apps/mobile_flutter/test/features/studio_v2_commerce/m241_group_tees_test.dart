import 'dart:io';
import 'dart:ui' as ui;

import 'package:design_forge/design_forge.dart';
import 'package:design_forge_render/design_forge_render.dart';
import 'package:design_studio/design_studio.dart'
    show RenderService, SignatureCatalog;
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/commerce/commerce_flag.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/features/merch/shopify_pricing_repository.dart';
import 'package:mobile_flutter/features/studio_v2/commerce/garment_cart_request.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/pair_tees_screen.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tee_screen.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tees.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/tee_reorder.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/wear_it.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/studio_v2_cart_service.dart';
import 'package:shared_models/shared_models.dart';

/// M241 — tees for two or more countries in the app.
///
/// A test-only pair pack and a test-only group pack (the same design taking
/// 2..4 countries, M237) stand in for the real ones; the real one-country
/// `torn_flag` pack rides alongside. Nothing renders and nothing reaches
/// Firebase or Shopify.
final SignatureRecipe _single = SignaturePackCodec.decode(
  File(
    '../../packages/design_studio/assets/signature/torn_flag.pack.json',
  ).readAsStringSync(),
);

SignatureRecipe _pairPack() {
  // The torn-flag recipe with a second flag: enough for the resolver, and
  // nothing renders in these tests.
  final json = deepCopyJson(_single.base) as Map<String, Object?>;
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

/// The pair design taking 2..4 countries.
final SignatureRecipe _group = SignatureRecipe(
  id: 'test_group',
  title: 'Test Group',
  version: 1,
  status: SignatureStatus.draft,
  base: _pair.base,
  countries: 2,
  samplePairs: const ['us+co'],
).asGroupPack(maxCountries: 4);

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

EffectiveVisitedCountry _visit(String cc, [DateTime? first]) =>
    EffectiveVisitedCountry(
      countryCode: cc,
      hasPhotoEvidence: first != null,
      firstSeen: first,
      lastSeen: first,
    );

TripRecord _trip(
  String id,
  String cc,
  DateTime start,
  int days, {
  int photos = 10,
}) => TripRecord(
  id: id,
  countryCode: cc,
  startedOn: start,
  endedOn: start.add(Duration(days: days)),
  photoCount: photos,
  isManual: false,
);

/// FR → IT → CH in June 2024 is one journey; JP (three trips) and ES are
/// separate.
final _trips = [
  _trip('fr', 'FR', DateTime(2024, 6, 1), 4),
  _trip('it', 'IT', DateTime(2024, 6, 6), 4),
  _trip('ch', 'CH', DateTime(2024, 6, 11), 2),
  _trip('jp1', 'JP', DateTime(2022, 3, 1), 5),
  _trip('jp2', 'JP', DateTime(2023, 3, 1), 5),
  _trip('jp3', 'JP', DateTime(2025, 3, 1), 5),
  _trip('es', 'ES', DateTime(2021, 8, 1), 5, photos: 500),
];

final _visits = [
  _visit('FR', DateTime(2024, 6, 1)),
  _visit('IT', DateTime(2024, 6, 6)),
  _visit('CH', DateTime(2024, 6, 11)),
  _visit('JP', DateTime(2022, 3, 1)),
  _visit('ES', DateTime(2021, 8, 1)),
];

List<Override> _overrides({
  bool commerce = true,
  bool pairPack = true,
  List<EffectiveVisitedCountry>? visits,
  List<TripRecord>? trips,
}) => [
  commerceBuildProvider.overrideWithValue(commerce),
  commerceRemoteSwitchProvider.overrideWithValue(true),
  signatureCatalogProvider.overrideWith(
    (ref) async => SignatureCatalog([_single, if (pairPack) _pair, _group]),
  ),
  signatureTeeRenderServiceProvider.overrideWithValue(
    RenderService(_NoRender()),
  ),
  shopifyPricingProvider.overrideWith(
    (ref) async => const MerchPrices(tshirtFromPrice: r'$39.00'),
  ),
  effectiveVisitsProvider.overrideWith((ref) async => visits ?? _visits),
  tripListProvider.overrideWith((ref) async => trips ?? _trips),
];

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
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  group('groups — model', () {
    test('a group keeps its order; reversed, key and equality', () {
      final g = TeeGroup(['gr', 'it', 'es']);
      expect(g.codes, ['GR', 'IT', 'ES']);
      expect(g.a, 'GR');
      expect(g.rest, ['IT', 'ES']);
      expect(g.reversed.codes, ['ES', 'IT', 'GR']);
      expect(g.key, 'GR,IT,ES');
      expect(g, TeeGroup(['GR', 'IT', 'ES']));
      expect(g == g.reversed, isFalse);
      expect(teePair('gr', 'it'), teeGroup('GR', ['IT']));
    });

    test('titles: "A & B", "A, B & C"', () {
      expect(groupTitle(['GR', 'IT']), 'Greece & Italy');
      expect(groupTitle(['GR', 'IT', 'ES']), 'Greece, Italy & Spain');
      expect(
        pairTitle(TeeGroup(['GR', 'IT', 'ES', 'PT'])),
        'Greece, Italy, Spain & Portugal',
      );
    });

    test('designs per count: pairs get both, groups only the group design', () {
      final packs = [_single, _pair, _group];
      expect(teesForPair(packs, teePair('gr', 'it')).map((t) => t.pack.id), [
        'test_pair',
        'test_group',
      ]);
      final three = teesForPair(packs, TeeGroup(['gr', 'it', 'es']));
      expect(three.map((t) => t.pack.id), ['test_group']);
      expect(
        three.single.recipe.recipeId,
        SignatureResolver.heroList(_group, ['gr', 'it', 'es']).recipeId,
      );
      expect(three.single.recipe.content.flags.map((f) => f.code), [
        'gr',
        'it',
        'es',
      ]);
      // More than any design takes; a repeated country.
      expect(
        teesForPair(packs, TeeGroup(['gr', 'it', 'es', 'pt', 'fr'])),
        isEmpty,
      );
      expect(teesForPair(packs, TeeGroup(['gr', 'it', 'gr'])), isEmpty);
    });

    test('suggestions: a whole journey first, when a design takes it', () {
      final groups = pairSuggestions(
        trips: _trips,
        visits: _visits,
        maxGroup: 4,
      );
      expect(groups.first.codes, ['FR', 'IT', 'CH']);
      expect(groups.map((g) => g.key), containsAll(['FR,IT', 'IT,CH']));
      // Pairs only: as before.
      final pairs = pairSuggestions(trips: _trips, visits: _visits);
      expect(pairs.every((g) => g.length == 2), isTrue);
      // A journey longer than any design: its first maxGroup countries.
      expect(
        pairSuggestions(
          trips: _trips,
          visits: _visits,
          maxGroup: 2,
        ).first.codes,
        ['FR', 'IT'],
      );
    });

    test('Wear it: three new countries with a design for all of them', () {
      final offer = wearItOfferFor(
        ['gr', 'it', 'es'],
        hasTee: (_) => true,
        hasPairTee: (g) => g.length <= 4,
      );
      expect(offer, isA<WearItPair>());
      expect((offer! as WearItPair).pair.codes, ['GR', 'IT', 'ES']);
      expect(offer.countries, ['GR', 'IT', 'ES']);
      // No design for all five: pick one, as before.
      expect(
        wearItOfferFor(
          ['gr', 'it', 'es', 'pt', 'fr'],
          hasTee: (_) => true,
          hasPairTee: (g) => g.length <= 4,
        ),
        isA<WearItMany>(),
      );
    });

    test('Buy again keeps every country of a group', () {
      final ref = TeeReorder.designRef(
        packId: 'test_group',
        countryCode: 'gr',
        groupWith: ['it', 'es'],
      );
      expect(ref['countries'], ['GR', 'IT', 'ES']);
      final r = TeeReorder.fromJson({...ref, 'size': 'L'})!;
      expect(r.countries, ['GR', 'IT', 'ES']);
      expect(r.groupWith, ['IT', 'ES']);
      expect(r.pairWith, isNull);
    });
  });

  group('the chooser', () {
    testWidgets('picks two or more, up to the most any design takes', (
      tester,
    ) async {
      await _tall(tester);
      TeeGroup? opened;
      await tester.pumpWidget(
        _app(_overrides(), PairTeesScreen(onOpenPair: (_, g) => opened = g)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Countries together'), findsOneWidget);
      expect(find.text('Pick two or more'), findsOneWidget);
      // The journey FR → IT → CH is suggested whole.
      expect(find.byKey(const Key('pair-suggestion-FR-IT-CH')), findsOneWidget);

      for (final cc in ['FR', 'IT', 'CH']) {
        await _tapKey(tester, 'pair-pick-$cc');
        await tester.pump();
      }
      expect(
        tester.widget<Text>(find.byKey(const Key('pair-picked'))).data,
        'France, Italy & Switzerland',
      );
      await _tapKey(tester, 'pair-swap');
      await tester.pump();
      expect(
        tester.widget<Text>(find.byKey(const Key('pair-picked'))).data,
        'Switzerland, Italy & France',
      );
      // Full at four: a fifth pick drops the oldest.
      await _tapKey(tester, 'pair-pick-JP');
      await tester.pump();
      await _tapKey(tester, 'pair-pick-ES');
      await tester.pump();
      expect(
        tester.widget<Text>(find.byKey(const Key('pair-picked'))).data,
        'Italy, France, Japan & Spain',
      );
      await _tapKey(tester, 'pair-open');
      await tester.pump();
      expect(opened?.codes, ['IT', 'FR', 'JP', 'ES']);
    });
  });

  group('the group tee page', () {
    testWidgets('titled by the group; reverse; the cart gets the group', (
      tester,
    ) async {
      await _tall(tester);
      final sent = <(GarmentCartRequest, StudioV2PurchaseOptions)>[];
      await tester.pumpWidget(
        _app(
          _overrides(),
          SignatureTeeScreen(
            countryCode: 'gr',
            groupWith: const ['it', 'es'],
            onAddToCart: (context, r, o) async {
              sent.add((r, o));
              return true;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Greece, Italy & Spain'), findsOneWidget); // app bar
      expect(find.text('Test Group · Greece, Italy & Spain'), findsOneWidget);
      expect(find.byKey(const Key('tee-group-countries')), findsOneWidget);

      await _tapKey(tester, 'tee-pair-swap');
      await tester.pumpAndSettle();
      expect(find.text('Spain, Italy & Greece'), findsOneWidget);

      await _tapKey(tester, 'tee-size-M');
      await tester.pump();
      await _tapKey(tester, 'tee-add-to-cart');
      await tester.pumpAndSettle();
      final (r, _) = sent.single;
      expect(
        r.session.hero.recipeId,
        SignatureResolver.heroList(_group, ['es', 'it', 'gr']).recipeId,
      );
      expect(r.title, 'Spain, Italy & Greece · Test Group');
      expect(r.selectedCountryCodes, ['es', 'it', 'gr']);
      expect(r.designRef!['countries'], ['ES', 'IT', 'GR']);
    });

    testWidgets('a pair still offers both designs', (tester) async {
      await _tall(tester);
      await tester.pumpWidget(
        _app(
          _overrides(),
          const SignatureTeeScreen(countryCode: 'gr', pairWith: 'it'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tee-design-test_pair')), findsOneWidget);
      expect(find.byKey(const Key('tee-design-test_group')), findsOneWidget);
      expect(find.byKey(const Key('tee-pair-a')), findsOneWidget);
    });

    testWidgets('Buy again reopens the whole group', (tester) async {
      await _tall(tester);
      final reorder =
          TeeReorder.fromJson({
            ...TeeReorder.designRef(
              packId: 'test_group',
              countryCode: 'gr',
              groupWith: ['it', 'es'],
            ),
            'garmentName': 'Black',
            'size': 'L',
          })!;
      await tester.pumpWidget(
        _app(
          _overrides(),
          SignatureTeeScreen(
            countryCode: reorder.countryCode,
            groupWith: reorder.groupWith,
            packId: reorder.packId,
            reorder: reorder,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Test Group · Greece, Italy & Spain'), findsOneWidget);
    });
  });
}
