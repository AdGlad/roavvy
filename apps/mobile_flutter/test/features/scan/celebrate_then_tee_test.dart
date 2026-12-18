import 'dart:io';
import 'dart:ui' as ui;

import 'package:design_forge/design_forge.dart';
import 'package:design_forge_render/design_forge_render.dart';
import 'package:design_studio/design_studio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/commerce/commerce_flag.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/core/ux_v3_flags.dart';
import 'package:mobile_flutter/features/map/country_visual_state.dart';
import 'package:mobile_flutter/features/celebration/celebration_moment_view.dart';
import 'package:mobile_flutter/features/journey/journey_flags.dart';
import 'package:mobile_flutter/features/map/discovery_overlay.dart';
import 'package:mobile_flutter/features/merch/shopify_pricing_repository.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tees.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/wear_it.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/wear_it_pending.dart';
import 'package:mobile_flutter/features/memory/memory_pulse_service.dart';
import 'package:mobile_flutter/features/scan/scan_summary_screen.dart';
import 'package:mobile_flutter/features/xp/xp_event.dart';
import 'package:mobile_flutter/features/xp/xp_notifier.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A new country is celebrated, then its tee is offered — from the scan
/// summary's "Celebrate" button, which replaced the "Create a travel card"
/// nudge.
///
/// Real packs from the package, nothing rendered, nothing reaching Firebase
/// or Shopify.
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

/// The memory tray after the tee offer: already shown today.
class _ShownToday implements MemoryPulseService {
  @override
  Future<bool> wasShownToday(DateTime now) async => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubXpNotifier extends StateNotifier<XpState> implements XpNotifier {
  _StubXpNotifier() : super(XpState.zero);

  @override
  Stream<int> get xpEarned => const Stream.empty();

  @override
  Stream<XpAwarded> get awards => const Stream.empty();

  @override
  Future<void> award(XpEvent event, {String source = 'unknown'}) async {}

  @override
  Future<int> awardOnce({
    required String key,
    required XpReason reason,
    required String source,
    int? amount,
    DateTime? at,
  }) async => 0;

  @override
  Future<int> awardRegionBonuses(
    Iterable<String> unlockedAchievementIds, {
    required String source,
  }) async => 0;
}

Future<bool> _scanThenCelebrate(
  WidgetTester tester, {
  required bool commerce,
  bool isFirstImport = false,
  bool queue = false,
  List<String>? momentsSeen,
  UxV3Flags flags = UxV3Flags.off,
}) async {
  // Each audio player opens its own event channel; none exists in tests.
  final onError = FlutterError.onError;
  FlutterError.onError = (d) {
    if (d.exception is MissingPluginException) return;
    onError?.call(d);
  };
  await tester.binding.setSurfaceSize(const Size(430, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  var done = false;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ..._overrides(commerce: commerce, log: []),
        xpNotifierProvider.overrideWith((_) => _StubXpNotifier()),
        memoryPulseServiceProvider.overrideWithValue(_ShownToday()),
        // M332: the celebration queue runs behind journey_v2_phase2.
        journeyFlagsProvider.overrideWithValue(
          JourneyFlags(phase1: queue, phase2: queue),
        ),
        uxV3FlagsProvider.overrideWithValue(flags),
      ],
      child: MaterialApp(
        home: ScanSummaryScreen(
          newCountries: const [
            EffectiveVisitedCountry(countryCode: 'PT', hasPhotoEvidence: true),
          ],
          newAchievementIds: const [],
          newCodes: const ['PT'],
          isFirstImport: isFirstImport,
          onDone: () => done = true,
        ),
      ),
    ),
  );
  await tester.pump(const Duration(seconds: 1));
  expect(find.text('Create a travel card →'), findsNothing);

