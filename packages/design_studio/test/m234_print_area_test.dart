// M234 — maximise the tee print area: the 3:4 canvas, the ink trim shared by
// print and preview, and the outside-label file.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:design_forge/design_forge.dart';
import 'package:design_studio/design_studio.dart';
import 'package:flutter_test/flutter_test.dart';

Future<ui.Image> square(int w, int h, ui.Rect ink) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(ink, ui.Paint()..color = const ui.Color(0xFF1E88E5));
  final pic = recorder.endRecording();
  final img = await pic.toImage(w, h);
  pic.dispose();
  return img;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('3:4 canvas (Printful 12" × 16")', () {
    test('portrait is 3:4, landscape 4:3, one convention everywhere', () {
      expect(canvasAspectOf(Orientation.portrait), 0.75);
      expect(canvasAspectOf(Orientation.landscape), closeTo(4 / 3, 1e-12));
      expect(canvasAspectOf(Orientation.square), 1.0);
      expect(PrintZone.printFileInches.width / PrintZone.printFileInches.height,
          canvasAspectOf(Orientation.portrait));
      expect(RenderService.dimsFor(Orientation.portrait, 1000), (750, 1000));
      expect(RenderService.dimsFor(Orientation.landscape, 1000), (1000, 750));
    });

    test('a full-size portrait design fills the whole 12" × 16" area', () {
      const area = ui.Rect.fromLTWH(0, 0, 1800, 2400);
      expect(ProductionRenderer.fitInside(area, kPortraitCanvasAspect), area);
    });
  });

  group('ArtworkBounds', () {
    test('finds the ink, ignoring faint alpha', () {
      const w = 10, h = 20;
      final rgba = Uint8List(w * h * 4);
      void ink(int x, int y, int a) => rgba[(y * w + x) * 4 + 3] = a;
      ink(2, 3, 255);
      ink(7, 15, 200);
      ink(9, 19, ArtworkBounds.alphaThreshold); // too faint to count
      final r = ArtworkBounds.ofRgba(rgba, w, h)!;
      expect(r, const ui.Rect.fromLTRB(0.2, 0.15, 0.8, 0.8));
      expect(ArtworkBounds.ofRgba(Uint8List(w * h * 4), w, h), isNull);
    });

    test('padding keeps a small margin and never leaves the canvas', () {
      final p = ArtworkBounds.padded(const ui.Rect.fromLTRB(0.2, 0.3, 0.7, 0.9));
      expect(p.left, closeTo(0.2 - ArtworkBounds.pad, 1e-12));
      expect(p.bottom, closeTo(0.9 + ArtworkBounds.pad, 1e-12));
      expect(ArtworkBounds.padded(const ui.Rect.fromLTRB(0, 0, 1, 1)),
          const ui.Rect.fromLTRB(0, 0, 1, 1));
      expect(ArtworkBounds.pad, lessThanOrEqualTo(0.006));
    });

    test('trim crops to the ink (+pad) and keeps every inked pixel', () async {
      final img = await square(200, 400, const ui.Rect.fromLTWH(50, 100, 100, 200));
      final t = await ArtworkBounds.trim(img);
      // 100×200 of ink plus 0.5% of the canvas on each side.
      expect(t.width, inInclusiveRange(100, 104));
      expect(t.height, inInclusiveRange(200, 206));
      final bounds = await ArtworkBounds.ofImage(t);
      expect(bounds!.left, greaterThan(0));
      expect(bounds.top, greaterThan(0));
      expect(bounds.right, lessThan(1));
      expect(bounds.bottom, lessThan(1));
      // An image that is all ink is returned as it is.
      final full = await square(50, 50, const ui.Rect.fromLTWH(0, 0, 50, 50));
      expect(identical(await ArtworkBounds.trim(full), full), isTrue);
    });
  });

  group('the Roavvy mark as Printful label_outside', () {
    test('a 450×450 transparent file with the mark near the top', () async {
      final png = await BrandMarkLabel.render(
        shirt: const ui.Color(0xFF0E0E0E),
        sizeInches: PrintLayout.labelFileInches,
        markInches: PrintLayout.labelMarkInches,
      );
      final img =
          (await (await ui.instantiateImageCodec(png)).getNextFrame()).image;
      expect(img.width, 450);
      expect(img.height, 450);
      final ink = (await ArtworkBounds.ofImage(img))!;
      // Inside the mark's box, and in the label's top part.
      expect(ink.top, greaterThanOrEqualTo(PrintLayout.labelMarkInches.top / 3 - 0.01));
      expect(ink.bottom, lessThanOrEqualTo(PrintLayout.labelMarkInches.bottom / 3 + 0.01));
      expect(ink.center.dx, closeTo(0.5, 0.05));
      // Light ink on a dark shirt.
      final rgba = (await img.toByteData())!.buffer.asUint8List();
      var lightest = 0;
      for (var i = 0; i < rgba.length; i += 4) {
        if (rgba[i + 3] > 200 && rgba[i] > lightest) lightest = rgba[i];
      }
      expect(lightest, greaterThan(200));
    });
  });
}
