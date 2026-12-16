import 'dart:typed_data';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:design_forge/design_forge.dart';
import 'package:design_forge_render/design_forge_render.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// Visual regression goldens for APPROVED Signature Recipe packs (ADR-181 §6):
/// every locked country's hero, rendered through the full pipeline with the
/// real flag SVGs at a fixed 640×800 transparent artwork size. Draft packs
/// have no goldens; they are still being tuned.
///
/// The Lab's Approve flow runs, from this package:
///   flutter test --update-goldens test/signature_golden_test.dart
/// Review the PNGs under test/goldens/signature/ before committing.
///
/// Exact-pixel on the machine that produced them (macOS): the flag SVG raster
/// comes from the platform rasteriser.
final _flagDir =
    Directory('../../apps/mobile_flutter/assets/flags/svg').absolute.path;

final String _toolsDir = Directory('../../tools').absolute.path;

Future<String> _emblemSvg(String key) {
  final detail = key.endsWith('.detail');
  final slug = detail ? key.substring(0, key.length - 7) : key;
  final cc = slug.substring(0, 2).toUpperCase();
  final candidates = [
    '$_toolsDir/symbol_lineart/assets/svg/$cc/$slug${detail ? '.detail' : ''}.svg',
    if (!detail) '$_toolsDir/emblems/assets/$cc/$slug.svg',
  ];
  for (final c in candidates) {
    if (File(c).existsSync()) return File(c).readAsString();
  }
  throw StateError('no emblem art for $key');
}

final String _assetDir =
    Directory('../../apps/mobile_flutter/assets').absolute.path;
final _packDir = Directory('../design_studio/assets/signature').absolute;

void main() {
  // Anti-aliasing of thin outlines differs a few pixels between macOS and
  // the Linux CI; the design itself is guarded exactly by its recipe lock.
  final local = goldenFileComparator;
  if (local is LocalFileComparator) {
    goldenFileComparator = _TolerantComparator(
        Uri.parse('${local.basedir}signature_golden_test.dart'));
  }

  TestWidgetsFlutterBinding.ensureInitialized();

  final packs = [
    for (final f
        in _packDir.listSync().whereType<File>().toList()
          ..sort((a, b) => a.path.compareTo(b.path)))
      if (f.path.endsWith('.pack.json'))
        SignaturePackCodec.decode(f.readAsStringSync()),
  ];

  test('bundled packs are readable', () => expect(packs, isNotEmpty));

  for (final pack in packs.where((p) => p.isApproved)) {
    test('${pack.id}: approved pack has locks to guard', () {
      expect(pack.locks, isNotEmpty);
    });
    for (final cc in pack.locks.keys.toList()..sort()) {
      testWidgets('golden: ${pack.id}/$cc', (tester) async {
        final recipe = SignatureResolver.hero(pack, cc);
        expect(recipe.recipeId, pack.locks[cc],
            reason: 'Engine change altered an approved design');
        late ui.Image image;
        await tester.runAsync(() async {
          final renderer = CanvasRenderer(
              assets: SvgFlagResolver(
                  (c) => File('$_flagDir/$c.svg').readAsString(),
                  // Shape-clipped designs (Flag Map, M314) need the
                  // outlines, or the golden would lock a plain flag.
                  countryOutlineLookup: (c) =>
                      File('$_assetDir/country_paths/$c.json').readAsString(),
                  countryDetailLookup: (c) =>
                      File('$_assetDir/country_detail/$c.json').readAsString(),
                  // Flag Emblem (M314): line art, then the aligned emblem
                  // set; '<slug>.detail' is a line-art symbol's lines.
                  silhouetteLookup: _emblemSvg));
          image = (await renderer.render(
            recipe,
            const RenderTarget(
                width: 640,
                height: 800,
                quality: RenderQuality.print,
                paintBackground: false),
          ))
              .image;
        });
        await expectLater(
            image, matchesGoldenFile('goldens/signature/${pack.id}/$cc.png'));
      });
    }
  }
}

/// A [LocalFileComparator] that passes when at most 0.5% of pixels differ.
class _TolerantComparator extends LocalFileComparator {
  _TolerantComparator(super.testFile);

  static const double tolerance = 0.005;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(
        imageBytes, await getGoldenBytes(golden));
    if (result.passed || result.diffPercent <= tolerance) return true;
    throw FlutterError(await generateFailureOutput(result, golden, basedir));
  }
}
