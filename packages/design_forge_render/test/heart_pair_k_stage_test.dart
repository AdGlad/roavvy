// M239: Shared Heart and Twin Hearts painted for 3..max countries.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:design_forge/design_forge.dart';
import 'package:design_forge_render/design_forge_render.dart';
import 'package:flutter_test/flutter_test.dart';

final _flagDir =
    Directory('../../apps/mobile_flutter/assets/flags/svg').absolute.path;

Future<Uint8List> _pixels(ui.Image img) async =>
    (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!
        .buffer
        .asUint8List();

DesignRecipe _recipe(HeartPair p, List<String> codes, Orientation o) =>
    DesignRecipe(
      seed: 4,
      content: RecipeContent(flags: [for (final c in codes) FlagRef(c)]),
      composition: Composition(
          family: DesignFamily.singleHero,
          orientation: o,
          sizeClass: SizeClass.large),
      heartPair: p,
    );

Future<RenderResult> _render(DesignRecipe r, int w, int h) => CanvasRenderer(
        assets: SvgFlagResolver((c) => File('$_flagDir/$c.svg').readAsString()))
    .render(r, RenderTarget(width: w, height: h));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final codes in [
    ['co', 'de', 'ch'],
    ['co', 'de', 'ua', 'ch', 'se'],
  ]) {
    testWidgets('shared heart, ${codes.length} slices: each in order',
        (tester) async {
      await tester.runAsync(() async {
        final r = _recipe(const HeartPair(scratches: 0, streaks: 0), codes,
            Orientation.square);
        final res = await _render(r, 400, 400);
        expect((await _render(r, 400, 400)).imageHash, res.imageHash);
        final px = await _pixels(res.image);
        final l = HeartPairLayout.ofRecipe(r, height: 400)!;
        expect(l.slots, hasLength(codes.length));
        // The middle of each slice is painted, and neighbouring slices
        // show different colours there.
        final colours = <int>[];
        for (final s in l.slots) {
          final v = s.visibleBox;
          final x = v.centreX.round(), y = (v.top + v.height * 0.3).round();
          final i = (y * 400 + x) * 4;
          expect(px[i + 3], 255, reason: '${s.code} at $x,$y');
          colours.add((px[i] << 16) | (px[i + 1] << 8) | px[i + 2]);
        }
        for (var i = 0; i + 1 < colours.length; i++) {
          expect(colours[i] == colours[i + 1], isFalse,
              reason: '${codes[i]} / ${codes[i + 1]}');
        }
        expect(px[(395 * 400 + 5) * 4 + 3], 0);
      });
    });
  }

  for (final codes in [
    ['fr', 'jp', 'us'],
    ['fr', 'jp', 'us', 'br', 'np', 'za'],
  ]) {
    testWidgets('twin hearts, ${codes.length} hearts: each painted',
        (tester) async {
      await tester.runAsync(() async {
        final r = _recipe(
            const HeartPair(layout: HeartPair.twin, scratches: 0, streaks: 0),
            codes,
            Orientation.landscape);
        final w = (canvasAspectOf(Orientation.landscape) * 400).round();
        final res = await _render(r, w, 400);
        expect((await _render(r, w, 400)).imageHash, res.imageHash);
        final px = await _pixels(res.image);
        final l = HeartPairLayout.ofRecipe(r, height: 400)!;
        expect(l.slots, hasLength(codes.length));
        for (final s in l.slots) {
          final (x, y) = s.pivot;
          expect(px[(y.round() * w + x.round()) * 4 + 3], 255, reason: s.code);
        }
        expect(px[3], 0);
      });
    });
  }
}
