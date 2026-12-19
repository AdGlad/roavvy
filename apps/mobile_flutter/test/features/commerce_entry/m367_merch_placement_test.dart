import 'dart:convert';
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
import 'package:mobile_flutter/features/commerce_entry/wear_it_next_open.dart';
import 'package:mobile_flutter/features/merch/merch_post_purchase_screen.dart';
import 'package:mobile_flutter/features/merch/merch_variant_lookup.dart';
import 'package:mobile_flutter/features/merch/shopify_pricing_repository.dart';
import 'package:mobile_flutter/features/merch/tee_on_its_way.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tees.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/wear_it.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/wear_it_pending.dart';
import 'package:mobile_flutter/features/world_leap/application/world_leap_analytics_service.dart'
    show IAnalyticsLogger;
import 'package:shared_preferences/shared_preferences.dart';

/// M367 "Merch after memories" (ux_v3_structure, ADR-199): the "Wear it"
/// offer moves from the moment of discovery to the next app open, and a
/// purchase ends on a share moment.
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

class _Events implements IAnalyticsLogger {
  final events = <(String, Map<String, Object>)>[];
  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async =>
      events.add((name, parameters));
}

final DateTime _t0 = DateTime(2026, 12, 2, 12);

const _on = UxV3Flags(structure: true);

List<Override> _overrides({
  bool commerce = true,
  UxV3Flags flags = _on,
  required DateTime Function() clock,
  required _Events events,
}) => [
  commerceBuildProvider.overrideWithValue(commerce),
  commerceRemoteSwitchProvider.overrideWithValue(true),
  uxV3FlagsProvider.overrideWithValue(flags),
  signatureCatalogProvider.overrideWith(
    (ref) async => SignatureCatalog([_single, _pair]),
  ),
  signatureTeeRenderServiceProvider.overrideWithValue(
    RenderService(_NoRender()),
  ),
  shopifyPricingProvider.overrideWith(
    (ref) async => const MerchPrices(tshirtFromPrice: r'$39.00'),
  ),
  effectiveVisitsProvider.overrideWith((ref) async => const []),
  tripListProvider.overrideWith((ref) async => const []),
  wearItClockProvider.overrideWithValue(clock),
  wearItLoggerProvider.overrideWithValue((_, __) {}),
  wearItAnalyticsProvider.overrideWithValue(WearItAnalytics(events)),
];

/// Two buttons: the scan flow's call and the next open's.
Widget _host(List<Override> overrides, {List<String> codes = const ['PT']}) =>
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        home: Builder(
          builder:
              (context) => Scaffold(
                body: Column(
                  children: [
                    TextButton(
                      key: const Key('scan'),
                      onPressed:
                          () => CommerceEntry.maybeShowWearIt(
                            context,
                            codes,
                            isFirstImport: false,
                          ),
                      child: const Text('scan'),
                    ),
                    TextButton(
                      key: const Key('open'),
                      onPressed:
                          () => CommerceEntry.maybeShowPendingWearIt(
                            context,
                            coldStart: true,
                          ),
                      child: const Text('open'),
                    ),
                  ],
                ),
              ),
        ),
      ),
    );

final _sheet = find.byKey(const Key('wear-it-sheet'));

String _pendingJson(List<String> codes, {bool firstImport = false}) =>
    jsonEncode(
      PendingWearIt(
        codes: codes,
        isFirstImport: firstImport,
        recordedAt: _t0,
      ).toJson(),
    );

