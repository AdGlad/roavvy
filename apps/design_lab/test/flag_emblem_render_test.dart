import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:design_forge/design_forge.dart';
import 'package:design_forge_render/design_forge_render.dart';
import 'package:design_lab/flag_source.dart';
import 'package:flutter_test/flutter_test.dart';

/// M312/M313 (ADR-194): the flag clipped to a line-art symbol (or a country
/// outline) with the detail layer drawn over it. With OUT set, writes
/// samples to eyeball.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  DesignRecipe emblem(
    String flag,
    ClipShape shape,
    String code, {
    String? ink = 'black',
    String? fit = Clip.fitStretch,
  }) => DesignRecipe(
    seed: 1,
    content: RecipeContent(flags: [FlagRef(flag)]),
    composition: const Composition(family: DesignFamily.singleHero),
    clip: Clip.shape(shape, code: code, detailInk: ink, flagFit: fit),
  );

  Future<Uint8List> rgba(ui.Image i) async => (await i.toByteData(
    format: ui.ImageByteFormat.rawStraightRgba,
  ))!.buffer.asUint8List();

  testWidgets('a line-art symbol draws its interior lines over the flag', (
    tester,
  ) async {
    final source = FlagSource.locate()!;
    expect(source.lineArtSlugsFor('us'), contains('us_bald_eagle_line'));
    final renderer = CanvasRenderer(assets: source.resolver());
    const target = RenderTarget(
      width: 400,
      height: 400,
      paintBackground: false,
    );
    late RenderResult withLines, plain;
    late Uint8List a, b;
    await tester.runAsync(() async {
      withLines = await renderer.render(
        emblem('us', ClipShape.animalSilhouette, 'us_bald_eagle_line'),
        target,
      );
      plain = await renderer.render(
        emblem(
          'us',
          ClipShape.animalSilhouette,
          'us_bald_eagle_line',
          ink: null,
        ),
        target,
      );
      a = await rgba(withLines.image);
      b = await rgba(plain.image);
    });
    expect(withLines.imageHash, isNot(plain.imageHash));
    // Detail pixels are near-black, and there are plenty of them.
    var dark = 0, shape = 0;
    for (var i = 0; i < a.length; i += 4) {
      if (b[i + 3] > 128) shape++;
      if (a[i + 3] > 200 && a[i] < 40 && a[i + 1] < 40 && a[i + 2] < 40) dark++;
    }
    expect(shape, greaterThan(400 * 400 * 0.05));
    expect(dark, greaterThan(shape * 0.01));
  });

  testWidgets('samples', skip: Platform.environment['OUT'] == null, (
    tester,
  ) async {
    final out = Platform.environment['OUT']!;
    final source = FlagSource.locate()!;
    final renderer = CanvasRenderer(assets: source.resolver());
    final target = RenderTarget.preview(
      size: 600,
      background: const ui.Color(0xFFFFFFFF),
    );
    await tester.runAsync(() async {
      for (final (flag, shape, code) in [
        ('us', ClipShape.animalSilhouette, 'us_bald_eagle_line'),
        ('fr', ClipShape.landmarkSilhouette, 'fr_eiffel_tower_line'),
        ('gb', ClipShape.landmarkSilhouette, 'gb_buckingham_palace_line'),
        ('gb', ClipShape.landmarkSilhouette, 'gb_telephone_box_line'),
        ('au', ClipShape.animalSilhouette, 'au_kangaroo_line'),
        ('jp', ClipShape.landmarkSilhouette, 'jp_mount_fuji_line'),
        ('it', ClipShape.landmarkSilhouette, 'it_colosseum_line'),
        ('nz', ClipShape.animalSilhouette, 'nz_kiwi_line'),
        ('us', ClipShape.countryOutline, 'us'),
        ('au', ClipShape.countryOutline, 'au'),
        ('fr', ClipShape.countryOutline, 'fr'),
        ('gb', ClipShape.countryOutline, 'gb'),
      ]) {
        final r = await renderer.render(emblem(flag, shape, code), target);
        File('$out/emblem_${code}_$flag.png').writeAsBytesSync(r.pngBytes);
      }
    });
  });
}
