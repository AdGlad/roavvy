import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:design_forge/design_forge.dart';
import 'package:design_forge_render/design_forge_render.dart';
import 'package:flutter_test/flutter_test.dart';

// Flag Grid (M244): every flag inked in its cell, deterministic, at a few
// counts. With FLAG_GRID_PREVIEW_DIR set, also writes preview PNGs there
// (on white and black).

final String _flagDir =
    Directory('../../apps/mobile_flutter/assets/flags/svg').absolute.path;

SvgFlagResolver _resolver() =>
    SvgFlagResolver((code) async => File('$_flagDir/$code.svg').readAsString());

SignatureRecipe _pack() => SignaturePackCodec.decode(
    File('../design_studio/assets/signature/flag_grid.pack.json')
        .readAsStringSync());

Future<Uint8List> _rgba(ui.Image img) async =>
    (await img.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!
        .buffer
        .asUint8List();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final pack = _pack();

  for (final k in [2, 5, 13, 40]) {
    testWidgets('flag grid renders $k countries, every flag inked',
        (tester) async {
      final codes = SignatureList.sampleOrder.take(k).toList();
      final recipe = SignatureResolver.heroList(pack, codes);
      const w = 300, h = 400;
      late RenderResult a, b;
      late Uint8List px;
      await tester.runAsync(() async {
        final renderer = CanvasRenderer(assets: _resolver());
        const target =
            RenderTarget(width: w, height: h, paintBackground: false);
        a = await renderer.render(recipe, target);
        b = await renderer.render(recipe, target);
        px = await _rgba(a.image);
      });
      expect(a.imageHash, b.imageHash);

      // The layout at render size, mapped through the size-class scale.
      final layout = FlagGridLayout.compute(recipe.flagGrid!,
          width: w.toDouble(),
          height: h.toDouble(),
          codes: codes,
          seed: recipe.seed);
      expect(layout.cells, hasLength(k));
      final scale = recipe.composition.sizeClass.scale;
      for (final c in layout.cells) {
        final sx = (w / 2 + (c.centreX - w / 2) * scale).round();
        final sy = (h / 2 + (c.centreY - h / 2) * scale).round();
        // Nepal's pennant leaves part of its cell clear; its centre is
        // still mostly inked.
        expect(
            px[(sy * w + sx) * 4 + 3], greaterThan(c.code == 'np' ? 100 : 200),
            reason: 'flag ${c.index} (${c.code}) is drawn');
      }
      // Between rows there is a gap (nothing inked) when there are rows.
      if (layout.rows > 1) {
        final c0 = layout.cells.first;
        final gapY =
            c0.bottom + (layout.cells[layout.columns].top - c0.bottom) / 2;
        final sx = (w / 2 + (c0.centreX - w / 2) * scale).round();
        final sy = (h / 2 + (gapY - h / 2) * scale).round();
        expect(px[(sy * w + sx) * 4 + 3], lessThan(40));
      }
    });
  }

  final out = Platform.environment['FLAG_GRID_PREVIEW_DIR'];
  testWidgets('previews', skip: out == null, (tester) async {
    await tester.runAsync(() async {
      final renderer = CanvasRenderer(assets: _resolver());
      final lists = [
        for (final k in [2, 3, 4, 5, 7, 9, 12, 17, 24, 36, 48])
          SignatureList.sampleOrder.take(k).toList(),
      ];
      for (final codes in lists) {
        final recipe = SignatureResolver.heroList(pack, codes);
        for (final (name, colour) in [
          ('white', const ui.Color(0xFFFFFFFF)),
          ('black', const ui.Color(0xFF111111)),
        ]) {
          final r = await renderer.render(recipe,
              RenderTarget(width: 600, height: 800, background: colour));
          final png = await r.image.toByteData(format: ui.ImageByteFormat.png);
          File('$out/flag_grid_${codes.length.toString().padLeft(2, '0')}_$name.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
        }
      }
      // A few variations at 9 countries.
      final nine = SignatureList.sampleOrder.take(9).toList();
      for (var v = 0; v < 4; v++) {
        final recipe = SignatureResolver.variationList(pack, nine, v);
        final r = await renderer.render(
            recipe,
            const RenderTarget(
                width: 600, height: 800, background: ui.Color(0xFFFFFFFF)));
        final png = await r.image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/flag_grid_var$v.png')
            .writeAsBytesSync(png!.buffer.asUint8List());
      }
    });
  });
}
