import 'package:design_forge/design_forge.dart';
import 'package:test/test.dart';

import 'support/legacy_split_pair_layout.dart';

/// The two shipped split packs' shapes (curtain_split / diagonal_split).
const _curtain = SplitPair(
  seamPosition: 0.5,
  seamSlant: 0.27,
  seamCurve: 0.6,
);
const _diagonal = SplitPair(
  seam: SplitSeam.diagonal,
  seamPosition: 0.5,
  seamSlant: 0.78,
  seamCurve: 0,
  seamFlip: true,
  seamGap: 0.035,
  blockAspect: 0.66,
  rotateFlags: true,
  edge: SplitEdge.brush,
  shadow: 0,
);

DesignRecipe _list(List<String> codes,
        {SplitPair split = _curtain, int seed = 7}) =>
    DesignRecipe(
      seed: seed,
      content: RecipeContent(flags: [for (final c in codes) FlagRef(c)]),
      composition: const Composition(
          family: DesignFamily.splitPair, orientation: Orientation.portrait),
      splitPair: split,
    );

const _pairs = [
  'id+mc', 'ro+td', 'nl+lu', 'ie+ci', 'fr+it', 'us+gb', 'co+ec', 'de+be', //
  'mx+pt', 'es+cr', 'py+dz', 'br+ar', 'sa+ae', 'np+ch', 'bt+np', 'co+us',
  'hu+us', 'mx+us', 'ca+us', 'gr+cy', 'au+nz', 'jm+cu', 'ly+cy', 'jp+kr',
  'pk+in', 've+pr', 'us+co', 'dz+py', 'gb-eng+pt', 'fi+se', 'za+gb', 'sc+mu',
];

/// Shoelace area of a polygon.
double _area(List<(double, double)> p) {
  var a = 0.0;
  for (var i = 0; i < p.length; i++) {
    final (x0, y0) = p[i];
    final (x1, y1) = p[(i + 1) % p.length];
    a += x0 * y1 - x1 * y0;
  }
  return a.abs() / 2;
}

List<List<String>> _lists(int k) => [
      SignatureList.sampleOrder.take(k).toList(),
      SignatureList.sampleOrder.skip(k).take(k).toList(),
      SignatureList.sampleOrder.skip(3 * k).take(k).toList(),
      if (k == 3) ['gr', 'it', 'es'],
      if (k == 4) ['us', 'co', 'mx', 'br'],
      if (k == 3) ['us', 'fr', 'au'],
      if (k == 5) ['np', 'ch', 'us', 'gb', 'jp'],
    ];

