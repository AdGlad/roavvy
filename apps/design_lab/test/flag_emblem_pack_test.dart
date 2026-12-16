import 'dart:io';

import 'package:design_forge/design_forge.dart';
import 'package:design_forge_render/design_forge_render.dart';
import 'package:design_lab/flag_source.dart';
import 'package:flutter_test/flutter_test.dart';

SignatureRecipe _pack(String id) => SignaturePackCodec.decode(
  File(
    '../../packages/design_studio/assets/signature/$id.pack.json',
  ).readAsStringSync(),
);

/// M314: the Flag Emblem and Flag Map packs load, resolve per country and
/// render. With OUT set, writes each pilot country's hero.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('both packs decode as single-country designs', () {
    for (final id in ['flag_emblem', 'flag_map']) {
      expect(_pack(id).countries, 1);
    }
    // Owner approved Flag Map on 2026-12-16; Flag Emblem is in review.
    expect(_pack('flag_map').status, SignatureStatus.approved);
    expect(_pack('flag_emblem').status, SignatureStatus.draft);
  });

  test('every country with a symbol has a Flag Emblem symbol', () {
    final p = _pack('flag_emblem');
    expect(p.overrides.length, greaterThanOrEqualTo(214));
    for (final o in p.overrides.values) {
      expect(o.params['clip.code'], isA<String>());
    }
  });

  test('Flag Emblem picks each pilot country\'s line-art symbol', () {
    final p = _pack('flag_emblem');
    final us = SignatureResolver.hero(p, 'us');
    expect(us.clip!.code, 'us_bald_eagle_line');
    expect(us.clip!.shapeId, ClipShape.animalSilhouette.id);
    expect(us.clip!.detailInk, 'black');
    expect(
      SignatureResolver.hero(p, 'gb').clip!.code,
      'gb_buckingham_palace_line',
    );
    final m = SignatureResolver.hero(_pack('flag_map'), 'fr');
    expect(m.clip!.code, 'fr');
    expect(m.clip!.shapeId, ClipShape.countryOutline.id);
  });

  testWidgets('heroes render', (tester) async {
    final source = FlagSource.locate()!;
    final renderer = CanvasRenderer(assets: source.resolver());
    final out = Platform.environment['OUT'];
    const countries = [
      'us',
      'fr',
      'gb',
      'au',
      'jp',
      'it',
      'in',
      'nz',
      'ca',
      'eg',
    ];
    // Flag Map only: tall countries with emblem flags (no symbol yet).
    const mapOnly = ['bz', 'cl', 'pt'];
    await tester.runAsync(() async {
      for (final id in ['flag_emblem', 'flag_map']) {
        final p = _pack(id);
        for (final cc in [...countries, if (id == 'flag_map') ...mapOnly]) {
          final r = await renderer.render(
            SignatureResolver.hero(p, cc),
            RenderTarget.preview(size: 500),
          );
          expect(r.pngBytes.length, greaterThan(2000), reason: '$id $cc');
          if (out != null) {
            File('$out/${id}_$cc.png').writeAsBytesSync(r.pngBytes);
          }
        }
      }
    });
  });

  testWidgets('every emblem option renders (OUT: option sheets)', (
    tester,
  ) async {
    final source = FlagSource.locate()!;
    final renderer = CanvasRenderer(assets: source.resolver());
    final pack = _pack('flag_emblem');
    final out = Platform.environment['OUT'];
    await tester.runAsync(() async {
      for (final cc in ['gb', 'us', 'au', 'fr', 'sc']) {
        final slugs = source.symbolsFor(cc);
        expect(slugs.length, greaterThan(1), reason: cc);
        for (final slug in slugs) {
          final recipe = SignatureResolver.hero(pack, cc);
          final clip = recipe.clip!.copyWith(code: slug);
          final r = await renderer.render(
            recipe.copyWith(clip: clip),
            RenderTarget.preview(size: 300),
          );
          expect(r.pngBytes.length, greaterThan(1500), reason: '$cc $slug');
          if (out != null) {
            File('$out/option_${cc}_$slug.png').writeAsBytesSync(r.pngBytes);
          }
        }
      }
    });
  });
}
