import 'dart:math' as math;

import '../geo/flag_focus.dart';
import '../recipe/design_recipe.dart';
import '../recipe/heart_pair.dart';
import '../recipe/split_pair.dart' show canvasAspectOf;
import 'pair_geometry.dart';

/// An axis-aligned rectangle in canvas pixels.
class HeartRect {
  const HeartRect(this.left, this.top, this.width, this.height);

  final double left;
  final double top;
  final double width;
  final double height;

  double get right => left + width;
  double get bottom => top + height;
  double get centreX => left + width / 2;
  double get centreY => top + height / 2;

  HeartRect inflate(double d) =>
      HeartRect(left - d, top - d, width + 2 * d, height + 2 * d);

  @override
  String toString() => 'HeartRect($left, $top, $width, $height)';
}

/// One flag's part of a [HeartPair] design, in canvas pixels of the
/// design's own frame (before [rotationDeg] about [pivot]).
class HeartSlot {
  const HeartSlot({
    required this.slot,
    required this.code,
    required this.heart,
    required this.heartBox,
    required this.pivot,
    required this.rotationDeg,
    required this.region,
    required this.fitBox,
    required this.visibleBox,
    required this.flagDest,
  });

  /// The country's index in the list (0 = A, the left / top one).
  final int slot;
  final String code;

  /// The heart outline this flag is painted into (closed polygon).
  final List<(double, double)> heart;
  final HeartRect heartBox;

  /// Rotation centre and angle (degrees, clockwise on screen).
  final (double, double) pivot;
  final double rotationDeg;

  /// Shared heart: where this flag is painted (closed polygon, generously
  /// past the heart); null = the whole heart. Slots are painted in order and
  /// each later one over the last, so slot 0's region is the left of the
  /// first seam and every later slot's is the right of the seam before it
  /// (its own right edge is the next slot's seam).
  final List<(double, double)>? region;

  /// The part of the heart the flag is fitted to.
  final HeartRect fitBox;

  /// The part of the heart certainly showing this flag (for QA; the seam's
  /// far side is excluded).
  final HeartRect visibleBox;

  /// Where the whole flag image is drawn (its edges are extended past this
  /// box, so spilled brush strokes still carry the flag's colours).
  final HeartRect flagDest;

  /// What this slot shows of its flag, in the flag's own normalised space.
  FlagCrop crop() {
    double fx(double x) => (x - flagDest.left) / flagDest.width;
    double fy(double y) => (y - flagDest.top) / flagDest.height;
    final l = fx(visibleBox.left).clamp(0.0, 1.0);
    final r = fx(visibleBox.right).clamp(0.0, 1.0);
    final t = fy(visibleBox.top).clamp(0.0, 1.0);
    final b = fy(visibleBox.bottom).clamp(0.0, 1.0);
    return FlagCrop(
      slot: slot,
      code: code,
      visible: FlagBox(l, t, math.max(0, r - l), math.max(0, b - t)),
      polygon: [for (final (x, y) in heart) (fx(x), fy(y))],
    );
  }
}

/// The geometry of a [HeartPair] design (ADR-185, M210/M211): pure Dart, so
/// the renderer and pair QA ([PairGeometry.of]) agree exactly.
class HeartPairLayout {
  const HeartPairLayout({
    required this.width,
    required this.height,
    required this.slots,
    required this.seam,
    required this.gap,
    this.seams = const [],
  });

  /// Every bundled flag is drawn 4:3 (flag-icons `viewBox="0 0 640 480"`).
  static const double flagAspect = 4 / 3;

  final double width;
  final double height;
  final List<HeartSlot> slots;

  /// Where A meets B (the first seam), top to bottom, canvas pixels.
  final List<(double, double)> seam;

  /// Every seam, left to right (K countries: K−1 seams). Empty = just
  /// [seam] (see [allSeams]).
  final List<List<(double, double)>> seams;

  /// [seams], or [seam] alone for a layout that did not list them.
  List<List<(double, double)>> get allSeams => seams.isEmpty ? [seam] : seams;