  // Celebrate → the country's celebration.
  await tester.tap(find.byKey(const Key('scan-celebrate')));
  // The flow awaits its repositories (SharedPreferences) before pushing the
  // celebration; let those settle in real time.
  for (
    var i = 0;
    i < 30 && find.byType(DiscoveryOverlay).evaluate().isEmpty;
    i++
  ) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 200));
  }
  expect(find.byType(DiscoveryOverlay), findsOneWidget);
  final overlay = tester.widget<DiscoveryOverlay>(
    find.byType(DiscoveryOverlay),
  );
  overlay.onDone();
  final sheet = find.byKey(const Key('wear-it-sheet'));
  final moment = find.byType(CelebrationMomentView);
  for (var i = 0; i < 40 && sheet.evaluate().isEmpty && !done; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 200));
    if (moment.evaluate().isNotEmpty) {
      momentsSeen?.add(
        tester.widget<CelebrationMomentView>(moment).moment.headline,
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.byKey(const Key('celebration-continue')));
      await tester.pump(const Duration(milliseconds: 400));
    }
  }
  // Let the celebration's delayed effects (confetti, messages) run out.
  await tester.pump(const Duration(seconds: 10));
  FlutterError.onError = onError;
  return done;
}

/// The celebration plays a sound: answer the audio plugin's channels so it
/// is silent here.
void _silenceAudio() {
  final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final name in [
    'xyz.luan/audioplayers',
    'xyz.luan/audioplayers.global',
  ]) {
    m.setMockMethodCallHandler(MethodChannel(name), (_) async => null);
  }
  for (final name in ['xyz.luan/audioplayers.global/events']) {
    m.setMockStreamHandler(
      EventChannel(name),
      MockStreamHandler.inline(onListen: (_, __) {}),
    );
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    _silenceAudio();
  });

  testWidgets('Celebrate: the celebration, then the new country\'s tee', (
    tester,
  ) async {
    await _scanThenCelebrate(tester, commerce: true);
    expect(find.byKey(const Key('wear-it-sheet')), findsOneWidget);
    expect(find.text('Wear Portugal'), findsOneWidget);
  });

  testWidgets('commerce off: the celebration, then the map (no tee)', (
    tester,
  ) async {
    final done = await _scanThenCelebrate(tester, commerce: false);
    expect(find.byKey(const Key('wear-it-sheet')), findsNothing);
    expect(done, isTrue);
  });

  testWidgets('queue on: the celebration, the new-continent moment, then '
      'the tee last', (tester) async {
    final moments = <String>[];
    await _scanThenCelebrate(
      tester,
      commerce: true,
      queue: true,
      momentsSeen: moments,
    );
    expect(moments, ['NEW CONTINENT · EUROPE']);
    expect(find.byKey(const Key('wear-it-sheet')), findsOneWidget);
    expect(find.text('Wear Portugal'), findsOneWidget);
  });

  testWidgets('queue on, commerce off: the moment, then the map', (
    tester,
  ) async {
    final moments = <String>[];
    final done = await _scanThenCelebrate(
      tester,
      commerce: false,
      queue: true,
      momentsSeen: moments,
    );
    expect(moments, ['NEW CONTINENT · EUROPE']);
    expect(find.byKey(const Key('wear-it-sheet')), findsNothing);
    expect(done, isTrue);
  });

  // M367 (ux_v3_structure): memories first, merch last. The celebration
  // plays with no commerce UI; the offer waits for the next app open.
  for (final queue in [false, true]) {
    testWidgets('M367 flag on${queue ? ' (queue)' : ''}: no tee during the '
        'celebration, the offer is kept for the next open', (tester) async {
      final done = await _scanThenCelebrate(
        tester,
        commerce: true,
        queue: queue,
        flags: const UxV3Flags(structure: true),
      );
      expect(find.byKey(const Key('wear-it-sheet')), findsNothing);
      expect(done, isTrue);
      final pending = await tester.runAsync(
        () => const WearItPendingStore().read(),
      );
      expect(pending?.codes, ['PT']);
    });
  }
}
