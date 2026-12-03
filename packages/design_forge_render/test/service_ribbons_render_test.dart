import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:design_forge/design_forge.dart';
import 'package:design_forge_render/design_forge_render.dart';
import 'package:flutter_test/flutter_test.dart';

// Service Ribbons (M245): every country a ribbon in its flag's colours, in
// a rack whose short row is on top. With RIBBON_PREVIEW_DIR set, also
// writes preview PNGs there.

final String _flagDir =
    Directory('../../apps/mobile_flutter/assets/flags/svg').absolute.path;

SvgFlagResolver _resolver() =>
    SvgFlagResolver((code) async => File('$_flagDir/$code.svg').readAsString());

SignatureRecipe _pack() => SignaturePackCodec.decode(
    File('../design_studio/assets/signature/service_ribbons.pack.json')
        .readAsStringSync());

Future<Uint8List> _rgba(ui.Image img) async =>
    (await img.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!
        .buffer
        .asUint8List();

Future<List<RibbonStripe>> _stripes(String code) async {
  final img = await _resolver().resolveFlag(code, width: 96, height: 72);
  return RibbonStripes.stripes(await _rgba(img));
}

int _rgb(int c) => c & 0xFFFFFF;
bool _near(int a, int b) {
  int ch(int c, int s) => (c >> s) & 0xFF;
  return (ch(a, 16) - ch(b, 16)).abs() < 40 &&
      (ch(a, 8) - ch(b, 8)).abs() < 40 &&
      (ch(a, 0) - ch(b, 0)).abs() < 40;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final pack = _pack();

  testWidgets('a ribbon is the flag\'s colours, symmetric', (tester) async {
    await tester.runAsync(() async {
      for (final code in ['fr', 'de', 'jp', 'us', 'br', 'np', 'ch']) {
        final s = await _stripes(code);
        expect(s, isNotEmpty, reason: code);
        final widths = [for (final x in s) x.width];
        expect(widths.fold<double>(0, (a, b) => a + b), closeTo(1, 1e-9));
        for (var i = 0; i < s.length; i++) {
          expect(_rgb(s[i].colour), _rgb(s[s.length - 1 - i].colour),
              reason: '$code is symmetric');
          expect(s[i].width, closeTo(s[s.length - 1 - i].width, 1e-9));
        }
      }
      // Germany: black, red and gold all appear.
      final de = [for (final x in await _stripes('de')) x.colour];
      for (final c in [0x000000, 0xDD0000, 0xFFCE00]) {
        expect(de.any((x) => _near(x, c)), isTrue, reason: 'de has $c');
      }
      // Japan: white centre, red flanks.
      final jp = await _stripes('jp');
      expect(_near(jp[jp.length ~/ 2].colour, 0xFFFFFF), isTrue);
      expect(jp.any((x) => _near(x.colour, 0xBC002D)), isTrue);
    });
  });

  for (final k in [2, 4, 7, 12]) {
    testWidgets('a rack of $k: short row on top, every ribbon inked',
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
      final layout = FlagGridLayout.compute(recipe.flagGrid!,
          width: w.toDouble(),
          height: h.toDouble(),
          codes: codes,
          seed: recipe.seed);
      final cols = layout.columns;
      expect(cols, k < 3 ? k : 3);
      final rows = [
        for (var r = 0; r < layout.rows; r++)
          layout.cells.where((c) => c.row == r).length,
      ];
      expect(rows.skip(1).every((n) => n == cols), isTrue,
          reason: 'only the top row is short: $rows');
      expect(layout.cells.first.code, codes.first);
      final scale = recipe.composition.sizeClass.scale;
      for (final c in layout.cells) {
        final sx = (w / 2 + (c.centreX - w / 2) * scale).round();
        final sy = (h / 2 + (c.centreY - h / 2) * scale).round();
        expect(px[(sy * w + sx) * 4 + 3], greaterThan(200),
            reason: 'ribbon ${c.index} (${c.code})');
      }
    });
  }

  final out = Platform.environment['RIBBON_PREVIEW_DIR'];
  testWidgets('previews', skip: out == null, (tester) async {
    await tester.runAsync(() async {
      final renderer = CanvasRenderer(assets: _resolver());
      for (final k in [2, 3, 5, 8, 12, 20, 36]) {
        final codes = SignatureList.sampleOrder.take(k).toList();
        final recipe = SignatureResolver.heroList(pack, codes);
        for (final (name, colour) in [
          ('white', const ui.Color(0xFFFFFFFF)),
          ('black', const ui.Color(0xFF111111)),
        ]) {
          final r = await renderer.render(recipe,
              RenderTarget(width: 600, height: 800, background: colour));
          final png = await r.image.toByteData(format: ui.ImageByteFormat.png);
          File('$out/ribbons_${k.toString().padLeft(2, '0')}_$name.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
        }
      }
      for (var v = 0; v < 3; v++) {
        final recipe = SignatureResolver.variationList(
            pack, SignatureList.sampleOrder.take(8).toList(), v);
        final r = await renderer.render(
            recipe,
            const RenderTarget(
                width: 600, height: 800, background: ui.Color(0xFF223344)));
        final png = await r.image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/ribbons_var$v.png')
            .writeAsBytesSync(png!.buffer.asUint8List());
      }
    });
  });
}