  /// Width of the empty channel between A and B (0 for a shared heart).
  final double gap;

  /// The layout of [p] on a [width]×[height] canvas for countries [a], [b].
  static HeartPairLayout compute(
    HeartPair p, {
    required double width,
    required double height,
    required String a,
    required String b,
  }) =>
      p.isTwin
          ? _twin(p, width, height, a, b)
          : _shared(p, width, height, a, b);

  /// The most countries each layout draws (M239): a shared heart cut into
  /// [maxShared] slices, or [maxTwin] hearts.
  static const int maxShared = 5;
  static const int maxTwin = 6;

  /// The layout of [p] for any number of countries [codes] (M239), in order
  /// (the first is left / top). Two countries is exactly [compute]; more
  /// cut the shared heart into K slices of equal area, or set K twin hearts
  /// in one row (up to 3) or two (centred short row). One country fills
  /// the whole shared heart (or one twin heart).
  static HeartPairLayout computeAll(
    HeartPair p, {
    required double width,
    required double height,
    required List<String> codes,
  }) {
    if (codes.isEmpty) {
      throw ArgumentError.value(codes, 'codes', 'needs at least one country');
    }
    if (codes.length == 2) {
      return compute(p, width: width, height: height, a: codes[0], b: codes[1]);
    }
    return p.isTwin
        ? _twinK(p, width, height, codes)
        : _sharedK(p, width, height, codes);
  }

  static HeartPairLayout _shared(
      HeartPair p, double w, double h, String a, String b) {
    final size = p.heartScale.clamp(0.1, 1.0) * math.min(w, h);
    final hw = size, hh = size / heartAspect;
    final box = HeartRect((w - hw) / 2, (h - hh) / 2, hw, hh);
    final heart = heartPolygon(box);

    // The seam: a gently bowed, slightly leaning vertical line.
    final seam = <(double, double)>[];
    const n = 24;
    final over = hh * 0.15;
    for (var i = 0; i <= n; i++) {
      final t = -0.15 + 1.3 * i / n;
      final x = box.left +
          hw * p.seamPosition.clamp(0.3, 0.7) +
          p.seamCurve.clamp(-1.0, 1.0) * hw * 0.035 * math.sin(math.pi * t) +
          p.seamLean.clamp(-1.0, 1.0) * hw * 0.04 * (2 * t - 1);
      seam.add((x, box.top + hh * t));
    }
    final xs = [
      for (final (x, y) in seam)
        if (y >= box.top && y <= box.bottom) x
    ];
    final minX = xs.reduce(math.min), maxX = xs.reduce(math.max);
    final top = box.top - over, bottom = box.bottom + over;

    HeartSlot slot(int i, String code) {
      final left = i == 0;
      final fit = left
          ? HeartRect(box.left, box.top, maxX - box.left, hh)
          : HeartRect(minX, box.top, box.right - minX, hh);
      final visible = left
          ? HeartRect(box.left, box.top, minX - box.left, hh)
          : HeartRect(maxX, box.top, box.right - maxX, hh);
      final region = left
          ? [(-w, top), ...seam, (-w, bottom)]
          : [...seam, (2 * w, bottom), (2 * w, top)];
      return HeartSlot(
        slot: i,
        code: code,
        heart: heart,
        heartBox: box,
        pivot: (box.centreX, box.centreY),
        rotationDeg: 0,
        region: region,
        fitBox: fit,
        visibleBox: visible,
        flagDest: fitInHeart(fit, visible, heart, code, p.squeeze,
            (box.left + hw * (left ? 0.28 : 0.72), box.top + hh * 0.42)),
      );
    }

    return HeartPairLayout(
      width: w,
      height: h,
      slots: [slot(0, a), slot(1, b)],
      seam: seam,
      gap: 0,
    );
  }