Future<void> _tall(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(430, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Future<void> _closeSheet(WidgetTester tester) async {
  await tester.tapAt(const Offset(10, 10));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    debugResetWearItNextOpen();
  });

  group('isWearItNextOpen', () {
    final pending = PendingWearIt(
      codes: const ['PT'],
      isFirstImport: false,
      recordedAt: _t0,
    );
    test('a cold start is the next open', () {
      expect(
        isWearItNextOpen(
          pending: pending,
          coldStart: true,
          backgroundedAt: null,
          now: _t0,
        ),
        isTrue,
      );
    });
    test('a resume counts after 30 minutes away', () {
      bool resume(Duration away, {Duration leftAfter = Duration.zero}) =>
          isWearItNextOpen(
            pending: pending,
            coldStart: false,
            backgroundedAt: _t0.add(leftAfter),
            now: _t0.add(leftAfter).add(away),
          );
      expect(resume(const Duration(minutes: 29)), isFalse);
      expect(resume(const Duration(minutes: 30)), isTrue);
      expect(
        resume(const Duration(hours: 2), leftAfter: const Duration(hours: 1)),
        isTrue,
      );
    });
    test('an offer recorded while away waits for the open after', () {
      expect(
        isWearItNextOpen(
          pending: pending,
          coldStart: false,
          backgroundedAt: _t0.subtract(const Duration(minutes: 1)),
          now: _t0.add(const Duration(hours: 1)),
        ),
        isFalse,
      );
    });
  });

  group('WearItPendingStore', () {
    test('a second scan adds its countries to the same offer', () async {
      const store = WearItPendingStore();
      await store.record(['pt'], isFirstImport: true, now: _t0);
      await store.record(['ES', 'PT'], isFirstImport: false, now: _t0);
      final p = await store.read();
      expect(p!.codes, ['PT', 'ES']);
      expect(p.isFirstImport, isFalse);
      await store.clear();
      expect(await store.read(), isNull);
    });
  });

  group('flag on', () {
    testWidgets('the scan shows no sheet and keeps the offer', (tester) async {
      await _tall(tester);
      final events = _Events();
      await tester.pumpWidget(
        _host(_overrides(clock: () => _t0, events: events)),
      );
      await _tap(tester, 'scan');

      expect(_sheet, findsNothing);
      expect(events.events, isEmpty);
      final pending = await const WearItPendingStore().read();
      expect(pending!.codes, ['PT']);
    });

    testWidgets('the next open shows it once, with source next_open', (
      tester,
    ) async {
      await _tall(tester);
      final events = _Events();
      await tester.pumpWidget(
        _host(_overrides(clock: () => _t0, events: events)),
      );
      await _tap(tester, 'scan');
      await _tap(tester, 'open');

      expect(_sheet, findsOneWidget);
      expect(find.text('Wear Portugal'), findsOneWidget);
      expect(events.events.single.$1, kEventWearItShown);
      expect(events.events.single.$2['source'], WearItSource.nextOpen);

      await tester.tap(find.byKey(const Key('wear-it-make')));
      await tester.pumpAndSettle();
      expect(events.events.last.$1, kEventWearItTapped);
      expect(events.events.last.$2['source'], WearItSource.nextOpen);

      // At most once.
      await tester.pageBack();
      await tester.pumpAndSettle();
      await _tap(tester, 'open');
      expect(_sheet, findsNothing);
      expect(await const WearItPendingStore().read(), isNull);
    });

    testWidgets('muted by Not now: not shown, and not kept', (tester) async {
      SharedPreferences.setMockInitialValues({
        'wear_it.pending_v1': _pendingJson(['PT']),
        'wear_it.muted_until_ms':
            _t0.add(const Duration(days: 3)).millisecondsSinceEpoch,
      });
      await _tall(tester);
      await tester.pumpWidget(
        _host(_overrides(clock: () => _t0, events: _Events())),
      );
      await _tap(tester, 'open');
      expect(_sheet, findsNothing);
      expect(await const WearItPendingStore().read(), isNull);
    });

    testWidgets('Tee suggestions off: not shown', (tester) async {
      SharedPreferences.setMockInitialValues({
        'wear_it.pending_v1': _pendingJson(['PT']),
        'wear_it.suggestions_on': false,
      });
      await _tall(tester);
      await tester.pumpWidget(
        _host(_overrides(clock: () => _t0, events: _Events())),
      );
      await _tap(tester, 'open');
      expect(_sheet, findsNothing);
    });

    testWidgets('the first-ever import: not shown', (tester) async {
      SharedPreferences.setMockInitialValues({
        'wear_it.pending_v1': _pendingJson(['PT'], firstImport: true),
      });
      await _tall(tester);
      await tester.pumpWidget(
        _host(_overrides(clock: () => _t0, events: _Events())),
      );
      await _tap(tester, 'open');
      expect(_sheet, findsNothing);
    });

    testWidgets('commerce off (ADR-180): nothing recorded, nothing shown', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        'wear_it.pending_v1': _pendingJson(['PT']),
      });
      await _tall(tester);
      await tester.pumpWidget(
        _host(_overrides(commerce: false, clock: () => _t0, events: _Events())),
      );
      await _tap(tester, 'open');
      expect(_sheet, findsNothing);
    });
  });

  group('flag off', () {
    testWidgets('the scan shows the sheet straight away, as before', (
      tester,
    ) async {
      await _tall(tester);
      final events = _Events();
      await tester.pumpWidget(
        _host(
          _overrides(flags: UxV3Flags.off, clock: () => _t0, events: events),
        ),
      );
      await _tap(tester, 'scan');
      expect(_sheet, findsOneWidget);
      expect(events.events.single.$2['source'], WearItSource.celebration);
      expect(await const WearItPendingStore().read(), isNull);
    });

    testWidgets('a stored offer is never shown', (tester) async {
      SharedPreferences.setMockInitialValues({
        'wear_it.pending_v1': _pendingJson(['PT']),
      });
      await _tall(tester);
      await tester.pumpWidget(
        _host(
          _overrides(flags: UxV3Flags.off, clock: () => _t0, events: _Events()),
        ),
      );
      await _tap(tester, 'open');
      expect(_sheet, findsNothing);
    });
  });

  group('WearItNextOpen (the shell host)', () {
    Widget shell(List<Override> overrides) => ProviderScope(
      overrides: overrides,
      child: const MaterialApp(
        home: Scaffold(body: Stack(children: [WearItNextOpen()])),
      ),
    );

    testWidgets('cold start with an offer: shown after a moment', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        'wear_it.pending_v1': _pendingJson(['PT']),
      });
      await _tall(tester);
      await tester.pumpWidget(
        shell(_overrides(clock: () => _t0, events: _Events())),
      );
      await tester.pump();
      expect(_sheet, findsNothing);
      await tester.pump(kWearItNextOpenDelay);
      await tester.pumpAndSettle();
      expect(_sheet, findsOneWidget);
    });

    testWidgets('a shell rebuilt in the same session is not a new open', (
      tester,
    ) async {
      await _tall(tester);
      await tester.pumpWidget(
        shell(_overrides(clock: () => _t0, events: _Events())),
      );
      await tester.pump();
      // A scan in this session, then the shell is rebuilt.
      await const WearItPendingStore().record(
        ['PT'],
        isFirstImport: false,
        now: _t0,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        shell(_overrides(clock: () => _t0, events: _Events())),
      );
      await tester.pump(kWearItNextOpenDelay);
      await tester.pumpAndSettle();
      expect(_sheet, findsNothing);
    });

    testWidgets('resume: only after 30 minutes away', (tester) async {
      await _tall(tester);
      var now = _t0;
      await tester.pumpWidget(
        shell(_overrides(clock: () => now, events: _Events())),
      );
      await tester.pump();
      // A scan in this session records the offer.
      await const WearItPendingStore().record(
        ['PT'],
        isFirstImport: false,
        now: now,
      );

      Future<void> away(Duration d) async {
        for (final s in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(s);
        }
        now = now.add(d);
        for (final s in [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(s);
        }
        await tester.pump();
        await tester.pump(kWearItNextOpenDelay);
        await tester.pumpAndSettle();
      }

      await away(const Duration(minutes: 10));
      expect(_sheet, findsNothing);
      await away(const Duration(minutes: 45));
      expect(_sheet, findsOneWidget);
      await _closeSheet(tester);

      // Once only.
      await away(const Duration(hours: 2));
      expect(_sheet, findsNothing);
    });

    testWidgets('flag off: never shown', (tester) async {
      SharedPreferences.setMockInitialValues({
        'wear_it.pending_v1': _pendingJson(['PT']),
      });
      await _tall(tester);
      await tester.pumpWidget(
        shell(
          _overrides(flags: UxV3Flags.off, clock: () => _t0, events: _Events()),
        ),
      );
      await tester.pump(kWearItNextOpenDelay);
      await tester.pumpAndSettle();
      expect(_sheet, findsNothing);
    });
  });

  group('post-purchase share moment', () {
    const items = [
      PurchasedLine(title: 'Portugal', detail: 'T-shirt · Black · L'),
    ];

    testWidgets('flag on: My Roavvy tee is on its way, Share, Back to Roavvy', (
      tester,
    ) async {
      await _tall(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [uxV3FlagsProvider.overrideWithValue(_on)],
          child: const MaterialApp(
            home: MerchPostPurchaseScreen(
              product: MerchProduct.tshirt,
              countryCount: 1,
              items: items,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('tee-on-its-way-card')), findsOneWidget);
      expect(find.text(kTeeOnItsWayHeadline), findsOneWidget);
      expect(find.byKey(const Key('tee-on-its-way-share')), findsOneWidget);
      expect(find.text('Back to Roavvy'), findsOneWidget);
      expect(find.text('Your order is on its way!'), findsNothing);
    });

    testWidgets('flag off: unchanged', (tester) async {
      await _tall(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [uxV3FlagsProvider.overrideWithValue(UxV3Flags.off)],
          child: const MaterialApp(
            home: MerchPostPurchaseScreen(
              product: MerchProduct.tshirt,
              countryCount: 1,
              items: items,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('tee-on-its-way-card')), findsNothing);
      expect(find.text('Your order is on its way!'), findsOneWidget);
      expect(find.text('Back to my map'), findsOneWidget);
    });
  });
}
