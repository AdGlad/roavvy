import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:design_forge/design_forge.dart';
import 'package:design_forge_render/design_forge_render.dart';
import 'package:flutter_test/flutter_test.dart';

// Curtain / Diagonal Split for K countries (M238): render smoke tests at
// K = 3 and each pack's maximum. With M238_PREVIEW_DIR set, also writes
// preview PNGs (K = 2..max, on white and black) there.

final String _flagDir =
    Directory('../../apps/mobile_flutter/assets/flags/svg').absolute.path;

SvgFlagResolver _resolver() =>
    SvgFlagResolver((code) async => File('$_flagDir/$code.svg').readAsString());

SignatureRecipe _pack(String id) => SignaturePackCodec.decode(
    File('../design_studio/assets/signature/$id.pack.json').readAsStringSync());

Future<Uint8List> _rgba(ui.Image img) async =>
    (await img.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!
        .buffer
        .asUint8List();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final id in ['curtain_split', 'diagonal_split']) {
    final pack = _pack(id);
    final perRow = SplitPairRows.singleRowUpTo(SignatureResolver.heroList(
            pack, SignatureList.sampleOrder.take(2).toList())
        .splitPair!);
    for (final k in {3, perRow, pack.maxCountries}) {
      testWidgets('$id renders $k countries, deterministically',
          (tester) async {
        final codes = SignatureList.sampleOrder.take(k).toList();
        final recipe = SignatureResolver.heroList(pack, codes);
        const w = 300, h = 400;
        late RenderResult a, b;
        late Uint8List px;
        await tester.runAsync(() async {
          final renderer = CanvasRenderer(assets: _resolver());
          const target = RenderTarget(width: w, height: h);
          a = await renderer.render(recipe, target);
          b = await renderer.render(recipe, target);
          px = await _rgba(a.image);
        });
        expect(a.imageHash, b.imageHash);
        if (k > perRow) {
          // Wrapped into rows: every row has ink across its middle.
          final rows =
              SplitPairRows.of(recipe, w.toDouble(), h.toDouble()).length;
          expect(rows, greaterThan(1));
          var inkedRows = 0;
          for (var y = 0; y < h; y += 4) {
            var ink = 0;
            for (var x = 0; x < w; x += 4) {
              if (px[(y * w + x) * 4 + 3] > 128) ink++;
            }
            if (ink > w / 4 / 3) inkedRows++;
          }
          expect(inkedRows, greaterThan(h / 4 / 2),
              reason: '$id: rows fill at least half the height');
          return;
        }
        final layout = SplitPairLayout.of(recipe, w.toDouble(), h.toDouble())!;
        expect(layout.flags, hasLength(k));
        // Ink across the block, in every region's band of columns.
        final scale = recipe.composition.sizeClass.scale;
        for (var i = 0; i < k; i++) {
          final xs = [for (final (x, _) in layout.regionOf(i)) x];
          final cx = (xs.reduce((p, q) => p < q ? p : q) +
                  xs.reduce((p, q) => p > q ? p : q)) /
              2;
          var inked = 0;
          for (var y = layout.blockTop + 20;
              y < layout.blockTop + layout.blockHeight - 20;
              y += 6) {
            final sx = (w / 2 + (cx - w / 2) * scale).round().clamp(0, w - 1);
            final sy = (h / 2 + (y - h / 2) * scale).round().clamp(0, h - 1);
            if (px[(sy * w + sx) * 4 + 3] > 128) inked++;
          }
          expect(inked, greaterThan(5), reason: '$id slot $i');
        }
      });
    }
  }

  final out = Platform.environment['M238_PREVIEW_DIR'];
  testWidgets('previews', skip: out == null, (tester) async {
    await tester.runAsync(() async {
      final renderer = CanvasRenderer(assets: _resolver());
      for (final id in ['curtain_split', 'diagonal_split']) {
        final pack = _pack(id);
        final lists = [
          for (var k = 2; k <= pack.maxCountries; k++)
            SignatureList.sampleOrder.take(k).toList(),
          ['gr', 'it', 'es'],
          ['us', 'co', 'mx', 'br'],
          ['us', 'gb', 'au', 'nz', 'ca'].take(pack.maxCountries).toList(),
          ['de', 'ch', 'np', 'in', 'jp', 'kr'].take(pack.maxCountries).toList(),
        ];
        for (final codes in lists) {
          final recipe = SignatureResolver.heroList(pack, codes);
          for (final (name, colour) in [
            ('white', const ui.Color(0xFFFFFFFF)),
            ('black', const ui.Color(0xFF111111)),
          ]) {
            final r = await renderer.render(recipe,
                RenderTarget(width: 600, height: 800, background: colour));
            final png =
                await r.image.toByteData(format: ui.ImageByteFormat.png);
            File('$out/${id}_${codes.length}_${codes.join('-')}_$name.png')
                .writeAsBytesSync(png!.buffer.asUint8List());
          }
        }
      }
    });
  });
}