  static HeartPairLayout _twin(
      HeartPair p, double w, double h, String a, String b) {
    final tilt = p.tilt.clamp(-30.0, 30.0);
    final rad = tilt.abs() * math.pi / 180;
    final cos = math.cos(rad), sin = math.sin(rad);
    // A negative gap overlaps the hearts a little (B is painted over A).
    var gapPx = p.gap.clamp(-0.1, 0.3) * w;
    var hw = (p.heartScale.clamp(0.1, 1.0) * w - gapPx) / 2;
    var hh = hw / heartAspect;
    // Tilted hearts swing their tips inward: keep them apart.
    double lean() => hh / 2 * sin;
    // Fit the pair, tilted and with room for the brush strokes that spill
    // past the outline, inside the canvas (so the print edge is never hit).
    final margin = 0.075; // of the heart's width
    final outer =
        gapPx / 2 + lean() + hw / 2 + hw / 2 * cos + hh / 2 * sin + hw * margin;
    final tall = hh / 2 * cos + hw / 2 * sin + hw * margin;
    final s =
        math.min(1.0, math.min(w / 2 * 0.99 / outer, h / 2 * 0.97 / tall));
    hw *= s;
    hh *= s;
    gapPx *= s;
    final half = gapPx / 2 + lean() + hw / 2;

    HeartSlot slot(int i, String code) {
      final cx = w / 2 + (i == 0 ? -half : half);
      final box = HeartRect(cx - hw / 2, (h - hh) / 2, hw, hh);
      final heart = heartPolygon(box);
      return HeartSlot(
        slot: i,
        code: code,
        heart: heart,
        heartBox: box,
        pivot: (box.centreX, box.centreY),
        // A turns anticlockwise, B clockwise: the tops lean apart and the
        // tips point in toward each other (as in the reference).
        rotationDeg: i == 0 ? -tilt : tilt,
        region: null,
        fitBox: box,
        visibleBox: box,
        flagDest: fitInHeart(box, box, heart, code, p.squeeze,
            (box.centreX, box.top + hh * 0.42)),
      );
    }

    return HeartPairLayout(
      width: w,
      height: h,
      slots: [slot(0, a), slot(1, b)],
      seam: [(w / 2, 0), (w / 2, h)],
      gap: gapPx,
    );
  }

  // ---- K countries (M239) ----

