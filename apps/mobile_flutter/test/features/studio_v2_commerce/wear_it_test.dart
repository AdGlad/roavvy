import 'dart:io';
import 'dart:ui' as ui;

import 'package:design_forge/design_forge.dart';
import 'package:design_forge_render/design_forge_render.dart';
import 'package:design_studio/design_studio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/commerce/commerce_flag.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/core/ux_v3_flags.dart';
import 'package:mobile_flutter/features/commerce_entry/commerce_entry.dart';
import 'package:mobile_flutter/features/map/country_celebration_carousel.dart';
import 'package:mobile_flutter/features/map/country_visual_state.dart';
import 'package:mobile_flutter/features/map/discovery_overlay.dart';
import 'package:mobile_flutter/features/merch/shopify_pricing_repository.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tee_screen.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tees.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/wear_it.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/wear_it_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// M222 — the "Wear it" tee sheet after a new-country celebration.
///
/// Real packs from the package (torn_flag: one country; shared_heart: two),
/// nothing rendered (previews stay on their placeholder), nothing reaching
/// Firebase or Shopify.
SignatureRecipe _load(String id) => SignaturePackCodec.decode(
  File(
    '../../packages/design_studio/assets/signature/$id.pack.json',
  ).readAsStringSync(),
);
final SignatureRecipe _single = _load('torn_flag');
final SignatureRecipe _pair = _load('shared_heart');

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

final DateTime _now = DateTime(2026, 12, 2, 12);

List<Override> _overrides({
  required bool commerce,
  required List<(String, Map<String, Object>)> log,
  List<SignatureRecipe>? packs,
}) => [
  commerceBuildProvider.overrideWithValue(commerce),
  // M367 moves the sheet to the next app open; these cover the flag off.
  uxV3FlagsProvider.overrideWithValue(UxV3Flags.off),
  commerceRemoteSwitchProvider.overrideWithValue(true),
  signatureCatalogProvider.overrideWith(
    (ref) async => SignatureCatalog(packs ?? [_single, _pair]),
  ),
  signatureTeeRenderServiceProvider.overrideWithValue(
    RenderService(_NoRender()),
  ),
  shopifyPricingProvider.overrideWith(
    (ref) async => const MerchPrices(tshirtFromPrice: r'$39.00'),
  ),
  effectiveVisitsProvider.overrideWith((ref) async => const []),
  tripListProvider.overrideWith((ref) async => const []),
  wearItClockProvider.overrideWithValue(() => _now),
  wearItLoggerProvider.overrideWithValue((e, p) => log.add((e, p))),
  // Celebration globe.
  polygonsProvider.overrideWithValue(const []),
  countryVisualStatesProvider.overrideWithValue(const {}),
  countryTripCountsProvider.overrideWith((_) async => const <String, int>{}),
];

/// A screen with one button that runs the scan flow's call.
Widget _host(
  List<Override> overrides,
  List<String> codes, {
  bool firstImport = false,
}) => ProviderScope(
  overrides: overrides,
  child: MaterialApp(
    home: Builder(
      builder:
          (context) => Scaffold(
            body: Center(
              child: TextButton(
                key: const Key('go'),
                onPressed:
                    () => CommerceEntry.maybeShowWearIt(
                      context,
                      codes,
                      isFirstImport: firstImport,
                    ),
                child: const Text('go'),
              ),
            ),
          ),
    ),
  ),
);

Future<void> _tall(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(430, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

Future<void> _go(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('go')));
  await tester.pumpAndSettle();
}

