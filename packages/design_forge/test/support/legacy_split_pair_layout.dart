// The two-country SplitPairLayout exactly as it was before M238 (copied
// verbatim, renamed), so tests can prove the K-country layout is unchanged
// at K = 2.
import 'dart:math' as math;

import 'package:design_forge/design_forge.dart';

class LegacySplitPairLayout {
  LegacySplitPairLayout._({
    required this.canvasWidth,
    required this.canvasHeight,
    required this.blockLeft,
    required this.blockTop,
    required this.blockWidth,
    required this.blockHeight,
    required this.slant,
    required this.params,
    required this.flags,
  });

  static const double flagAspect = 4 / 3;

  /// Samples along the seam polyline.
  static const int seamSamples = 48;

  final double canvasWidth, canvasHeight;
  final double blockLeft, blockTop, blockWidth, blockHeight;

  /// The signed seam travel actually used (after the focus rule).
  final double slant;
  final SplitPair params;
  final List<SplitFlagPlacement> flags;

  /// Lays out [recipe] (two flags + `splitPair`) on a [w]×[h] canvas. Null
  /// when the recipe is not a split pair of two flags.
  static LegacySplitPairLayout? of(DesignRecipe recipe, double w, double h,
      {double aspectA = flagAspect, double aspectB = flagAspect}) {
    final p = recipe.splitPair;
    final codes = recipe.content.flags;
    if (p == null || codes.length < 2) return null;
    final a = codes[0].code, b = codes[1].code;
    final fa = FlagFocus.of(a), fb = FlagFocus.of(b);

    // Focus rule: the top goes to the flag that needs it.
    const high = 0.45;
    final needA = _needsTop(fa, p.rotateFlags, high);
    final needB = _needsTop(fb, p.rotateFlags, high);
    var slant = p.seam == SplitSeam.straight ? 0.0 : p.seamSlant;
    var blockAspect = p.blockAspect;
    var position = p.seamPosition;
    if (needA && !needB) {
      slant = slant.abs();
    } else if (needB && !needA) {
      slant = -slant.abs();
    } else if (needA && needB && !p.rotateFlags) {
      slant = 0;
      position = 0.5;
      blockAspect = math.max(blockAspect, 1.1);
    } else if (p.seamFlip) {
      slant = -slant;
    }
    // A wide canton (an ensign's Union Jack) needs the block a little wider
    // to fit the top of its half.
    if (needA != needB && !p.rotateFlags) {
      final e = (needA ? fa : fb).emblem!;
      // The half's narrowest share of the block over the canton's rows.
      var share = 1.0;
      for (var i = 0; i <= 10; i++) {
        final x = _seamX(
            p.seam, position, slant, p.seamCurve, e.top + e.height * i / 10);
        share = math.min(share, needA ? x : 1 - x);
      }
      if (share > 0) {
        final want = e.width * (needA ? aspectA : aspectB) * 0.7 / share;
        blockAspect = math.max(blockAspect, math.min(want, 1.15));
      }
    }

    // Block, centred.
    final m = p.margin * math.min(w, h);
    final aw = w - 2 * m, ah = h - 2 * m;
    var bh = ah, bw = bh * blockAspect;
    if (bw > aw) {
      bw = aw;
      bh = bw / blockAspect;
    }
    final bl = (w - bw) / 2, bt = (h - bh) / 2;

    final layout = LegacySplitPairLayout._(
      canvasWidth: w,
      canvasHeight: h,
      blockLeft: bl,
      blockTop: bt,
      blockWidth: bw,
      blockHeight: bh,
      slant: slant,
      params: SplitPair(
        seam: p.seam,
        seamPosition: position,
        seamSlant: p.seamSlant,
        seamCurve: p.seamCurve,
        seamFlip: p.seamFlip,
        seamGap: p.seamGap,
        autoGap: p.autoGap,
        blockAspect: blockAspect,
        margin: p.margin,
        rotateFlags: p.rotateFlags,
        shadow: p.shadow,
        edge: p.edge,
        edgeWear: p.edgeWear,
        distress: p.distress,
        distressScale: p.distressScale,
        scratches: p.scratches,
        fade: p.fade,
        brush: p.brush,
      ),
      flags: const [],
    );
    final flags = [
      layout._place(0, a, fa, aspectA),
      layout._place(1, b, fb, aspectB),
    ];
    return LegacySplitPairLayout._(
      canvasWidth: w,
      canvasHeight: h,
      blockLeft: bl,
      blockTop: bt,
      blockWidth: bw,
      blockHeight: bh,
      slant: slant,
      params: layout.params,
      flags: flags,
    );
  }

