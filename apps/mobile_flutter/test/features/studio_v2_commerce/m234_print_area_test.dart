// M234 — the printed art fills the tee's print area.
//
// Renders the real Iceland Torn Flag back print file (1800×2400 @150dpi)
// through the cart path, mark on and off, and measures the printed art's
// bounding box in inches. Prints the numbers (the milestone's before/after)
// and asserts the art reaches close to the print-area edges.
import 'dart:ui' as ui;

import 'package:design_studio/design_studio.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/studio_v2/host/bundle_asset_resolver.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/production_print_specs.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tees.dart';
import 'package:shared_models/shared_models.dart' show TripRecord;

/// The art's box in inches (150 dpi), ignoring rows above [fromInch] (where
/// the Roavvy mark is drawn).
Future<ui.Rect?> inkInches(ui.Image img, {double fromInch = 0}) async {
  final rgba = (await img.toByteData())!.buffer.asUint8List();
  const dpi = 150;
  final y0 = (fromInch * dpi).ceil();
  var minX = img.width, minY = img.height, maxX = -1, maxY = -1;
  for (var y = y0; y < img.height; y++) {
    for (var x = 0; x < img.width; x++) {
      if (rgba[(y * img.width + x) * 4 + 3] > ArtworkBounds.alphaThreshold) {
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
      }
    }
  }
  if (maxX < 0) return null;
  return ui.Rect.fromLTRB(
    minX / dpi,
    minY / dpi,
    (maxX + 1) / dpi,
    (maxY + 1) / dpi,
  );
}

String fmt(ui.Rect r) =>
    '${r.width.toStringAsFixed(2)}" × ${r.height.toStringAsFixed(2)}" '
    'at (${r.left.toStringAsFixed(2)}, ${r.top.toStringAsFixed(2)})';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Iceland Torn Flag: the printed art fills the back print area',
    (tester) async {
      final measured = <String, ui.Rect>{};
      await tester.runAsync(() async {
        final catalog = await SignatureCatalog.load(rootBundle.loadString);
        final service = RenderService(createBundleAssetResolver());
        final trip = TripRecord(
          id: 'is1',
          countryCode: 'IS',
          startedOn: DateTime(2018, 6, 2),
          endedOn: DateTime(2018, 6, 12),
          photoCount: 10,
          isManual: false,
        );
        final tee = teesFor(
          catalog.packs,
          'is',
          trip: trip,
        ).firstWhere((t) => t.pack.id == 'torn_flag');
        for (final markOn in [true, false]) {
          final layout = PrintLayout.standard.withBrandMark(markOn);
          final request = buildSignatureTeeCartRequest(
            service: service,
            tee: tee,
            countryCode: 'IS',
            garment: teeGarments.first,
            trips: [trip],
            layout: layout,
          );
          final files = await renderPrintFiles(
            request.session,
            layout: layout,
          );
          final back = files.single;
          expect(back.widthPx, 1800);
          expect(back.heightPx, 2400);
          final img =
              (await (await ui.instantiateImageCodec(back.bytes)).getNextFrame())
                  .image;
          // With the mark, measure below it (the mark ends at 1.0").
          final r = await inkInches(
            img,
            fromInch: markOn ? PrintLayout.markInches.bottom : 0,
          );
          img.dispose();
          measured[markOn ? 'mark on' : 'mark off'] = r!;
        }
      });
      for (final e in measured.entries) {
        // ignore: avoid_print
        print('M234 Iceland Torn Flag, ${e.key}: art ${fmt(e.value)}');
      }
      final on = measured['mark on']!, off = measured['mark off']!;
      // The art reaches the print area's limiting edges: within ~0.4" of the
      // full 12" width or of the available height (14.95" / 16").
      final onFills =
          on.width >= 11.5 || on.height >= 14.95 - 0.4;
      final offFills = off.width >= 11.5 || off.height >= 16 - 0.4;
      expect(onFills, isTrue, reason: 'mark on: ${fmt(on)}');
      expect(offFills, isTrue, reason: 'mark off: ${fmt(off)}');
      // Never above the mark's clearance, never outside the print file.
      expect(on.top, greaterThanOrEqualTo(PrintLayout.markClearInches - 1e-6));
      expect(off.right, lessThanOrEqualTo(12 + 1e-6));
      expect(off.bottom, lessThanOrEqualTo(16 + 1e-6));
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
