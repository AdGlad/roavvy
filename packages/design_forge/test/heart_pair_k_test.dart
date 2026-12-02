// M239: Shared Heart and Twin Hearts for any number of countries.
import 'dart:math' as math;

import 'package:design_forge/design_forge.dart';
import 'package:test/test.dart';

const _shared = HeartPair(
    heartScale: 0.8, seamCurve: 0.35, squeeze: 0.35, hatchWidth: 0.065);
const _twin =
    HeartPair(layout: HeartPair.twin, heartScale: 1.0, gap: -0.02, tilt: 7);

List<String> _first(int k) => SignatureList.sampleOrder.take(k).toList();

final _lists = [
  for (var k = 3; k <= 6; k++) _first(k),
  ['gr', 'it', 'es'],
  ['us', 'co', 'mx', 'br'],
  ['np', 'ch', 'jp', 'kr', 'ca'],
];

/// x of [seam] at height [y] (seams run top to bottom).
double _xAt(List<(double, double)> seam, double y) {
  for (var i = 0; i + 1 < seam.length; i++) {
    final (x1, y1) = seam[i];
    final (x2, y2) = seam[i + 1];
    if (y >= y1 && y <= y2) return x1 + (x2 - x1) * (y - y1) / (y2 - y1);
  }
  return y < seam.first.$2 ? seam.first.$1 : seam.last.$1;
}

/// [poly] turned [deg] (clockwise on screen) about [pivot].
List<(double, double)> _turn(
    List<(double, double)> poly, (double, double) pivot, double deg) {
  final r = deg * math.pi / 180, c = math.cos(r), s = math.sin(r);
  final (px, py) = pivot;
  return [
    for (final (x, y) in poly)
      ((x - px) * c - (y - py) * s + px, (x - px) * s + (y - py) * c + py)
  ];
}

