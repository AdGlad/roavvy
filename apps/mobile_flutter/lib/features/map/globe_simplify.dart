/// Outline simplification for drawing the globe (M258).
///
/// The country polygons are the full-resolution lookup geodata (~550k
/// vertices), far more detail than a phone globe can show: at globe sizes a
/// tenth of a degree is about a pixel. Drawing uses a simplified copy, made
/// once per polygon; country lookup keeps the full geometry.
library;

/// The drawing tolerance in degrees: ~0.08° ≈ 9 km, about a pixel even
/// zoomed in on the scan's arrivals.
const double kGlobeDrawToleranceDeg = 0.08;

/// [ring] (lat, lng) simplified with Douglas–Peucker at [tolerance] degrees
/// (iterative, so a 20k-vertex ring can't overflow the stack). Rings smaller
/// than the tolerance collapse to under three points: too small to draw.
List<(double, double)> simplifyRing(
  List<(double, double)> ring,
  double tolerance,
) {
  final n = ring.length;
  if (n <= 3) return ring;
  final keep = List<bool>.filled(n, false);
  keep[0] = true;
  keep[n - 1] = true;
  final tol2 = tolerance * tolerance;
  final stack = <(int, int)>[(0, n - 1)];
  while (stack.isNotEmpty) {
    final (a, b) = stack.removeLast();
    if (b <= a + 1) continue;
    final (ay, ax) = ring[a];
    final (by, bx) = ring[b];
    final dx = bx - ax, dy = by - ay;
    final len2 = dx * dx + dy * dy;
    var maxD = -1.0;
    var idx = -1;
    for (var i = a + 1; i < b; i++) {
      final (py, px) = ring[i];
      double d2;
      if (len2 == 0) {
        final ex = px - ax, ey = py - ay;
        d2 = ex * ex + ey * ey;
      } else {
        final t = ((px - ax) * dx + (py - ay) * dy) / len2;
        final cx = ax + t * dx, cy = ay + t * dy;
        final ex = px - cx, ey = py - cy;
        d2 = ex * ex + ey * ey;
      }
      if (d2 > maxD) {
        maxD = d2;
        idx = i;
      }
    }
    if (maxD > tol2) {
      keep[idx] = true;
      stack
        ..add((a, idx))
        ..add((idx, b));
    }
  }
  return [
    for (var i = 0; i < n; i++)
      if (keep[i]) ring[i],
  ];
}

/// [ring] simplified for drawing: [kGlobeDrawToleranceDeg], or — for a tiny
/// island that would simplify away — a tenth of it, or the ring itself. A
/// visited island never vanishes from the globe.
List<(double, double)> drawRing(List<(double, double)> ring) {
  final s = simplifyRing(ring, kGlobeDrawToleranceDeg);
  if (s.length >= 4) return s;
  final fine = simplifyRing(ring, kGlobeDrawToleranceDeg / 10);
  return fine.length >= 4 ? fine : ring;
}
