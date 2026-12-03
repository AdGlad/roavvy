import 'dart:io';
import 'dart:typed_data';

import 'package:design_forge/design_forge.dart';
import 'package:test/test.dart';

// Service Ribbons (M245): ribbon stripes from flag pixels, and the rack
// layout (fixed width, short row on top).

/// A w×h RGBA flag of vertical bands [colours] with relative [widths].
Uint8List _bands(List<int> colours, List<int> widths, {int h = 10}) {
  final w = widths.reduce((a, b) => a + b);
  final px = Uint8List(w * h * 4);
  for (var y = 0; y < h; y++) {
    var x = 0;
    for (var i = 0; i < colours.length; i++) {
      for (var k = 0; k < widths[i]; k++, x++) {
        final o = (y * w + x) * 4;
        px[o] = (colours[i] >> 16) & 0xFF;
        px[o + 1] = (colours[i] >> 8) & 0xFF;
        px[o + 2] = colours[i] & 0xFF;
        px[o + 3] = 255;
      }
    }
  }
  return px;
}

void main() {
  group('RibbonStripes', () {
    test('biggest colour in the centre, others flank it symmetrically', () {
      // 60% green, 30% white, 10% red.
      final s = RibbonStripes.stripes(
          _bands([0x009900, 0xFFFFFF, 0xCC0000], [60, 30, 10]));
      expect([for (final x in s) x.colour & 0xFFFFFF],
          [0xCC0000, 0xFFFFFF, 0x009900, 0xFFFFFF, 0xCC0000]);
      expect(s.fold<double>(0, (a, x) => a + x.width), closeTo(1, 1e-9));
      expect(s[2].width, greaterThan(s[1].width));
    });

    test('anti-aliased shades merge; tiny details are dropped', () {
      final s = RibbonStripes.colours(
          _bands([0x0000AA, 0x0000B4, 0xFFFFFF, 0xFFFF00], [50, 10, 38, 2]));
      expect(s, hasLength(2), reason: 'two blues are one; 2% yellow dropped');
      expect(s.first.share, closeTo(0.6, 1e-9));
    });

    test('see-through pixels do not count', () {
      final px = _bands([0xFF0000, 0x0000FF], [50, 50]);
      for (var i = 0; i < px.length; i += 4) {
        if (px[i] == 0xFF) px[i + 3] = 0; // the red band is a cut-out
      }
      final s = RibbonStripes.colours(px);
      expect(s, hasLength(1));
      expect(s.single.colour & 0xFFFFFF, 0x0000FF);
      expect(s.single.share, 1);
    });

    test('a single-colour flag is one stripe; no pixels, no stripes', () {
      expect(RibbonStripes.stripes(_bands([0x00AA00], [10])), hasLength(1));
      expect(RibbonStripes.stripes(Uint8List(0)), isEmpty);
    });
  });

  group('rack layout', () {
    const rack = FlagGrid(
      maxColumns: 3,
      cellAspect: 3.6,
      gap: 0.025,
      fixedColumns: true,
      shortRowFirst: true,
      cellStyle: FlagGrid.ribbonCells,
    );
    List<String> codes(int n) => SignatureList.sampleOrder.take(n).toList();
    FlagGridLayout lay(int n, {FlagGrid g = rack}) =>
        FlagGridLayout.compute(g, width: 750, height: 1000, codes: codes(n));

    test('always three across; the short row is on top, centred', () {
      for (final n in [4, 5, 7, 8, 13, 40]) {
        final l = lay(n);
        expect(l.columns, 3);
        final rows = [
          for (var r = 0; r < l.rows; r++)
            l.cells.where((c) => c.row == r).toList(),
        ];
        expect(rows.first.length, n % 3 == 0 ? 3 : n % 3);
        for (final r in rows.skip(1)) {
          expect(r, hasLength(3));
        }
        final top = rows.first;
        expect((top.first.left + top.last.right) / 2, closeTo(375, 1e-6));
        // Order is kept: the first country is top-left.
        expect(l.cells.first.code, codes(n).first);
        expect(l.cells.first.row, 0);
      }
    });

    test('fewer countries than columns: one row of them', () {
      expect(lay(2).columns, 2);
      expect(lay(2).rows, 1);
    });

    test('ribbons keep their long shape', () {
      final c = lay(6).cells.first;
      expect(c.width / c.height, closeTo(3.6, 1e-9));
    });

    test('without shortRowFirst the short row is last, as before', () {
      final l = lay(7, g: rack.copyWith(shortRowFirst: false));
      expect(l.cells.where((c) => c.row == l.rows - 1), hasLength(1));
    });
  });

  test('ribbon fields round-trip; unknown cellStyle is refused', () {
    const g = FlagGrid(
        cellStyle: FlagGrid.ribbonCells,
        fixedColumns: true,
        shortRowFirst: true,
        bevel: 0.5,
        weave: 0.4,
        cellAspect: 3.6);
    expect(FlagGrid.fromJson(g.toJson()).toJson(), g.toJson());
    expect(
        () => FlagGrid.fromJson({'cellStyle': 'medal'}), throwsFormatException);
    expect(() => FlagGrid.fromJson({'bevel': 2}), throwsFormatException);
  });

  group('the service_ribbons pack', () {
    final pack = SignaturePackCodec.decode(
        File('../design_studio/assets/signature/service_ribbons.pack.json')
            .readAsStringSync());

    test('is a ribbon rack for two or more countries, on the left chest', () {
      expect(pack.accepts(2), isTrue);
      expect(pack.accepts(60), isTrue);
      expect(pack.layout['front'], {'zone': 'leftChest', 'scale': 1});
      final r = SignatureResolver.heroList(pack, ['fr', 'jp', 'us', 'br']);
      expect(r.flagGrid!.isRibbon, isTrue);
      expect(r.flagGrid!.shortRowFirst, isTrue);
    });

    test('heroes match their locks', () {
      expect(SignatureResolver.driftedLocks(pack), isEmpty);
    });
  });
}