  /// One shared heart cut into K slices by K−1 seams, each shaped like the
  /// two-country seam (bow [HeartPair.seamCurve], lean [HeartPair.seamLean])
  /// and placed so every slice holds the same share of the heart's area
  /// (the heart narrows to its tip, so the middle slices are narrower than
  /// equal widths would make them).
  static HeartPairLayout _sharedK(
      HeartPair p, double w, double h, List<String> codes) {
    final k = codes.length;
    final size = p.heartScale.clamp(0.1, 1.0) * math.min(w, h);
    final hw = size, hh = size / heartAspect;
    final box = HeartRect((w - hw) / 2, (h - hh) / 2, hw, hh);
    final heart = heartPolygon(box);
    final over = hh * 0.15;
    final top = box.top - over, bottom = box.bottom + over;
    final curve = p.seamCurve.clamp(-1.0, 1.0);
    final lean = p.seamLean.clamp(-1.0, 1.0);

    // The seam through base x0, as a function of y (as in _shared).
    double seamX(double x0, double y) {
      final t = (y - box.top) / hh;
      return x0 +
          curve * hw * 0.035 * math.sin(math.pi * t) +
          lean * hw * 0.04 * (2 * t - 1);
    }

    // The heart's horizontal spans, row by row.
    const rows = 400;
    final dy = hh / rows;
    final spans = [
      for (var r = 0; r < rows; r++) _spans(heart, box.top + (r + 0.5) * dy),
    ];
    double areaLeftOf(double x0) {
      var a = 0.0;
      for (var r = 0; r < rows; r++) {
        final sx = seamX(x0, box.top + (r + 0.5) * dy);
        for (final (l, rr) in spans[r]) {
          if (sx > l) a += math.min(sx, rr) - l;
        }
      }
      return a * dy;
    }

    final total = areaLeftOf(box.right + hw);
    // Shifts every seam a little, as seamPosition moves the single seam.
    final shift = (p.seamPosition.clamp(0.3, 0.7) - 0.5) * hw / (k - 1);
    final bases = <double>[];
    for (var j = 1; j < k; j++) {
      final target = total * j / k;
      var lo = box.left - hw * 0.2, hi = box.right + hw * 0.2;
      for (var it = 0; it < 48; it++) {
        final mid = (lo + hi) / 2;
        if (areaLeftOf(mid) < target) {
          lo = mid;
        } else {
          hi = mid;
        }
      }
      bases.add((lo + hi) / 2 + shift);
    }

    const n = 24;
    final seams = [
      for (final x0 in bases)
        [
          for (var i = 0; i <= n; i++)
            () {
              final y = box.top + hh * (-0.15 + 1.3 * i / n);
              return (seamX(x0, y), y);
            }(),
        ],
    ];
    double minXOf(List<(double, double)> s) => [
          for (final (x, y) in s)
            if (y >= box.top && y <= box.bottom) x
        ].reduce(math.min);
    double maxXOf(List<(double, double)> s) => [
          for (final (x, y) in s)
            if (y >= box.top && y <= box.bottom) x
        ].reduce(math.max);

    HeartSlot slot(int i) {
      final leftSeam = i == 0 ? null : seams[i - 1];
      final rightSeam = i == k - 1 ? null : seams[i];
      // The slice, row by row: its extent and centroid.
      var minX = double.infinity, maxX = -double.infinity;
      var minY = double.infinity, maxY = -double.infinity;
      var area = 0.0, cx = 0.0, cy = 0.0;
      for (var r = 0; r < rows; r++) {
        final y = box.top + (r + 0.5) * dy;
        final lo = i == 0 ? -double.infinity : seamX(bases[i - 1], y);
        final hi = i == k - 1 ? double.infinity : seamX(bases[i], y);
        for (final (l, rr) in spans[r]) {
          final a = math.max(l, lo), b = math.min(rr, hi);
          if (b <= a) continue;
          minX = math.min(minX, a);
          maxX = math.max(maxX, b);
          minY = math.min(minY, y - dy / 2);
          maxY = math.max(maxY, y + dy / 2);
          area += b - a;
          cx += (b - a) * (a + b) / 2;
          cy += (b - a) * y;
        }
      }
      final fitL = leftSeam == null ? box.left : minXOf(leftSeam);
      final fitR = rightSeam == null ? box.right : maxXOf(rightSeam);
      final visL = leftSeam == null ? box.left : maxXOf(leftSeam);
      final visR = rightSeam == null ? box.right : minXOf(rightSeam);
      final fit = HeartRect(math.max(fitL, box.left), minY,
          math.min(fitR, box.right) - math.max(fitL, box.left), maxY - minY);
      final visible =
          HeartRect(visL, minY, math.max(0.0, visR - visL), maxY - minY);
      final region = leftSeam == null
          ? [(-w, top), ...rightSeam!, (-w, bottom)]
          : [...leftSeam, (2 * w, bottom), (2 * w, top)];
      return HeartSlot(
        slot: i,
        code: codes[i],
        heart: heart,
        heartBox: box,
        pivot: (box.centreX, box.centreY),
        rotationDeg: 0,
        region: k == 1 ? null : region,
        fitBox: fit,
        visibleBox: visible,
        flagDest: fitInHeart(fit, visible, heart, codes[i], p.squeeze,
            area > 0 ? (cx / area, cy / area) : (fit.centreX, fit.centreY),
            base: fitSlice(fit, codes[i])),
      );
    }

    return HeartPairLayout(
      width: w,
      height: h,
      slots: [for (var i = 0; i < k; i++) slot(i)],
      seam: seams.isEmpty
          ? [(box.centreX, top), (box.centreX, bottom)]
          : seams.first,
      seams: seams,
      gap: 0,
    );
  }