  static bool _needsTop(FlagFocus f, bool rotated, double high) {
    final e = f.emblem;
    if (e == null) return false;
    if (rotated) return false;
    // A canton / hoist emblem sitting in the upper part of the flag.
    return f.focusY < high && e.height < 0.8;
  }

  /// The seam's x (fraction of block width) at block height [t] (0 top … 1
  /// bottom).
  double seamAt(double t) =>
      _seamX(params.seam, params.seamPosition, slant, params.seamCurve, t);

  static double _seamX(
      SplitSeam seam, double position, double slant, double curve, double t) {
    final tt = t.clamp(0.0, 1.0);
    switch (seam) {
      case SplitSeam.straight:
        return position;
      case SplitSeam.diagonal:
        return position + slant * (0.5 - tt);
      case SplitSeam.curtain:
        // Eases out: most of the sweep happens near the top.
        final e = 1 - math.pow(1 - tt, 1 + curve.clamp(0.0, 2.0));
        return position + slant * (0.5 - e);
    }
  }

  /// The seam polyline in canvas pixels, top to bottom.
  List<(double, double)> get seamPoints => [
        for (var i = 0; i <= seamSamples; i++)
          (
            blockLeft + seamAt(i / seamSamples) * blockWidth,
            blockTop + i / seamSamples * blockHeight,
          ),
      ];

  double get _minSeam {
    var v = double.infinity;
    for (var i = 0; i <= seamSamples; i++) {
      v = math.min(v, seamAt(i / seamSamples));
    }
    return v;
  }

  double get _maxSeam {
    var v = -double.infinity;
    for (var i = 0; i <= seamSamples; i++) {
      v = math.max(v, seamAt(i / seamSamples));
    }
    return v;
  }

  /// Half the explicit gap, in block-width fractions.
  double get _halfGap => params.seamGap / 2;

  /// Slot [slot]'s half of the block (canvas pixels).
  List<(double, double)> regionOf(int slot, {double gap = -1}) {
    final hg = gap < 0 ? _halfGap : gap / 2;
    final bl = blockLeft, bt = blockTop, bw = blockWidth, bh = blockHeight;
    final seam = [
      for (var i = 0; i <= seamSamples; i++)
        (i / seamSamples, seamAt(i / seamSamples)),
    ];
    if (slot == 0) {
      return [
        (bl, bt),
        for (final (t, x) in seam)
          (bl + (x - hg).clamp(0.0, 1.0) * bw, bt + t * bh),
        (bl, bt + bh),
      ];
    }
    return [
      for (final (t, x) in seam)
        (bl + (x + hg).clamp(0.0, 1.0) * bw, bt + t * bh),
      (bl + bw, bt + bh),
      (bl + bw, bt),
    ];
  }

