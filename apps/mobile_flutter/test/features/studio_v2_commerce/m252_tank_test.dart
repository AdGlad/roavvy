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
import 'package:mobile_flutter/features/studio_v2_commerce/studio_v2_cart_service.dart';

/// M252 — the women's racerback tank: the tee's design, the tank's back
/// file (10"×12"), its inside label, and its own variant id.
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

/// The ink's box, in inches at 150 dpi.
Future<ui.Rect?> _ink(ui.Image img) async {
  final px = (await img.toByteData())!.buffer.asUint8List();
  final f = ArtworkBounds.ofRgba(px, img.width, img.height);
  if (f == null) return null;
  return ui.Rect.fromLTRB(
    f.left * img.width / 150,
    f.top * img.height / 150,
    f.right * img.width / 150,
    f.bottom * img.height / 150,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final out = Platform.environment['M252_OUT'];

  test('the tank back spec is the 10"×12" file at the tank\'s own spots', () {
    final layout = PrintLayoutPreset.back.layout.withBrandMark(false);
    final spec =
        tshirtPrintSpec(
          PrintPlacement.backFull,
          zone: layout.back,
          layout: layout,
          kind: GarmentKind.tank,
        )!;
    expect(spec.canvasWidthPx, 1500);
    expect(spec.canvasHeightPx, 1800);
    // M267: Main fills the whole 10"×12" area.
    expect(spec.artworkArea, const ui.Rect.fromLTWH(0, 0, 1500, 1800));
    expect(spec.productKey, 'tank');
    // The front file is the tee's size; the crest sits at the tank's own
    // chest spot (M267): 3" at (7.6, 2.75), not the tee's 3.5" at (8.25, 3).
    final crest = PrintLayoutPreset.crest.layout;
    final tee =
        tshirtPrintSpec(
          PrintPlacement.frontLeftChest,
          zone: crest.front,
          layout: crest,
        )!;
    final tank =
        tshirtPrintSpec(
          PrintPlacement.frontLeftChest,
          zone: crest.front,
          layout: crest,
          kind: GarmentKind.tank,
        )!;
    expect(tank.canvasWidthPx, tee.canvasWidthPx);
    expect(tank.artworkArea, const ui.Rect.fromLTWH(1140, 412.5, 450, 450));
  });

  test('the tank price comes from the store, absent where it has none', () {
    final none = MerchPrices.fromJson({
      'tshirtPrice': {'amount': '29.99', 'currencyCode': 'AUD'},
    });
    expect(none.tankAvailable, isFalse);
    final some = MerchPrices.fromJson({
      'tshirtPrice': {'amount': '29.99', 'currencyCode': 'AUD'},
      'tankPrice': {'amount': '27.50', 'currencyCode': 'AUD'},
      'markFreePrice': {'amount': '5.00', 'currencyCode': 'AUD'},
    });
    expect(some.tankAvailable, isTrue);
    expect(some.teePrice(markFree: false, tank: true), contains('27.50'));
    expect(some.teePrice(markFree: true, tank: true), contains('32.50'));
  });

  testWidgets('a crest + back tank: real print files, variant, label', (
    tester,
  ) async {
    final calls = <Map<String, dynamic>>[];
    final uploader = _Uploader();
    late StudioV2CartOutcome outcome;
    late ui.Rect backInk;
    await tester.runAsync(() async {
      final catalog = await SignatureCatalog.load(rootBundle.loadString);
      final service = RenderService(createBundleAssetResolver());
      final tee = teesFor(
        catalog.packs,
        'za',
      ).firstWhere((t) => t.pack.id == 'torn_flag');
      final pink = tankGarments.firstWhere((g) => g.$2 == 'Hot Pink');
      final layout = PrintLayoutPreset.crestAndBack.layout;
      final request = buildSignatureTeeCartRequest(
        service: service,
        tee: tee,
        countryCode: 'ZA',
        garment: pink,
        layout: layout,
        kind: GarmentKind.tank,
      );
      outcome = await StudioV2CartService(
        uploader: uploader,
        firestore: FakeFirebaseFirestore(),
        now: () => DateTime.utc(2026, 12, 7),
        createMerchCart: (payload) async {
          calls.add(payload);
          return {
            'checkoutUrl': 'https://shop.example/checkout/1',
            'merchConfigId': 'cfg-1',
          };
        },
      ).addToCart(
        request: request,
        options: const StudioV2PurchaseOptions(size: 'XS'),
        uid: 'uid-alice',
        buyerCountry: 'AU',
        fulfilmentEnabled: true,
      );
      final back = uploader.uploaded.entries.firstWhere(
        (e) => e.key.startsWith('back_print_files/'),
      );
      final img = await _decode(back.value);
      expect(img.width, 1500);
      expect(img.height, 1800);
      backInk = (await _ink(img))!;
      if (out != null) {
        File('$out/tank_back.png').writeAsBytesSync(back.value);
        File('$out/tank_front.png').writeAsBytesSync(
          uploader.uploaded.entries
              .firstWhere((e) => e.key.startsWith('front_print_files/'))
              .value,
        );
      }
    });
    expect(outcome, isA<StudioV2CartAdded>(), reason: '$outcome');
    expect(calls.single['variantId'], 'roavvy:tank:Hot Pink:XS');
    // A printed back carries the mark: no label file.
    expect(calls.single.containsKey('labelOutsideStoragePath'), isFalse);
    // The art stays on the 10" × 12" file, centred across it.
    expect(backInk.left, greaterThanOrEqualTo(0.5 - 0.01));
    expect(backInk.right, lessThanOrEqualTo(9.5 + 0.01));
    expect(backInk.bottom, lessThanOrEqualTo(12 + 0.01));
  });

  testWidgets('a front-only tank prints its mark as the inside label', (
    tester,
  ) async {
    final calls = <Map<String, dynamic>>[];
    final uploader = _Uploader();
    await tester.runAsync(() async {
      final catalog = await SignatureCatalog.load(rootBundle.loadString);
      final service = RenderService(createBundleAssetResolver());
      final tee = teesFor(
        catalog.packs,
        'za',
      ).firstWhere((t) => t.pack.id == 'torn_flag');
      final request = buildSignatureTeeCartRequest(
        service: service,
        tee: tee,
        countryCode: 'ZA',
        garment: tankGarments.first,
        layout: PrintLayoutPreset.front.layout,
        kind: GarmentKind.tank,
      );
      await StudioV2CartService(
        uploader: uploader,
        firestore: FakeFirebaseFirestore(),
        now: () => DateTime.utc(2026, 12, 7),
        createMerchCart: (payload) async {
          calls.add(payload);
          return {'checkoutUrl': 'https://x', 'merchConfigId': 'c'};
        },
      ).addToCart(
        request: request,
        options: const StudioV2PurchaseOptions(size: 'M'),
        uid: 'u',
        buyerCountry: 'AU',
        fulfilmentEnabled: true,
      );
      final label = uploader.uploaded.entries.firstWhere(
        (e) => e.key.startsWith('label_files/'),
      );
      final img = await _decode(label.value);
      expect(img.width, 600); // 2" × 0.75" at 300 dpi
      expect(img.height, 225);
    });
    expect(calls.single['variantId'], 'roavvy:tank:Black:M');
    expect(calls.single['labelOutsideStoragePath'], startsWith('label_files/'));
  });

  test('a tee size the tank lacks, and a tank size the tee lacks', () async {
    expect(GarmentKind.tank.sizes, contains('XS'));
    expect(GarmentKind.tee.sizes, isNot(contains('XS')));
    expect(const StudioV2PurchaseOptions(size: 'XS').isValid, isTrue);
  });
}
