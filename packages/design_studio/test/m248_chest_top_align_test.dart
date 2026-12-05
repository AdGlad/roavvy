import 'dart:ui' as ui;

import 'package:design_studio/design_studio.dart';
import 'package:design_studio/garment_mockup.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// M248 — a chest crest hangs from the top of its 3.5" box (about 3" below
/// the neckline), in the print file and the preview alike, so a wide, short
/// design (a ribbon bar) no longer drops to the middle of the box.
Future<ui.Image> _solid(int w, int h, Color c) async {
  final r = ui.PictureRecorder();
  ui.Canvas(r).drawRect(
    Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    Paint()..color = c,
  );
  final p = r.endRecording();
  final img = await p.toImage(w, h);
  p.dispose();
  return img;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('which zones hang from the top', () {
    test('the chest zones only', () {
      expect(
        [
          for (final z in PrintZone.values)
            if (z.alignsTop) z
        ],
        [PrintZone.leftChest, PrintZone.rightChest],
      );
    });

    test('a layout answers per side', () {
      final l = PrintLayoutPreset.crestAndBack.layout;
      expect(l.alignsTop(PrintSide.front), isTrue);
      expect(l.alignsTop(PrintSide.back), isFalse);
      const blankFront = PrintLayout(back: ZonePrint(PrintZone.fullBack));
      expect(blankFront.alignsTop(PrintSide.front), isFalse);
    });
  });

  group('ProductionRenderer.fitInside', () {
    const box = Rect.fromLTWH(1237.5, 450, 525, 525); // left chest @150 dpi

    test('a wide design hangs from the top when asked', () {
      final r = ProductionRenderer.fitInside(box, 3.5, alignTop: true);
      expect(r.top, box.top);
      expect(r.width, box.width);
      expect(r.height, closeTo(150, 0.001));
      expect(r.center.dx, box.center.dx);
    });

    test('centred by default (every other zone, unchanged)', () {
      final r = ProductionRenderer.fitInside(box, 3.5);
      expect(r.top, closeTo(450 + (525 - 150) / 2, 0.001));
    });

    test('a tall design fills the height either way', () {
      final a = ProductionRenderer.fitInside(box, 0.5, alignTop: true);
      final b = ProductionRenderer.fitInside(box, 0.5);
      expect(a, b);
    });
  });

  group('the preview hangs it from the same edge', () {
    test('the spec carries the flag through a tint', () {
      final s = StudioGarments.specFor(
        garmentColour: '#0E0E0E',
        front: true,
        printArea: PrintZone.leftChest.mockupRect,
        alignTop: true,
      );
      expect(s.artworkAlignTop, isTrue);
      expect(s.withTint(Colors.red).artworkAlignTop, isTrue);
      expect(
        StudioGarments.specFor(garmentColour: null, front: true)
            .artworkAlignTop,
        isFalse,
      );
    });

    for (final alignTop in [true, false]) {
      test('painter: a wide design ${alignTop ? 'at the top' : 'centred'}',
          () async {
        const size = Size(200, 200);
        final garment = await _solid(200, 200, Colors.white);
        final art = await _solid(80, 20, const Color(0xFFFF0000));
        final painter = GarmentMockupPainter(
          spec: GarmentMockupSpec(
            assetPath: 'unused',
            printAreaNorm: const Rect.fromLTWH(0.25, 0.25, 0.5, 0.5),
            artworkAlignTop: alignTop,
          ),
          controller: MockupTransformController(),
          garmentImage: garment,
          artworkImage: art,
          artworkBlendMode: BlendMode.srcOver,
          showGuide: false,
        );
        final rec = ui.PictureRecorder();
        painter.paint(ui.Canvas(rec), size);
        final img = await rec.endRecording().toImage(200, 200);
        final px = (await img.toByteData())!.buffer.asUint8List();
        bool red(int x, int y) {
          final i = (y * 200 + x) * 4;
          return px[i] > 200 && px[i + 1] < 60;
        }

        // Print area 50..150; the art is 100x25 inside it.
        expect(red(100, 52), alignTop, reason: 'top band');
        expect(red(100, 100), !alignTop, reason: 'middle');
      });
    }
  });
}