  /// K twin hearts, all the same size: one row of up to 3, else two rows
  /// (the second, shorter one centred), tilted alternately along each row
  /// (−tilt, +tilt, …) like the pair. Neighbours sit exactly as close as the
  /// two-country pair's hearts do (the same overlap or gap, measured on the
  /// tilted outlines), the rows as close as that too, and the whole group
  /// is as large as the canvas allows.
  static HeartPairLayout _twinK(
      HeartPair p, double w, double h, List<String> codes) {
    final k = codes.length;
    final tilt = p.tilt.clamp(-30.0, 30.0);
    final cols = k <= 3 ? k : (k / 2).ceil();
    final rowCounts = k <= 3 ? [k] : [cols, k - cols];

    // Work at unit heart width, then scale to the canvas.
    const hw = 1.0;
    final hh = hw / heartAspect;
    final unitBox = HeartRect(-hw / 2, -hh / 2, hw, hh);
    final unitHeart = heartPolygon(unitBox);
    List<(double, double)> turned(double deg, double dx, double dy) {
      final rad = deg * math.pi / 180;
      final c = math.cos(rad), s = math.sin(rad);
      return [
        for (final (x, y) in unitHeart) (x * c - y * s + dx, x * s + y * c + dy)
      ];
    }

    double rot(int col) => col.isEven ? -tilt : tilt;
    // The pair's clearance: the two-country layout's, in heart widths.
    final pair = _twin(p, w, h, 'fr', 'it');
    final pairHw = pair.slots[0].heartBox.width;
    final pairPitch =
        (pair.slots[1].heartBox.centreX - pair.slots[0].heartBox.centreX) /
            pairHw;
    final target = _clearanceX(turned(-tilt, 0, 0), turned(tilt, pairPitch, 0));
    // How far apart two neighbours' centres must be for that clearance.
    double pitchFor(double degA, double degB) =>
        target - _clearanceX(turned(degA, 0, 0), turned(degB, 0, 0));

    // Centres, row by row, each row centred on x = 0.
    final centres = <(double, double)>[];
    final rowXs = <List<double>>[];
    for (final count in rowCounts) {
      final xs = <double>[0];
      for (var c = 1; c < count; c++) {
        xs.add(xs.last + pitchFor(rot(c - 1), rot(c)));
      }
      final mid = (xs.first + xs.last) / 2;
      rowXs.add([for (final x in xs) x - mid]);
    }
    var rowY = 0.0;
    final rowYs = <double>[0];
    if (rowXs.length > 1) {
      // The second row as close under the first as the pair's neighbours.
      final upper = [
        for (var c = 0; c < rowXs[0].length; c++)
          turned(rot(c), rowXs[0][c], 0),
      ];
      final lower = [
        for (var c = 0; c < rowXs[1].length; c++)
          turned(rot(c), rowXs[1][c], 0),
      ];
      var need = -double.infinity;
      for (final u in upper) {
        for (final l in lower) {
          final cl = _clearanceY(u, l);
          if (cl.isFinite) need = math.max(need, target - cl);
        }
      }
      rowY = need;
      rowYs.add(rowY);
    }
    for (var r = 0; r < rowXs.length; r++) {
      for (final x in rowXs[r]) {
        centres.add((x, rowYs[r]));
      }
    }

    // The group's extent, with room for spilled brush strokes.
    var minX = double.infinity, maxX = -double.infinity;
    var minY = double.infinity, maxY = -double.infinity;
    for (var i = 0; i < k; i++) {
      final col = _colOf(i, rowCounts);
      for (final (x, y) in turned(rot(col), centres[i].$1, centres[i].$2)) {
        minX = math.min(minX, x);
        maxX = math.max(maxX, x);
        minY = math.min(minY, y);
        maxY = math.max(maxY, y);
      }
    }
    const margin = 0.075; // of the heart's width, as for the pair
    minX -= margin;
    maxX += margin;
    minY -= margin;
    maxY += margin;
    final s = math.min(p.heartScale.clamp(0.1, 1.0) * w * 0.99 / (maxX - minX),
        h * 0.97 / (maxY - minY));
    final ox = w / 2 - s * (minX + maxX) / 2;
    final oy = h / 2 - s * (minY + maxY) / 2;
    final bw = hw * s, bh = hh * s;

    final slots = <HeartSlot>[];
    for (var i = 0; i < k; i++) {
      final col = _colOf(i, rowCounts);
      final cx = ox + s * centres[i].$1, cy = oy + s * centres[i].$2;
      final box = HeartRect(cx - bw / 2, cy - bh / 2, bw, bh);
      final heart = heartPolygon(box);
      slots.add(HeartSlot(
        slot: i,
        code: codes[i],
        heart: heart,
        heartBox: box,
        pivot: (box.centreX, box.centreY),
        rotationDeg: rot(col),
        region: null,
        fitBox: box,
        visibleBox: box,
        flagDest: fitInHeart(box, box, heart, codes[i], p.squeeze,
            (box.centreX, box.top + bh * 0.42)),
      ));
    }
    // Between row neighbours: a vertical line midway (pair QA's view).
    final seams = <List<(double, double)>>[];
    for (var i = 0; i + 1 < k; i++) {
      if (_colOf(i + 1, rowCounts) == 0) continue;
      final x = (slots[i].pivot.$1 + slots[i + 1].pivot.$1) / 2;
      seams.add([(x, 0), (x, h)]);
    }
    return HeartPairLayout(
      width: w,
      height: h,
      slots: slots,
      seam: seams.isEmpty ? [(w / 2, 0), (w / 2, h)] : seams.first,
      seams: seams,
      gap: target * s,
    );
  }

