import 'dart:io';

import 'package:design_forge/design_forge.dart';
import 'package:test/test.dart';

// Flag Grid (M244): flags in equal cells, rows that wrap, last row centred.
void main() {
  const g = FlagGrid();
  List<String> codes(int n) => SignatureList.sampleOrder.take(n).toList();

  FlagGridLayout lay(int n, {FlagGrid grid = g}) =>
      FlagGridLayout.compute(grid, width: 750, height: 1000, codes: codes(n));

  test('one cell per country, in list order', () {
    final l = lay(9);
    expect([for (final c in l.cells) c.code], codes(9));
    expect(l.rows * l.columns, greaterThanOrEqualTo(9));
  });

  test('rows wrap and only the last row is short, centred', () {
    for (final n in [3, 5, 7, 13, 24, 37, 60]) {
      final l = lay(n);
      for (var r = 0; r < l.rows - 1; r++) {
        expect(l.cells.where((c) => c.row == r), hasLength(l.columns),
            reason: 'n=$n row $r is full');
      }
      final last = l.cells.where((c) => c.row == l.rows - 1).toList();
      final mid = (last.first.left + last.last.right) / 2;
      expect(mid, closeTo(375, 0.01), reason: 'n=$n last row centred');
    }
  });

  test('cells stay on the canvas and never overlap', () {
    for (final n in [2, 4, 11, 30, 60]) {
      final l = lay(n);
      for (final c in l.cells) {
        expect(c.left, greaterThanOrEqualTo(-1e-6));
        expect(c.top, greaterThanOrEqualTo(-1e-6));
        expect(c.right, lessThanOrEqualTo(750 + 1e-6));
        expect(c.bottom, lessThanOrEqualTo(1000 + 1e-6));
      }
      for (var i = 0; i < l.cells.length; i++) {
        for (var j = i + 1; j < l.cells.length; j++) {
          final a = l.cells[i], b = l.cells[j];
          final overlap = a.left < b.right - 1e-6 &&
              b.left < a.right - 1e-6 &&
              a.top < b.bottom - 1e-6 &&
              b.top < a.bottom - 1e-6;
          expect(overlap, isFalse, reason: 'n=$n cells $i and $j');
        }
      }
    }
  });

  test('cells keep the cell aspect', () {
    final c = lay(6).cells.first;
    expect(c.width / c.height, closeTo(4 / 3, 1e-9));
  });

  test('three flags make two-and-one, not a stacked list', () {
    expect(lay(3).columns, 2);
  });

  test('more countries means smaller flags, never more than maxColumns', () {
    var last = double.infinity;
    for (final n in [2, 6, 12, 24, 48]) {
      final l = lay(n);
      expect(l.columns, lessThanOrEqualTo(g.maxColumns));
      expect(l.cells.first.width, lessThanOrEqualTo(last + 1e-9));
      last = l.cells.first.width;
    }
    expect(lay(40, grid: g.copyWith(maxColumns: 3)).columns, 3);
  });

  test('tilt is seeded and bounded', () {
    final tilted = g.copyWith(tiltJitter: 4);
    final a = lay(10, grid: tilted), b = lay(10, grid: tilted);
    expect([for (final c in a.cells) c.rotationDeg],
        [for (final c in b.cells) c.rotationDeg]);
    expect(a.cells.every((c) => c.rotationDeg.abs() <= 4), isTrue);
    expect(a.cells.any((c) => c.rotationDeg != 0), isTrue);
    expect(lay(10).cells.every((c) => c.rotationDeg == 0), isTrue);
  });

  test('round-trips through JSON and rejects bad values', () {
    const custom = FlagGrid(
        maxColumns: 4,
        fill: 0.8,
        gap: 0.2,
        cellAspect: 1.5,
        contain: false,
        cornerRadius: 0.1,
        outline: 0,
        tiltJitter: 2);
    final back = FlagGrid.fromJson(custom.toJson());
    expect(back.toJson(), custom.toJson());
    expect(() => FlagGrid.fromJson({'maxColumns': 0}), throwsFormatException);
    expect(() => FlagGrid.fromJson({'fill': 2}), throwsFormatException);
    expect(() => FlagGrid.fromJson({'cellAspect': 9}), throwsFormatException);
  });

  test('a recipe without flagGrid keeps its id (no drift)', () {
    final r = DesignRecipe(
      seed: 3,
      content: const RecipeContent(flags: [FlagRef('fr')]),
      composition: const Composition(family: DesignFamily.singleHero),
    );
    expect(r.toJson().containsKey('flagGrid'), isFalse);
    expect(DesignRecipe.fromJson(r.toJson()).recipeId, r.recipeId);
  });

  group('the flag_grid pack', () {
    final pack = SignaturePackCodec.decode(
        File('../design_studio/assets/signature/flag_grid.pack.json')
            .readAsStringSync());

    test('is a many-country list pack from two countries', () {
      expect(pack.isList, isTrue);
      expect(pack.accepts(1), isFalse);
      expect(pack.accepts(2), isTrue);
      expect(pack.accepts(48), isTrue);
    });

    test('heroes match their locks', () {
      expect(pack.locks, isNotEmpty);
      expect(SignatureResolver.driftedLocks(pack), isEmpty);
    });

    test('resolves a grid for the countries given', () {
      final r = SignatureResolver.heroList(pack, ['fr', 'jp', 'us', 'br']);
      expect(r.flagGrid, isNotNull);
      expect(
          [for (final f in r.content.flags) f.code], ['fr', 'jp', 'us', 'br']);
      final l = FlagGridLayout.ofRecipe(r)!;
      expect(l.cells, hasLength(4));
    });
  });
}