  SplitFlagPlacement _place(int slot, String code, FlagFocus f, double aspect) {
    final rot = params.rotateFlags;
    // Turned flags: the hoist goes to the end of the block where this half is
    // widest when the flag's emblem sits at the hoist (a canton, a hoist
    // triangle); otherwise clockwise, the hoist at the top.
    final hoistEmblem = f.emblem != null && f.focusX < 0.45;
    final topWide = slot == 0 ? slant > 0 : slant < 0;
    final ccw = rot && hoistEmblem && !topWide;
    // Drawn size in "units" before scaling: unrotated r×1, rotated 1×r.
    final w0 = rot ? 1.0 : aspect, h0 = rot ? aspect : 1.0;
    final bl = blockLeft, bt = blockTop, bw = blockWidth, bh = blockHeight;
    final hg = _halfGap;
    // Horizontal extent the flag must cover (canvas px).
    final c0 = slot == 0 ? bl : bl + (_minSeam + hg).clamp(0.0, 1.0) * bw;
    final c1 = slot == 0 ? bl + (_maxSeam - hg).clamp(0.0, 1.0) * bw : bl + bw;
    var s = math.max(bh / h0, (c1 - c0) / w0);
    var dw = s * w0, dh = s * h0;

    // Focus and protected box in drawn units (0..1 of the drawn box).
    // Flag (u, v) → drawn: clockwise (1 − v, u); anticlockwise (v, 1 − u).
    final fdx = !rot ? f.focusX : (ccw ? f.focusY : 1 - f.focusY);
    final fdy = !rot ? f.focusY : (ccw ? 1 - f.focusX : f.focusX);
    final e = f.emblem;
    final double ex0, ex1, ey0, ey1;
    if (e == null) {
      ex0 = ex1 = ey0 = ey1 = 0;
    } else if (!rot) {
      (ex0, ex1, ey0, ey1) = (e.left, e.right, e.top, e.bottom);
    } else if (ccw) {
      (ex0, ex1, ey0, ey1) = (e.top, e.bottom, 1 - e.right, 1 - e.left);
    } else {
      (ex0, ex1, ey0, ey1) = (1 - e.bottom, 1 - e.top, e.left, e.right);
    }

    // The half's horizontal span (canvas px) at block height t.
    (double, double) spanAt(double t) {
      final x = seamAt(t);
      return slot == 0
          ? (bl, bl + (x - hg).clamp(0.0, 1.0) * bw)
          : (bl + (x + hg).clamp(0.0, 1.0) * bw, bl + bw);
    }

    var top = _clamp(bt + bh / 2 - fdy * dh, bt + bh - dh, bt);
    final tf = ((top + fdy * dh - bt) / bh).clamp(0.0, 1.0);
    final (fl, fr) = spanAt(tf);

    SplitFlagPlacement at(double left) => SplitFlagPlacement(
          slot: slot,
          code: code,
          left: left,
          top: top,
          width: dw,
          height: dh,
          rotated: rot,
          ccw: ccw,
          region: regionOf(slot),
        );

    // Nothing protected: show a window from the hoist (a plain tricolour
    // keeps its first colour), or around the focus for a tuned flag.
    if (e == null) {
      final win = ((fr - fl) / dw).clamp(0.0, 1.0);
      final wl = f.kind == FlagFocusKind.centre
          ? 0.0
          : (fdx - win / 2).clamp(0.0, 1.0 - win);
      return at(_clamp(fl - wl * dw, c1 - dw, c0));
    }

    // Share of the protected box inside the half, averaged over its rows.
    double visible(double left, double top, double dw, double dh) {
      final eL = left + ex0 * dw, eR = left + ex1 * dw;
      if (eR <= eL) return 1;
      const n = 16;
      var sum = 0.0;
      for (var i = 0; i < n; i++) {
        final y = top + (ey0 + (ey1 - ey0) * (i + 0.5) / n) * dh;
        final t = (y - bt) / bh;
        if (t < 0 || t > 1) continue;
        final (l, r) = spanAt(t);
        final o = math.min(eR, r) - math.max(eL, l);
        sum += o <= 0 ? 0 : o / (eR - eL);
      }
      return sum / n;
    }

    // Comfortably above pair QA's 70% minimum (its sampling differs a little).
    const good = 0.78;
    // 1. Covering placements: the focus window first, then a sweep.
    final win = ((fr - fl) / dw).clamp(0.0, 1.0);
    final wl = (fdx - win / 2).clamp(0.0, 1.0 - win);
    final preferred = _clamp(fl - wl * dw, c1 - dw, c0);
    if (visible(preferred, top, dw, dh) >= good) return at(preferred);
    var best = preferred, bestVis = visible(preferred, top, dw, dh);
    final lo = math.min(c1 - dw, c0), hi = math.max(c1 - dw, c0);
    for (var i = 0; i <= 40; i++) {
      final left = lo + (hi - lo) * i / 40;
      final v = visible(left, top, dw, dh);
      if (v > bestVis + 1e-6) {
        best = left;
        bestVis = v;
      }
    }
    if (bestVis >= good) return at(best);
    final bestCovered = best, bestCoveredVis = bestVis;

    // 2. Uncovered: the protected box centred in its rows' mean span; the
    //    renderer extends an opaque flag's edge into the rest of the half.
    var ml = 0.0, mr = 0.0;
    var nl = double.infinity;
    var nr = -double.infinity;
    for (var i = 0; i <= 8; i++) {
      final y = top + (ey0 + (ey1 - ey0) * i / 8) * dh;
      final (l, r) = spanAt(((y - bt) / bh).clamp(0.0, 1.0));
      ml += l / 9;
      mr += r / 9;
      if (r - l < nr - nl || nl == double.infinity) {
        nl = l;
        nr = r;
      }
    }
    final centred = (ml + mr) / 2 - (ex0 + ex1) / 2 * dw;
    if (visible(centred, top, dw, dh) >= good) return at(centred);
    // Still above the QA minimum while covering: better than shrinking.
    if (bestCoveredVis >= 0.74) return at(bestCovered);

    // 3. Too wide for the half (Switzerland's cross, Nepal's pennant):
    //    shrink the flag until the box fits the narrowest of its rows. The
    //    box's height is tried along the block (a diagonal half is much wider
    //    at one end), keeping the placement that allows the largest flag;
    //    rows are re-measured at the new size (they move as it shrinks).
    final ew = ex1 - ex0;
    var left = 0.0;
    (double, double) narrowest(double top, double dh) {
      var l = double.infinity, r = -double.infinity;
      for (var i = 0; i <= 8; i++) {
        final y = top + (ey0 + (ey1 - ey0) * i / 8) * dh;
        final (a, b) = spanAt(((y - bt) / bh).clamp(0.0, 1.0));
        if (l == double.infinity || b - a < r - l) {
          l = a;
          r = b;
        }
      }
      return (l, r);
    }

    if (params.seam != SplitSeam.diagonal) {
      for (var pass = 0; pass < 4; pass++) {
        s = math.min(s, (nr - nl) * 0.92 / (ew * w0));
        dw = s * w0;
        dh = s * h0;
        top = _clamp(bt + bh / 2 - (ey0 + ey1) / 2 * dh, bt, bt + bh - dh);
        (nl, nr) = narrowest(top, dh);
        left = (nl + nr) / 2 - (ex0 + ex1) / 2 * dw;
      }
      return at(left);
    }
    // Diagonal: try the box's centre along the block; at each height find
    // (by bisection) the largest flag whose box fits the narrowest of its
    // rows there, and keep the height that allows the largest flag.
    final s0 = s;
    double topFor(double tc, double sc) {
      final dhc = sc * h0;
      return _clamp(bt + tc * bh - (ey0 + ey1) / 2 * dhc, bt, bt + bh - dhc);
    }

    bool fits(double tc, double sc) {
      final (l, r) = narrowest(topFor(tc, sc), sc * h0);
      return (r - l) * 0.92 >= sc * ew * w0;
    }

    var bestS = -1.0, bestTop = top;
    for (var k = 0; k <= 20; k++) {
      final tc = 0.06 + 0.88 * k / 20;
      var lo = 0.0, hi = s0;
      if (fits(tc, hi)) {
        lo = hi;
      } else {
        for (var i = 0; i < 24; i++) {
          final mid = (lo + hi) / 2;
          if (fits(tc, mid)) {
            lo = mid;
          } else {
            hi = mid;
          }
        }
      }
      if (lo > bestS + 1e-9) {
        bestS = lo;
        bestTop = topFor(tc, lo);
      }
    }
    s = bestS;
    dw = s * w0;
    dh = s * h0;
    top = bestTop;
    (nl, nr) = narrowest(top, dh);
    left = (nl + nr) / 2 - (ex0 + ex1) / 2 * dw;
    return at(left);
  }

  /// [v] clamped to [lo, hi]; tolerant of [lo] > [hi] by float error (then
  /// the midpoint).
  static double _clamp(double v, double lo, double hi) =>
      lo > hi ? (lo + hi) / 2 : v.clamp(lo, hi);

  /// Pair QA geometry: crops in flag space and the seam in the artwork's
  /// normalised space, after the size class's centred [scale].
  ({List<(double, double)> seam, double gap}) renderSeam(double scale) {
    (double, double) n((double, double) p) => (
          0.5 + (p.$1 / canvasWidth - 0.5) * scale,
          0.5 + (p.$2 / canvasHeight - 0.5) * scale,
        );
    return (
      seam: [for (final p in seamPoints) n(p)],
      gap: params.seamGap * blockWidth / canvasWidth * scale,
    );
  }
}