  static int _colOf(int i, List<int> rowCounts) {
    var j = i;
    for (final c in rowCounts) {
      if (j < c) return j;
      j -= c;
    }
    return j;
  }

  /// Where the horizontal line at [y] is inside [poly]: sorted spans.
  static List<(double, double)> _spans(List<(double, double)> poly, double y) {
    final xs = <double>[];
    for (var i = 0; i < poly.length; i++) {
      final (x1, y1) = poly[i];
      final (x2, y2) = poly[(i + 1) % poly.length];
      if ((y1 <= y && y2 > y) || (y2 <= y && y1 > y)) {
        xs.add(x1 + (y - y1) / (y2 - y1) * (x2 - x1));
      }
    }
    xs.sort();
    return [for (var i = 0; i + 1 < xs.length; i += 2) (xs[i], xs[i + 1])];
  }

  /// The smallest horizontal gap from [a]'s right edge to [b]'s left edge
  /// over the rows both cover (negative = they overlap that much).
  static double _clearanceX(
      List<(double, double)> a, List<(double, double)> b) {
    final transposedA = [for (final (x, y) in a) (y, x)];
    final transposedB = [for (final (x, y) in b) (y, x)];
    return _clearanceY(transposedA, transposedB);
  }

  /// The smallest vertical gap from [a]'s bottom edge to [b]'s top edge
  /// over the columns both cover (infinite when none are shared).
  static double _clearanceY(
      List<(double, double)> a, List<(double, double)> b) {
    final ta = [for (final (x, y) in a) (y, x)];
    final tb = [for (final (x, y) in b) (y, x)];
    double lo(List<(double, double)> p, int i) =>
        p.map((q) => i == 0 ? q.$1 : q.$2).reduce(math.min);
    double hi(List<(double, double)> p, int i) =>
        p.map((q) => i == 0 ? q.$1 : q.$2).reduce(math.max);
    final x0 = math.max(lo(a, 0), lo(b, 0)), x1 = math.min(hi(a, 0), hi(b, 0));
    if (x1 <= x0) return double.infinity;
    var best = double.infinity;
    const n = 160;
    for (var i = 0; i <= n; i++) {
      final x = x0 + (x1 - x0) * i / n;
      final sa = _spans(ta, x), sb = _spans(tb, x);
      if (sa.isEmpty || sb.isEmpty) continue;
      best = math.min(best, sb.first.$1 - sa.last.$2);
    }
    return best;
  }

