import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:design_studio/design_studio.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/merch/merch_storage_uploader.dart';
import 'package:mobile_flutter/features/merch/merch_variant_lookup.dart';
import 'package:mobile_flutter/features/merch/shopify_pricing_repository.dart';
import 'package:mobile_flutter/features/studio_v2/host/bundle_asset_resolver.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/production_print_specs.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tees.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/tee_reorder.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/studio_v2_cart_service.dart';

/// M253 — the women's micro-rib tank (Bella+Canvas 1012, Printful 780): both
/// faces print on a 7"×8" file, the tee's layout scaled ×0.5.
class _Uploader implements MerchStorageUploader {
  final Map<String, Uint8List> uploaded = {};

  @override
  Future<String> upload(Uint8List bytes, String storagePath) async {
    uploaded[storagePath] = bytes;
    return storagePath;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<ui.Image> _decode(Uint8List png) async =>
    (await (await ui.instantiateImageCodec(png)).getNextFrame()).image;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final out = Platform.environment['M253_OUT'];

  test('both faces are 7"×8" files at the rib tank\'s own spots (M267)', () {
    final layout = PrintLayoutPreset.crestAndBack.layout.withBrandMark(false);
    final back =
        tshirtPrintSpec(
          PrintPlacement.backFull,
          zone: layout.back,
          layout: layout,
          kind: GarmentKind.rib,
        )!;
    expect((back.canvasWidthPx, back.canvasHeightPx), (1050, 1200));
    // M267: Main fills the whole 7"×8" area.
    expect(back.artworkArea, const ui.Rect.fromLTWH(0, 0, 1050, 1200));
    final crest =
        tshirtPrintSpec(
          PrintPlacement.frontLeftChest,
          zone: layout.front,
          layout: layout,
          kind: GarmentKind.rib,
        )!;
    expect((crest.canvasWidthPx, crest.canvasHeightPx), (1050, 1200));
    // M267: a 2.25" crest at (4.475, 1): 2.1" right of centre, 1" down.
    expect(
      crest.artworkArea,
      const ui.Rect.fromLTWH(671.25, 150, 337.5, 337.5),
    );
    expect(crest.productKey, 'rib_tank');
  });

  test('the price and Buy again know the rib tank', () {
    final p = MerchPrices.fromJson({
      'tshirtPrice': {'amount': '29.99', 'currencyCode': 'AUD'},
      'ribPrice': {'amount': '32.00', 'currencyCode': 'AUD'},
    });
    expect(p.ribAvailable, isTrue);
    expect(p.tankAvailable, isFalse);
    expect(p.teePrice(markFree: false, rib: true), contains('32.00'));
    expect(TeeReorder.variantOptions('roavvy:rib:Baby Blue:XS'), (
      'Baby Blue',
      'XS',
    ));
  });

  testWidgets('a crest + back rib tank: real print files and variant id', (
    tester,
  ) async {
    final calls = <Map<String, dynamic>>[];
    final uploader = _Uploader();
    late StudioV2CartOutcome outcome;
    await tester.runAsync(() async {
      final catalog = await SignatureCatalog.load(rootBundle.loadString);
      final service = RenderService(createBundleAssetResolver());
      final tee = teesFor(
        catalog.packs,
        'za',
      ).firstWhere((t) => t.pack.id == 'torn_flag');
      final navy = ribGarments.firstWhere((g) => g.$2 == 'Navy');
      outcome = await StudioV2CartService(
        uploader: uploader,
        firestore: FakeFirebaseFirestore(),
        now: () => DateTime.utc(2026, 12, 8),
        createMerchCart: (payload) async {
          calls.add(payload);
          return {'checkoutUrl': 'https://x', 'merchConfigId': 'c'};
        },
      ).addToCart(
        request: buildSignatureTeeCartRequest(
          service: service,
          tee: tee,
          countryCode: 'ZA',
          garment: navy,
          layout: PrintLayoutPreset.crestAndBack.layout,
          kind: GarmentKind.rib,
        ),
        options: const StudioV2PurchaseOptions(size: 'XS'),
        uid: 'u',
        buyerCountry: 'AU',
        fulfilmentEnabled: true,
      );
      for (final e in uploader.uploaded.entries) {
        final img = await _decode(e.value);
        expect((img.width, img.height), (1050, 1200), reason: e.key);
        if (out != null) {
          File('$out/${e.key.split('/').first}.png').writeAsBytesSync(e.value);
        }
      }
    });
    expect(outcome, isA<StudioV2CartAdded>(), reason: '$outcome');
    expect(calls.single['variantId'], 'roavvy:rib:Navy:XS');
    expect(
      uploader.uploaded.keys.where((k) => k.contains('print_files')),
      hasLength(2),
    );
  });
}