final _sheet = find.byKey(const Key('wear-it-sheet'));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('wearItOfferFor', () {
    bool all(String _) => true;
    bool none(Object _) => false;

    test('one new country with a tee: single', () {
      final o = wearItOfferFor(['pt'], hasTee: all, hasPairTee: none);
      expect(o, isA<WearItSingle>());
      expect((o! as WearItSingle).countryCode, 'PT');
    });

    test('two with a pair design: the pair, in scan order', () {
      final o = wearItOfferFor(
        ['PT', 'ES'],
        hasTee: all,
        hasPairTee: (_) => true,
      );
      expect(o, isA<WearItPair>());
      expect((o! as WearItPair).pair, teePair('PT', 'ES'));
    });

    test('two without a pair design: the first single', () {
      final o = wearItOfferFor(['PT', 'ES'], hasTee: all, hasPairTee: none);
      expect((o! as WearItSingle).countryCode, 'PT');
    });

    test('three or more: pick one, only those with a tee', () {
      final o = wearItOfferFor(
        ['PT', 'XX', 'ES', 'FR'],
        hasTee: (c) => c != 'XX',
        hasPairTee: none,
      );
      expect((o! as WearItMany).countryCodes, ['PT', 'ES', 'FR']);
    });

    test('many with one tee left: single', () {
      final o = wearItOfferFor(
        ['PT', 'ES', 'FR'],
        hasTee: (c) => c == 'ES',
        hasPairTee: none,
      );
      expect((o! as WearItSingle).countryCode, 'ES');
    });

    test('no tee for any: nothing', () {
      expect(wearItOfferFor(['PT'], hasTee: none, hasPairTee: none), isNull);
      expect(wearItOfferFor(const [], hasTee: all, hasPairTee: none), isNull);
    });
  });

  group('decideWearIt', () {
    const offer = WearItSingle('PT');
    WearItDecision decide({
      bool commerceOn = true,
      bool suggestionsOn = true,
      bool isFirstImport = false,
      DateTime? mutedUntil,
      WearItOffer? offer = offer,
    }) => decideWearIt(
      commerceOn: commerceOn,
      suggestionsOn: suggestionsOn,
      isFirstImport: isFirstImport,
      mutedUntil: mutedUntil,
      now: _now,
      offer: offer,
    );

    test('shows when everything allows', () {
      expect(decide(), WearItDecision.show);
    });
    test('commerce off', () {
      expect(decide(commerceOn: false), WearItDecision.commerceOff);
    });
    test('Tee suggestions off', () {
      expect(decide(suggestionsOn: false), WearItDecision.suggestionsOff);
    });
    test('first-ever import', () {
      expect(decide(isFirstImport: true), WearItDecision.firstImport);
    });
    test('muted by Not now until the mute ends', () {
      expect(
        decide(mutedUntil: _now.add(const Duration(days: 1))),
        WearItDecision.muted,
      );
      expect(
        decide(mutedUntil: _now.subtract(const Duration(minutes: 1))),
        WearItDecision.show,
      );
    });
    test('no design fits', () {
      expect(decide(offer: null), WearItDecision.noTee);
    });
  });

  group('the sheet in the scan flow', () {
    testWidgets('one country: the tee on the shirt, Make my tee opens it', (
      tester,
    ) async {
      await _tall(tester);
      final log = <(String, Map<String, Object>)>[];
      await tester.pumpWidget(
        _host(_overrides(commerce: true, log: log), const ['PT']),
      );
      await _go(tester);

      expect(_sheet, findsOneWidget);
      expect(find.text('Wear Portugal'), findsOneWidget);
      expect(find.textContaining(r'from $39.00'), findsOneWidget);
      expect(find.byType(WearItSheet), findsOneWidget);
      expect(log.map((e) => e.$1), [kWearItShown]);

      await tester.tap(find.byKey(const Key('wear-it-make')));
      await tester.pumpAndSettle();
      expect(_sheet, findsNothing);
      final screen = tester.widget<SignatureTeeScreen>(
        find.byType(SignatureTeeScreen),
      );
      expect(screen.countryCode, 'PT');
      expect(screen.pairWith, isNull);
      expect(log.map((e) => e.$1), [kWearItShown, kWearItOpened]);
    });

    testWidgets('two countries: the pair sheet opens the pair tee', (
      tester,
    ) async {
      await _tall(tester);
      final log = <(String, Map<String, Object>)>[];
      await tester.pumpWidget(
        _host(_overrides(commerce: true, log: log), const ['PT', 'ES']),
      );
      await _go(tester);

      expect(find.text('Wear Portugal & Spain'), findsOneWidget);
      await tester.tap(find.byKey(const Key('wear-it-make')));
      await tester.pumpAndSettle();
      final screen = tester.widget<SignatureTeeScreen>(
        find.byType(SignatureTeeScreen),
      );
      expect(screen.countryCode, 'PT');
      expect(screen.groupWith, ['ES']);
      expect(log.first.$2['kind'], 'pair');
    });

    testWidgets('three countries with a design for all: one shirt (M241)', (
      tester,
    ) async {
      await _tall(tester);
      await tester.pumpWidget(
        _host(_overrides(commerce: true, log: []), const ['PT', 'ES', 'FR']),
      );
      await _go(tester);

      expect(find.text('Wear Portugal, Spain & France'), findsOneWidget);
      await tester.tap(find.byKey(const Key('wear-it-make')));
      await tester.pumpAndSettle();
      final screen = tester.widget<SignatureTeeScreen>(
        find.byType(SignatureTeeScreen),
      );
      expect(screen.countryCode, 'PT');
      expect(screen.groupWith, ['ES', 'FR']);
    });

    testWidgets('two countries, no pair design: the first country', (
      tester,
    ) async {
      await _tall(tester);
      await tester.pumpWidget(
        _host(_overrides(commerce: true, log: [], packs: [_single]), const [
          'PT',
          'ES',
        ]),
      );
      await _go(tester);
      expect(find.text('Wear Portugal'), findsOneWidget);
    });

    testWidgets('many countries, no design for all: pick one, the shirt '
        'follows the pick', (tester) async {
      await _tall(tester);
      await tester.pumpWidget(
        _host(_overrides(commerce: true, log: [], packs: [_single]), const [
          'PT',
          'ES',
          'FR',
        ]),
      );
      await _go(tester);

      expect(find.text('3 NEW COUNTRIES'), findsOneWidget);
      expect(find.text('Wear Portugal'), findsOneWidget);
      await tester.tap(find.byKey(const Key('wear-it-pick-FR')));
      await tester.pumpAndSettle();
      expect(find.text('Wear France'), findsOneWidget);

      await tester.tap(find.byKey(const Key('wear-it-make')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<SignatureTeeScreen>(find.byType(SignatureTeeScreen))
            .countryCode,
        'FR',
      );
    });

    testWidgets('Not now closes it and mutes it for 7 days', (tester) async {
      await _tall(tester);
      final log = <(String, Map<String, Object>)>[];
      await tester.pumpWidget(
        _host(_overrides(commerce: true, log: log), const ['PT']),
      );
      await _go(tester);
      await tester.tap(find.byKey(const Key('wear-it-not-now')));
      await tester.pumpAndSettle();
      expect(_sheet, findsNothing);
      expect(find.byType(SignatureTeeScreen), findsNothing);
      expect(log.last.$1, kWearItDismissed);
      expect(log.last.$2['via'], 'not_now');

      final until = await const WearItStore().mutedUntil();
      expect(until, _now.add(kWearItMute));

      // The next scan: muted.
      await _go(tester);
      expect(_sheet, findsNothing);
    });

    testWidgets('a swipe away does not mute', (tester) async {
      await _tall(tester);
      final log = <(String, Map<String, Object>)>[];
      await tester.pumpWidget(
        _host(_overrides(commerce: true, log: log), const ['PT']),
      );
      await _go(tester);
      await tester.tapAt(const Offset(10, 10)); // the barrier
      await tester.pumpAndSettle();
      expect(_sheet, findsNothing);
      expect(log.last.$2['via'], 'swipe');
      expect(await const WearItStore().mutedUntil(), isNull);
    });

    testWidgets('not shown when Tee suggestions is off', (tester) async {
      SharedPreferences.setMockInitialValues({'wear_it.suggestions_on': false});
      await _tall(tester);
      await tester.pumpWidget(
        _host(_overrides(commerce: true, log: []), const ['PT']),
      );
      await _go(tester);
      expect(_sheet, findsNothing);
    });

    testWidgets('not shown on the first-ever import', (tester) async {
      await _tall(tester);
      await tester.pumpWidget(
        _host(_overrides(commerce: true, log: []), const [
          'PT',
        ], firstImport: true),
      );
      await _go(tester);
      expect(_sheet, findsNothing);
    });

    testWidgets('not shown when commerce is off', (tester) async {
      await _tall(tester);
      final log = <(String, Map<String, Object>)>[];
      await tester.pumpWidget(
        _host(_overrides(commerce: false, log: log), const ['PT']),
      );
      await _go(tester);
      expect(_sheet, findsNothing);
      expect(log, isEmpty);
    });

    testWidgets('not shown when no design fits', (tester) async {
      await _tall(tester);
      await tester.pumpWidget(
        _host(_overrides(commerce: true, log: [], packs: const []), const [
          'PT',
        ]),
      );
      await _go(tester);
      expect(_sheet, findsNothing);
    });
  });

  group('Tee suggestions setting', () {
    testWidgets('the switch turns the sheet off and is remembered', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(commerce: true, log: []),
          child: MaterialApp(
            home: Scaffold(body: CommerceEntry.teeSuggestionsSwitch()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final tile = find.byKey(const Key('tee-suggestions-switch'));
      expect(tester.widget<SwitchListTile>(tile).value, isTrue);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(tile).value, isFalse);
      expect(await const WearItStore().suggestionsOn(), isFalse);
    });

    testWidgets('hidden when commerce is off', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(commerce: false, log: []),
          child: MaterialApp(
            home: Scaffold(body: CommerceEntry.teeSuggestionsSwitch()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tee-suggestions-switch')), findsNothing);
    });
  });

  group('the celebration itself', () {
    for (final commerce in [true, false]) {
      testWidgets('no inline tee strip any more (commerce $commerce)', (
        tester,
      ) async {
        await tester.binding.setSurfaceSize(const Size(430, 1400));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          ProviderScope(
            overrides: _overrides(commerce: commerce, log: []),
            child: MaterialApp(
              home: DiscoveryOverlay(
                isoCode: 'PT',
                xpEarned: 50,
                onDone: () {},
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();
        expect(find.text('Get this tee'), findsNothing);
        await tester.pumpWidget(
          ProviderScope(
            overrides: _overrides(commerce: commerce, log: []),
            child: MaterialApp(
              home: CountryCelebrationCarousel(
                codes: const ['PT', 'ES'],
                firstVisitedByCode: const {},
                onDone: () {},
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('Get this tee'), findsNothing);
        await tester.pump(const Duration(seconds: 4));
      });
    }
  });
}