  /// Where to draw [code]'s whole flag so it covers [box]: true proportions
  /// cropped around the flag's focus, squeezed toward a stretch by
  /// [squeeze], and squeezed further if the emblem/canton would not fit.
  static HeartRect fitFlag(HeartRect box, String code, double squeeze) {
    final focus = FlagFocus.of(code);
    final s = squeeze.clamp(0.0, 1.0);
    var dh = math.max(box.height, box.width / flagAspect);
    var dw = dh * flagAspect;
    dw = dw + (box.width - dw) * s;
    dh = dh + (box.height - dh) * s;
    final e = focus.emblem;
    if (e != null) {
      if (e.width > 0) dw = math.min(dw, 0.96 * box.width / e.width);
      if (e.height > 0) dh = math.min(dh, 0.96 * box.height / e.height);
    }
    dw = math.max(dw, box.width);
    dh = math.max(dh, box.height);
    final ww = box.width / dw, wh = box.height / dh;
    final fl = (focus.focusX - ww / 2).clamp(0.0, 1.0 - ww);
    final ft = (focus.focusY - wh / 2).clamp(0.0, 1.0 - wh);
    return HeartRect(box.left - fl * dw, box.top - ft * dh, dw, dh);
  }

  /// Where to draw [code]'s whole flag in a narrow slice of a shared heart
  /// (three or more countries, M239), where [fitFlag]'s cover-and-squeeze
  /// would show only a tricolour's middle band or squash an emblem:
  /// * no emblem (stripes, tricolours): the whole flag stretched in, so
  ///   every band shows;
  /// * an emblem: true proportions, covering the slice when the emblem then
  ///   still fits it, else scaled down until it does (edge colours fill the
  ///   rest), placed with the emblem as central as the slice allows (a
  ///   flag smaller than the slice sits where its emblem sits in it).
  static HeartRect fitSlice(HeartRect box, String code) {
    final focus = FlagFocus.of(code);
    final e = focus.emblem;
    if (e == null) return box;
    var dh = math.max(box.height, box.width / flagAspect);
    var dw = dh * flagAspect;
    var f = 1.0;
    if (e.width > 0) f = math.min(f, 0.96 * box.width / (e.width * dw));
    if (e.height > 0) f = math.min(f, 0.96 * box.height / (e.height * dh));
    dw *= f;
    dh *= f;
    double place(double start, double span, double size, double focusAt) {
      if (size >= span) {
        // Covering: emblem central, the box kept covered.
        return (start + span / 2 - focusAt * size)
            .clamp(start + span - size, start);
      }
      // Smaller: inside the box, as far along it as the emblem sits in the
      // flag (a canton stays at the top, a central emblem in the middle).
      return start + (span - size) * ((focusAt - 0.25) / 0.5).clamp(0.0, 1.0);
    }

    return HeartRect(
      place(box.left, box.width, dw, e.centreX),
      place(box.top, box.height, dh, e.centreY),
      dw,
      dh,
    );
  }

  /// Share of the emblem kept visible (as pair QA measures it) needed before
  /// [fitInHeart] stops adjusting a flag.
  static const double emblemTarget = 0.8;

  /// [fitFlag], then — when the heart's curves would hide too much of the
  /// flag's emblem/canton — shrinks the flag step by step (to at most
  /// [minShrink]) while sliding its focus toward [safe] (the roomiest point
  /// of this part of the heart), until [emblemTarget] of the emblem shows.
  /// The flag's edge colours extend past it, so a shrunken flag still fills
  /// the heart.
  static HeartRect fitInHeart(
    HeartRect fit,
    HeartRect visible,
    List<(double, double)> heart,
    String code,
    double squeeze,
    (double, double) safe, {
    double minShrink = 0.55,
    HeartRect? base,
  }) {
    base ??= fitFlag(fit, code, squeeze);
    final focus = FlagFocus.of(code);
    final e = focus.emblem;
    if (e == null) return base;
    double vis(HeartRect d) {
      const n = 14;
      var inside = 0;
      for (var i = 0; i < n; i++) {
        for (var j = 0; j < n; j++) {
          final x = d.left + d.width * (e.left + e.width * (i + 0.5) / n);
          final y = d.top + d.height * (e.top + e.height * (j + 0.5) / n);
          if (x >= visible.left &&
              x <= visible.right &&
              y >= visible.top &&
              y <= visible.bottom &&
              FlagCrop.pointInPolygon(x, y, heart)) {
            inside++;
          }
        }
      }
      return inside / (n * n);
    }

    var best = base;
    var bestV = vis(base);
    if (bestV >= emblemTarget) return best;
    final fx = base.left + base.width * focus.focusX;
    final fy = base.top + base.height * focus.focusY;
    const steps = 18;
    for (var s = 1; s <= steps; s++) {
      final t = s / steps;
      final k = 1 - (1 - minShrink) * t;
      final tx = fx + (safe.$1 - fx) * t, ty = fy + (safe.$2 - fy) * t;
      final dw = base.width * k, dh = base.height * k;
      final d =
          HeartRect(tx - focus.focusX * dw, ty - focus.focusY * dh, dw, dh);
      final v = vis(d);
      if (v > bestV + 1e-9) {
        best = d;
        bestV = v;
      }
      if (v >= emblemTarget) break;
    }
    return best;
  }