void main() {
  group('Shared Heart, K slices', () {
    for (final codes in _lists.where((l) => l.length <= 5)) {
      final k = codes.length;
      test('${codes.join(',')}: in order, K−1 seams, equal areas', () {
        final l = HeartPairLayout.computeAll(_shared,
            width: 1000, height: 1000, codes: codes);
        expect([for (final s in l.slots) s.code], codes);
        expect([for (final s in l.slots) s.slot], List.generate(k, (i) => i));
        expect(l.seams, hasLength(k - 1));
        expect(l.seam, l.seams.first);
        // One heart, inside the canvas.
        final box = l.slots.first.heartBox;
        for (final s in l.slots) {
          expect(s.heartBox.toString(), box.toString());
          expect(s.rotationDeg, 0);
        }
        expect(box.left, greaterThan(0));
        expect(box.right, lessThan(1000));
        expect(box.top, greaterThan(0));
        expect(box.bottom, lessThan(1000));
        // Seams left to right, never crossing.
        for (var y = box.top; y <= box.bottom; y += box.height / 20) {
          for (var j = 0; j + 1 < l.seams.length; j++) {
            expect(_xAt(l.seams[j], y), lessThan(_xAt(l.seams[j + 1], y)));
          }
        }
        // Each slice holds a fair share of the heart's area (counted on a
        // grid), and the visible boxes run left to right without overlap.
        final heart = l.slots.first.heart;
        final counts = List.filled(k, 0);
        const n = 160;
        for (var i = 0; i < n; i++) {
          for (var j = 0; j < n; j++) {
            final x = box.left + box.width * (i + 0.5) / n;
            final y = box.top + box.height * (j + 0.5) / n;
            if (!FlagCrop.pointInPolygon(x, y, heart)) continue;
            var slice = 0;
            while (slice < k - 1 && x > _xAt(l.seams[slice], y)) {
              slice++;
            }
            counts[slice]++;
          }
        }
        final total = counts.reduce((a, b) => a + b);
        for (final c in counts) {
          expect(c / total, closeTo(1 / k, 0.02), reason: '$counts');
        }
        for (var i = 0; i + 1 < k; i++) {
          expect(l.slots[i].visibleBox.right,
              lessThanOrEqualTo(l.slots[i + 1].visibleBox.left + 1e-9));
        }
        // Regions: A left of the first seam, each later slot right of the
        // seam before it.
        expect(l.slots.first.region!.first.$1, -1000);
        for (var i = 1; i < k; i++) {
          expect(l.slots[i].region!.first, l.seams[i - 1].first);
        }
      });
    }

    test('no slice is a sliver: every slice spans a fair width', () {
      for (var k = 3; k <= HeartPairLayout.maxShared; k++) {
        final l = HeartPairLayout.computeAll(_shared,
            width: 1000, height: 1000, codes: _first(k));
        final hw = l.slots.first.heartBox.width;
        for (final s in l.slots) {
          expect(s.fitBox.width, greaterThan(hw / k * 0.6),
              reason: 'K=$k slot ${s.slot}');
          expect(s.fitBox.height, greaterThan(s.heartBox.height * 0.5));
        }
      }
    });

    test('emblems stay in view in every slice', () {
      for (final codes in _lists.where((l) => l.length <= 5)) {
        final l = HeartPairLayout.computeAll(_shared,
            width: 1000, height: 1000, codes: codes);
        for (final s in l.slots) {
          expect(s.crop().emblemVisible, greaterThanOrEqualTo(0.75),
              reason: '${codes.join(',')} ${s.code}');
        }
      }
    });
  });

  group('Twin Hearts, K hearts', () {
    for (final codes in _lists) {
      final k = codes.length;
      test('${codes.join(',')}: rows, alternating tilt, equal hearts', () {
        const w = 1250.0, h = 1000.0;
        final l = HeartPairLayout.computeAll(_twin,
            width: w, height: h, codes: codes);
        expect([for (final s in l.slots) s.code], codes);
        final rowCounts = k <= 3 ? [k] : [(k / 2).ceil(), k - (k / 2).ceil()];
        var i = 0;
        final pair = HeartPairLayout.compute(_twin,
            width: w, height: h, a: 'fr', b: 'it');
        for (final count in rowCounts) {
          for (var c = 0; c < count; c++, i++) {
            final s = l.slots[i];
            // Like the pair: −tilt, +tilt, … along each row.
            expect(s.rotationDeg, c.isEven ? -7 : 7);
            // All the same size, and not smaller than a third of the pair's.
            expect(
                s.heartBox.width, closeTo(l.slots.first.heartBox.width, 1e-6));
            expect(s.heartBox.width,
                greaterThan(pair.slots.first.heartBox.width / 3 * 0.9));
            // Same row, left to right.
            if (c > 0) {
              final prev = l.slots[i - 1];
              expect(s.pivot.$2, closeTo(prev.pivot.$2, 1e-6));
              expect(s.pivot.$1, greaterThan(prev.pivot.$1));
            }
          }
        }
        // The rows are centred, the second under the first.
        if (rowCounts.length == 2) {
          expect(l.slots[rowCounts[0]].pivot.$2,
              greaterThan(l.slots.first.pivot.$2));
        }
        // Every tilted heart (with room for its strokes) is on the canvas.
        for (final s in l.slots) {
          final pts = _turn(s.heart, s.pivot, s.rotationDeg);
          final m = s.heartBox.width * 0.05;
          for (final (x, y) in pts) {
            expect(x, inInclusiveRange(m, w - m));
            expect(y, inInclusiveRange(m, h - m));
          }
        }
        // Group centred on the canvas.
        final xs = [
          for (final s in l.slots) ..._turn(s.heart, s.pivot, s.rotationDeg)
        ];
        final minX = xs.map((p) => p.$1).reduce(math.min);
        final maxX = xs.map((p) => p.$1).reduce(math.max);
        expect((minX + maxX) / 2, closeTo(w / 2, 1));
      });
    }

    test('neighbours sit as close as the pair, non-neighbours apart', () {
      // Measured as the area two tilted hearts share (on a grid).
      double shared(HeartSlot a, HeartSlot b) {
        final pa = _turn(a.heart, a.pivot, a.rotationDeg);
        final pb = _turn(b.heart, b.pivot, b.rotationDeg);
        final x0 = math.min(a.heartBox.left, b.heartBox.left) - 50;
        final x1 = math.max(a.heartBox.right, b.heartBox.right) + 50;
        final y0 = math.min(a.heartBox.top, b.heartBox.top) - 50;
        final y1 = math.max(a.heartBox.bottom, b.heartBox.bottom) + 50;
        var both = 0, inA = 0;
        const n = 120;
        for (var i = 0; i < n; i++) {
          for (var j = 0; j < n; j++) {
            final x = x0 + (x1 - x0) * (i + 0.5) / n;
            final y = y0 + (y1 - y0) * (j + 0.5) / n;
            final ia = FlagCrop.pointInPolygon(x, y, pa);
            if (ia) inA++;
            if (ia && FlagCrop.pointInPolygon(x, y, pb)) both++;
          }
        }
        return both / inA;
      }

      final pair = HeartPairLayout.compute(_twin,
          width: 1250, height: 1000, a: 'fr', b: 'it');
      final pairShare = shared(pair.slots[0], pair.slots[1]);
      for (var k = 3; k <= HeartPairLayout.maxTwin; k++) {
        final l = HeartPairLayout.computeAll(_twin,
            width: 1250, height: 1000, codes: _first(k));
        for (var i = 0; i < k; i++) {
          for (var j = i + 1; j < k; j++) {
            final a = l.slots[i], b = l.slots[j];
            final rowNeighbours =
                (a.pivot.$2 - b.pivot.$2).abs() < 1e-6 && j == i + 1;
            final s = shared(a, b);
            if (rowNeighbours) {
              // The pair's slight overlap, give or take.
              expect(s, lessThanOrEqualTo(pairShare + 0.02),
                  reason: 'K=$k $i/$j');
            } else {
              expect(s, lessThan(0.02), reason: 'K=$k $i/$j');
            }
          }
        }
      }
    });
  });

  group('any count', () {
    test('two countries are exactly compute(a, b)', () {
      for (final p in [_shared, _twin, const HeartPair()]) {
        final a = HeartPairLayout.computeAll(p,
            width: 1000, height: 800, codes: const ['jp', 'kr']);
        final b = HeartPairLayout.compute(p,
            width: 1000, height: 800, a: 'jp', b: 'kr');
        expect([for (final s in a.slots) s.flagDest.toString()],
            [for (final s in b.slots) s.flagDest.toString()]);
        expect(a.seam, b.seam);
      }
    });

    test('ofRecipe lays out every flag', () {
      final r = DesignRecipe(
        seed: 1,
        content: RecipeContent(flags: [for (final c in _first(4)) FlagRef(c)]),
        composition: const Composition(
            family: DesignFamily.singleHero, orientation: Orientation.square),
        heartPair: _shared,
      );
      expect(HeartPairLayout.ofRecipe(r)!.slots, hasLength(4));
    });

    test('is deterministic', () {
      for (final p in [_shared, _twin]) {
        String dump() => HeartPairLayout.computeAll(p,
                width: 1250, height: 1000, codes: _first(5))
            .slots
            .map((s) => '${s.flagDest} ${s.heartBox} ${s.rotationDeg}')
            .join('|');
        expect(dump(), dump());
      }
    });
  });
}
