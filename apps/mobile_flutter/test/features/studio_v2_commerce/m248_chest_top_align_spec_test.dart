import 'dart:ui' as ui;

import 'package:design_studio/design_studio.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/studio_v2/host/bundle_asset_resolver.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/production_print_specs.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tees.dart';

/// M248 — the Signature tee's chest print file hangs its design from the top
/// of the 3.5" chest box, as the preview shows it; nothing else moves.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the real Service Ribbons chest print starts 3" down the file', (
    tester,
  ) async {
    late ui.Rect ink;
    await tester.runAsync(() async {
      final catalog = await SignatureCatalog.load(rootBundle.loadString);
      final service = RenderService(createBundleAssetResolver());
      final tee = teesFor(
        catalog.packs,
        'us',
      ).firstWhere((t) => t.pack.id == 'service_ribbons');
      final layout = PrintLayoutPreset.crestAndBack.layout;
      final art = await ProductionRenderer(service.renderer).render(
        tee.recipe,
        tshirtPrintSpec(
          PrintPlacement.frontLeftChest,
          zone: layout.front,
          layout: layout,
        )!,
      );
      final img =
          (await (await ui.instantiateImageCodec(art.bytes)).getNextFrame())
              .image;
      final px = (await img.toByteData())!.buffer.asUint8List();
      final f = ArtworkBounds.ofRgba(px, img.width, img.height)!;
      ink = ui.Rect.fromLTRB(
        f.left * img.width,
        f.top * img.height,
        f.right * img.width,
        f.bottom * img.height,
      );
    });
    // Box: x 1237.5–1762.5, y 450–975 (150 dpi). The ribbon bar is wide and
    // short: it hangs from y≈450 instead of sitting in the box's middle.
    expect(ink.top, inInclusiveRange(449, 456));
    expect(ink.bottom, lessThan(975));
    expect(ink.center.dx, closeTo(1500, 4));
  });

  test('a chest crest print file hangs from the top of its box', () {
    final layout = PrintLayoutPreset.crestAndBack.layout;
    final front =
        tshirtPrintSpec(
          PrintPlacement.frontLeftChest,
          zone: layout.front,
          layout: layout,
        )!;
    expect(front.alignTop, isTrue);
    // Still the M167 box: 3" down, centred 10" across, 3.5" square @150 dpi.
    expect(front.artworkArea.top, 450);
    expect(front.artworkArea.center.dx, 1500);

    final back =
        tshirtPrintSpec(
          PrintPlacement.backFull,
          zone: layout.back,
          layout: layout,
        )!;
    expect(back.alignTop, isFalse);
  });

  test('a full front and the pre-layout Studio path stay centred', () {
    const full = PrintLayout(front: ZonePrint(PrintZone.fullFront));
    expect(
      tshirtPrintSpec(
        PrintPlacement.frontFull,
        zone: full.front,
        layout: full,
      )!.alignTop,
      isFalse,
    );
    expect(tshirtPrintSpec(PrintPlacement.frontLeftChest)!.alignTop, isFalse);
  });
}