  /// The pair-QA view of this layout, normalised to the rendered image
  /// (the artwork is drawn centred at [scale] of the canvas).
  PairGeometry toPairGeometry({double scale = 1}) {
    (double, double) norm((double, double) p) => (
          0.5 + (p.$1 / width - 0.5) * scale,
          0.5 + (p.$2 / height - 0.5) * scale,
        );
    final pts = [for (final p in seam) norm(p)]
      ..sort((a, b) => a.$2.compareTo(b.$2));
    return PairGeometry(
      crops: [for (final s in slots) s.crop()],
      seam: PairSeam(pts, gap: gap / width * scale),
    );
  }

  /// [recipe]'s layout at its orientation's aspect, or null without
  /// [DesignRecipe.heartPair] or two flags. Every flag is laid out (M239).
  static HeartPairLayout? ofRecipe(DesignRecipe recipe,
      {double height = 1000}) {
    final p = recipe.heartPair;
    final flags = recipe.content.flags;
    if (p == null || flags.length < 2) return null;
    final aspect = canvasAspectOf(recipe.composition.orientation);
    return computeAll(p,
        width: height * aspect,
        height: height,
        codes: [for (final f in flags) f.code]);
  }

  /// Width / height of the classic heart curve.
  static final double heartAspect = () {
    final pts = _unitHeart();
    var minX = double.infinity, maxX = -double.infinity;
    var minY = double.infinity, maxY = -double.infinity;
    for (final (x, y) in pts) {
      minX = math.min(minX, x);
      maxX = math.max(maxX, x);
      minY = math.min(minY, y);
      maxY = math.max(maxY, y);
    }
    return (maxX - minX) / (maxY - minY);
  }();

  /// The heart outline (the same curve as the `heart` clip shape) fitted
  /// to [box], as a closed polygon.
  static List<(double, double)> heartPolygon(HeartRect box, {int steps = 200}) {
    final pts = _unitHeart(steps);
    var minX = double.infinity, maxX = -double.infinity;
    var minY = double.infinity, maxY = -double.infinity;
    for (final (x, y) in pts) {
      minX = math.min(minX, x);
      maxX = math.max(maxX, x);
      minY = math.min(minY, y);
      maxY = math.max(maxY, y);
    }
    final bw = maxX - minX, bh = maxY - minY;
    final s = math.min(box.width / bw, box.height / bh);
    final cx = box.centreX - (minX + bw / 2) * s;
    final cy = box.centreY - (minY + bh / 2) * s;
    return [for (final (x, y) in pts) (x * s + cx, y * s + cy)];
  }

  static List<(double, double)> _unitHeart([int steps = 200]) => [
        for (var i = 0; i < steps; i++)
          () {
            final t = i / steps * 2 * math.pi;
            final x = 16 * math.pow(math.sin(t), 3).toDouble();
            final y = 13 * math.cos(t) -
                5 * math.cos(2 * t) -
                2 * math.cos(3 * t) -
                math.cos(4 * t);
            return (x, -y);
          }(),
      ];
}