void main() {
  group('K = 2 is the two-country layout, exactly', () {
    for (final (name, split) in [
      ('curtain', _curtain),
      ('diagonal', _diagonal),
      ('default', const SplitPair()),
      ('straight', const SplitPair(seam: SplitSeam.straight)),
      ('flipped', const SplitPair(seamFlip: true, seamPosition: 0.53)),
    ]) {
      test(name, () {
        for (final pair in _pairs) {
          final codes = pair.split('+');
          for (final (w, h) in [(800.0, 1000.0), (1000.0, 750.0)]) {
            final r = _list(codes, split: split);
            final now = SplitPairLayout.of(r, w, h)!;
            final was = LegacySplitPairLayout.of(r, w, h)!;
            expect(now.seams, hasLength(1));
            expect(now.slant, was.slant, reason: pair);
            expect(now.params.toJson(), was.params.toJson(), reason: pair);
            expect([now.blockLeft, now.blockTop, now.blockWidth],
                [was.blockLeft, was.blockTop, was.blockWidth]);
            expect(now.seamPoints, was.seamPoints, reason: pair);
            for (var i = 0; i < 2; i++) {
              final a = now.flags[i], b = was.flags[i];
              expect([
                a.slot,
                a.code,
                a.left,
                a.top,
                a.width,
                a.height
              ], [
                b.slot,
                b.code,
                b.left,
                b.top,
                b.width,
                b.height
              ], reason: '$pair $i');
              expect([a.rotated, a.ccw], [b.rotated, b.ccw]);
              expect(a.region, b.region, reason: '$pair $i');
              expect(now.regionOf(i, gap: 0.02), was.regionOf(i, gap: 0.02));
              expect(now.regionOf(i, gaps: const [0.02]),
                  was.regionOf(i, gap: 0.02));
            }
            expect(now.renderSeam(0.9).seam, was.renderSeam(0.9).seam);
          }
        }
      });
    }
  });

  for (final (name, split, maxK) in [
    ('Curtain', _curtain, 6),
    ('Diagonal', _diagonal, 5),
  ]) {
    group('$name Split for K countries', () {
      for (var k = 3; k <= maxK; k++) {
        test('K = $k: K regions in order that tile the block fairly', () {
          for (final codes in _lists(k)) {
            final l = SplitPairLayout.of(
                _list(codes, split: split.copyWithGap(0)), 800, 1000)!;
            expect(l.flags, hasLength(k));
            expect(l.seams, hasLength(k - 1));
            expect([for (final f in l.flags) f.code], codes);
            expect(
                [for (final f in l.flags) f.slot], List.generate(k, (i) => i));
            // Seams never cross: left to right at every height.
            for (var j = 0; j <= 20; j++) {
              for (var i = 1; i < k - 1; i++) {
                expect(l.seamXAt(i, j / 20),
                    greaterThan(l.seamXAt(i - 1, j / 20)));
              }
            }
            // With no gap the regions tile the block.
            final block = l.blockWidth * l.blockHeight;
            var sum = 0.0;
            for (var i = 0; i < k; i++) {
              final a = _area(l.regionOf(i));
              sum += a;
              expect(a / block, greaterThan(0.7 / k),
                  reason: '$codes slot $i ${a / block}');
              expect(a / block, lessThan(1.4 / k),
                  reason: '$codes slot $i ${a / block}');
            }
            expect(sum / block, closeTo(1, 0.01), reason: '$codes');
          }
        });

        // Measured at M238: curtain >= 36%, diagonal >= 26% (a turned canton
        // in a narrow slanted band).
        test('K = $k: every slot keeps its focus in view', () {
          for (final codes in _lists(k)) {
            final l =
                SplitPairLayout.of(_list(codes, split: split), 800, 1000)!;
            for (final f in l.flags) {
              final focus = FlagFocus.of(f.code);
              final e = focus.emblem;
              if (e == null) continue;
              // A good part of the emblem box shows in the slot's region (a
              // narrow strip can't hold all of a wide emblem).
              final poly = f.flagPolygon;
              var inside = 0;
              for (var u = 0; u < 10; u++) {
                for (var v = 0; v < 10; v++) {
                  if (_inside(poly, (
                    e.left + (e.right - e.left) * (u + 0.5) / 10,
                    e.top + (e.bottom - e.top) * (v + 0.5) / 10,
                  ))) inside++;
                }
              }
              expect(inside, greaterThanOrEqualTo(25),
                  reason: '$codes ${f.code}: $inside% of the emblem');
            }
          }
        });

        test('K = $k: deterministic, seed-varied seams', () {
          final codes = SignatureList.sampleOrder.take(k).toList();
          final a = SplitPairLayout.of(_list(codes, split: split), 800, 1000)!;
          final b = SplitPairLayout.of(_list(codes, split: split), 800, 1000)!;
          expect(a.seamPointsOf(k - 2), b.seamPointsOf(k - 2));
          for (var i = 0; i < k; i++) {
            expect(a.flags[i].left, b.flags[i].left);
            expect(a.flags[i].width, b.flags[i].width);
          }
          if (split.seam == SplitSeam.curtain) {
            final c = SplitPairLayout.of(
                _list(codes, split: split, seed: 99), 800, 1000)!;
            expect(c.seamPointsOf(0), isNot(a.seamPointsOf(0)));
          }
        });
      }
    });
  }

  test('the curtain top goes to a canton flag at either end', () {
    final first = SplitPairLayout.of(_list(['us', 'fr', 'it']), 800, 1000)!;
    final last = SplitPairLayout.of(_list(['fr', 'it', 'us']), 800, 1000)!;
    expect(first.seamAt(0), greaterThan(first.seamAt(1)));
    expect(last.seamXAt(1, 0), lessThan(last.seamXAt(1, 1)));
  });
}

bool _inside(List<(double, double)> poly, (double, double) p) {
  var inside = false;
  for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    final (xi, yi) = poly[i];
    final (xj, yj) = poly[j];
    if ((yi > p.$2) != (yj > p.$2) &&
        p.$1 < (xj - xi) * (p.$2 - yi) / (yj - yi) + xi) {
      inside = !inside;
    }
  }
  return inside;
}

extension on SplitPair {
  SplitPair copyWithGap(double gap) => SplitPair.fromJson({
        ...toJson(),
        'seamGap': gap,
      });
}
