import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

/// M264: every linked passport stamp was cleaned to one standard. A new or
/// edited stamp must meet it too: sharp enough to print, metadata that matches
/// the picture, and a trip date that sits on clear space.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'every linked stamp is print quality with room for the date',
    (tester) async {
      await tester.runAsync(() async {
        const meta = 'assets/mobile_meta';
        final manifest =
            jsonDecode(File('$meta/stamp_manifest.json').readAsStringSync())
                as Map;
        final problems = <String>[];
        for (final base in manifest.values.toSet()) {
          final json =
              jsonDecode(File('$meta/$base.json').readAsStringSync()) as Map;
          final bytes =
              File('assets/mobile_png/${json['png_asset']}').readAsBytesSync();
          final codec = await ui.instantiateImageCodec(bytes);
          final image = (await codec.getNextFrame()).image;
          final w = image.width, h = image.height;
          final size = json['image'] as Map;
          if (size['width'] != w || size['height'] != h) {
            problems.add('$base: metadata size does not match the picture');
          }
          if (w < 600) problems.add('$base: only $w px wide');

          final px = (await image.toByteData())!;
          final date = json['date'] as Map;
          final fs = (date['font_size'] as num).toDouble();
          final cx = (date['x'] as num).toDouble();
          final cy = (date['y'] as num).toDouble();
          // The box "23 SEP 26" fills in Arial Bold, slightly inset.
          final halfW = fs * 2.3, halfH = fs * 0.33;
          var ink = 0, total = 0;
          for (var y = (cy - halfH).ceil(); y < cy + halfH; y++) {
            for (var x = (cx - halfW).ceil(); x < cx + halfW; x++) {
              total++;
              if (x < 0 || y < 0 || x >= w || y >= h) {
                ink++;
              } else if (px.getUint8((y * w + x) * 4 + 3) > 100) {
                ink++;
              }
            }
          }
          if (ink / total > 0.02) {
            problems.add(
              '$base: ink covers ${(100 * ink / total).round()}% of '
              'the date space',
            );
          }
          image.dispose();
        }
        expect(problems, isEmpty);
      });
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
