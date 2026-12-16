import 'dart:math' as math;

import '../determinism/deterministic_rng.dart';
import '../geo/flag_focus.dart';
import 'brush_stroke.dart';
import 'design_recipe.dart';

/// How the two flags of a [SplitPair] meet.
enum SplitSeam {
  /// A vertical line at [SplitPair.seamPosition].
  straight,

  /// A sweeping curve from one top corner side to the opposite bottom side,
  /// easing out, so flag B looks drawn across flag A like a curtain
  /// (Curtain Split, M209).
  curtain,

  /// A straight slanted line (Diagonal Split, M212).
  diagonal;

  static SplitSeam fromId(String? id) {
    for (final v in values) {
      if (v.name == id) return v;
    }
    return SplitSeam.curtain;
  }
}

/// The block's outer edge treatment.
enum SplitEdge {
  /// Clean rectangle.
  clean,

  /// Eroded, torn and speckled (grunge print).
  torn,

  /// Dry-brush edge (M208 `BrushEdge`), shaped by [SplitPair.brush]: the
  /// block's outline is painted, the seam channel's sides are roughened, and
  /// the inside stays clean (Diagonal Split, M212).
  brush;

  static SplitEdge fromId(String? id) {
    for (final v in values) {
      if (v.name == id) return v;
    }
    return SplitEdge.torn;
  }
}

/// Two flags in one block, meeting along a seam (`DesignRecipe.splitPair`,
/// family [DesignFamily.splitPair]; ADR-185 §5). Flag A
/// (`content.flags[0]`) is left of the seam, flag B (`content.flags[1]`)
/// right of it. Each flag covers the whole block height and is cropped
/// around its [FlagFocus] so its canton or emblem stays in view.
///
/// Shared rules (not pack data):
///  * the seam's top goes to the flag whose focus sits high (a canton), so
///    the US keeps its stars on either side; [seamFlip] only decides when
///    neither or both do;
///  * when both flags need the top, the seam straightens and the block widens
///    (to at least 1.1:1), so both cantons fit;
///  * a flag whose protected part spans its whole width (Nepal's pennant) is
///    shrunk to fit its half instead of cropped;
///  * look-alike flags at the seam get an [autoGap] channel (decided by the
///    renderer from the pixels).
///
/// Like the other new groups, [toJson] writes every field (except an unset
/// [brush]).
class SplitPair {
  const SplitPair({
    this.seam = SplitSeam.curtain,
    this.seamPosition = 0.47,
    this.seamSlant = 0.27,
    this.seamCurve = 0.6,
    this.seamFlip = false,
    this.seamGap = 0.0,
    this.autoGap = 0.012,
    this.blockAspect = 0.86,
    this.margin = 0.04,
    this.rotateFlags = false,
    this.shadow = 0.3,
    this.edge = SplitEdge.torn,
    this.edgeWear = 0.6,
    this.distress = 0.6,
    this.distressScale = 0.5,
    this.scratches = 0.5,
    this.fade = 0.15,
    this.brush,
  });

  /// Seam shape.
  final SplitSeam seam;

  /// The seam's x at mid height, as a fraction of the block width.
  final double seamPosition;

  /// Horizontal travel of the seam from top to bottom (fraction of block
  /// width); 0 = vertical. Ignored by [SplitSeam.straight].
  final double seamSlant;

  /// How much a curtain seam eases out (0 = straight slant, 1 = strong
  /// curve). Curtain only.
  final double seamCurve;

  /// Mirror the slant when the flags' foci don't decide it.
  final bool seamFlip;

  /// Width of a garment-colour channel along the seam (fraction of block
  /// width); 0 = the flags touch.
  final double seamGap;

  /// Channel width used instead when the two flags look alike along the seam
  /// (0 = never).
  final double autoGap;

  /// Block width / height.
  final double blockAspect;

  /// Space between the block and the canvas edge (fraction of the shorter
  /// canvas side).
  final double margin;

  /// Turn both flags a quarter turn so their stripes run down the block
  /// (Diagonal Split).
  final bool rotateFlags;

  /// Shade on flag A along the seam, as if B lies on top (0 = none).
  final double shadow;

  final SplitEdge edge;

  /// How deep the outer edge is eaten (0 = clean rectangle).
  final double edgeWear;

  /// Grunge speckle knockouts across both flags.
  final double distress;

  /// Size of the grunge flecks (0 fine … 1 coarse).
  final double distressScale;

  /// Thin scratch lines.
  final double scratches;

  /// Worn-print colour fade (desaturate and darken slightly).
  final double fade;

  /// The brush for [SplitEdge.brush] (null = [BrushStroke] defaults). Its
  /// stroke runs down the block. Written only when set, so packs without it
  /// keep their recipe ids.
  final BrushStroke? brush;

  Map<String, Object?> toJson() => {
        'seam': seam.name,
        'seamPosition': seamPosition,
        'seamSlant': seamSlant,
        'seamCurve': seamCurve,
        'seamFlip': seamFlip,
        'seamGap': seamGap,
        'autoGap': autoGap,
        'blockAspect': blockAspect,
        'margin': margin,
        'rotateFlags': rotateFlags,
        'shadow': shadow,
        'edge': edge.name,
        'edgeWear': edgeWear,
        'distress': distress,
        'distressScale': distressScale,
        'scratches': scratches,
        'fade': fade,
        if (brush != null) 'brush': brush!.toJson(),
      };

  factory SplitPair.fromJson(Map<String, Object?> j) {
    const d = SplitPair();
    double n(String k, double f) => (j[k] as num?)?.toDouble() ?? f;
    return SplitPair(
      seam: SplitSeam.fromId(j['seam'] as String?),
      seamPosition: n('seamPosition', d.seamPosition),
      seamSlant: n('seamSlant', d.seamSlant),
      seamCurve: n('seamCurve', d.seamCurve),
      seamFlip: j['seamFlip'] as bool? ?? d.seamFlip,
      seamGap: n('seamGap', d.seamGap),
      autoGap: n('autoGap', d.autoGap),
      blockAspect: n('blockAspect', d.blockAspect),
      margin: n('margin', d.margin),
      rotateFlags: j['rotateFlags'] as bool? ?? d.rotateFlags,
      shadow: n('shadow', d.shadow),
      edge: SplitEdge.fromId(j['edge'] as String?),
      edgeWear: n('edgeWear', d.edgeWear),
      distress: n('distress', d.distress),
      distressScale: n('distressScale', d.distressScale),
      scratches: n('scratches', d.scratches),
      fade: n('fade', d.fade),
      brush: j['brush'] is Map
          ? BrushStroke.fromJson((j['brush'] as Map).cast<String, Object?>())
          : null,
    );
  }
}

/// Portrait canvas width / height: 3:4, the print-on-demand t-shirt print
/// area (Printful's 12"×16"), so a full-size print fills it (M234; was 4:5).
const double kPortraitCanvasAspect = 3 / 4;

/// Landscape canvas width / height: 4:3, portrait turned.
const double kLandscapeCanvasAspect = 4 / 3;

/// Canvas width / height for an orientation — the ONE convention every host
/// (preview, print file, Lab, layout geometry) uses: portrait 3:4,
/// landscape 4:3.
double canvasAspectOf(Orientation o) => switch (o) {
      Orientation.portrait => kPortraitCanvasAspect,
      Orientation.landscape => kLandscapeCanvasAspect,
      Orientation.square => 1.0,
    };

/// Where one flag of a split pair is drawn, in canvas pixels.
class SplitFlagPlacement {
  const SplitFlagPlacement({
    required this.slot,
    required this.code,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    required this.rotated,
    required this.region,
    this.ccw = false,
  });

  final int slot;
  final String code;

  /// The drawn flag's box (after any quarter turn).
  final double left, top, width, height;

  /// True = the flag is turned a quarter turn: clockwise (its hoist at the
  /// top), or anticlockwise when [ccw] (its hoist at the bottom).
  final bool rotated;

  /// With [rotated]: turned anticlockwise, so the hoist lands at the bottom.
  /// Used for a flag whose canton / hoist emblem would otherwise sit where its
  /// half of a diagonal block is narrowest.
  final bool ccw;

  /// The flag's half of the block (canvas pixels), a closed polygon.
  final List<(double, double)> region;

  /// [p] (canvas pixels) in the flag's own normalised space.
  (double, double) toFlag((double, double) p) {
    final dx = (p.$1 - left) / width, dy = (p.$2 - top) / height;
    if (!rotated) return (dx, dy);
    return ccw ? (1 - dy, dx) : (dy, 1 - dx);
  }

  /// The visible part of the flag: [region] in flag space.
  List<(double, double)> get flagPolygon => [for (final p in region) toFlag(p)];
}

/// One seam of a [SplitPairLayout]: its x at mid height ([position], a
/// fraction of the block width), its signed travel from top to bottom
/// ([slant]) and, for a curtain, how much it eases out ([curve]).
class SplitSeamLine {
  const SplitSeamLine(this.position, this.slant, this.curve);

  final double position, slant, curve;
}

/// Rows for a many-flag split (owner, 2026-12-16). A block holds at most
/// [maxPerRow] flags; more wrap onto further rows of near-equal length,
/// longest first. Of the row counts that respect that, the one whose stacked
/// blocks draw the flags biggest on the canvas wins: a curtain (wide blocks)
/// ends up in rows of about six, a diagonal (tall blocks) in fewer, longer
/// rows.
class SplitPairRows {
  const SplitPairRows._();

  /// The most flags one row takes.
  static int maxPerRow(SplitPair p) => p.seam == SplitSeam.diagonal ? 9 : 6;

  /// Up to this many flags always stay in one block: the sizes the designs
  /// were approved at (curtain 6, diagonal 5).
  static int singleRowUpTo(SplitPair p) => p.seam == SplitSeam.diagonal ? 5 : 6;

  /// Space between stacked blocks, as a fraction of the canvas height.
  static const double gap = 0.01;

  /// [recipe]'s flags split into rows for a [w]×[h] canvas; one row when
  /// they fit.
  static List<List<FlagRef>> of(DesignRecipe recipe, double w, double h) {
    final codes = recipe.content.flags;
    final p = recipe.splitPair;
    if (p == null) return [codes];
    final max = maxPerRow(p);
    if (codes.length <= singleRowUpTo(p)) return [codes];
    List<List<FlagRef>>? best;
    var bestSize = -1.0;
    final most = math.min(6, codes.length ~/ 2);
    for (var r = (codes.length / max).ceil(); r <= most; r++) {
      final rows = balanced(codes, r);
      var widest = 0.0;
      for (final row in rows) {
        final l = SplitPairLayout.of(
            recipe.copyWith(
                content: RecipeContent(
              flags: row,
              source: recipe.content.source,
              entries: recipe.content.entries,
              meta: recipe.content.meta,
            )),
            1000,
            1000);
        if (l == null) continue;
        widest = math.max(widest, l.blockWidth / l.blockHeight);
      }
      if (widest <= 0) continue;
      // Row height when the stack fits the canvas both ways.
      final size = math.min(h / (r + gap * (r - 1)), w / widest);
      if (size > bestSize + 1e-9) {
        bestSize = size;
        best = rows;
      }
    }
    return best ?? balanced(codes, (codes.length / max).ceil());
  }

  /// [items] in [rows] rows of near-equal length, longest first.
  static List<List<T>> balanced<T>(List<T> items, int rows) {
    final base = items.length ~/ rows, extra = items.length % rows;
    final out = <List<T>>[];
    var at = 0;
    for (var r = 0; r < rows; r++) {
      final n = base + (r < extra ? 1 : 0);
      out.add(items.sublist(at, at + n));
      at += n;
    }
    return out;
  }
}

/// The resolved layout of a [SplitPair] on a canvas: pure maths shared by
/// the renderer and pair QA ([PairGeometry]), so both agree exactly.
///
/// K flags (K = `content.flags.length`, at least 2) sit in K regions of one
/// block, in order from the left, separated by K − 1 [seams] (M238). Region
/// `i` lies between seam `i − 1` and seam `i`; the first and last regions run
/// to the block's sides. At K = 2 this is exactly the two-country layout
/// (one seam, the focus rule below); for K > 2 see [_manySeams].
///
/// All flags are 4:3 in the bundled set; [flagAspect] is that constant (the
/// renderer passes the measured aspect, which is the same).
class SplitPairLayout {
  SplitPairLayout._({
    required this.canvasWidth,
    required this.canvasHeight,
    required this.blockLeft,
    required this.blockTop,
    required this.blockWidth,
    required this.blockHeight,
    required this.slant,
    required this.params,
    required this.seams,
    required this.flags,
  });

  static const double flagAspect = 4 / 3;

  /// Samples along the seam polyline.
  static const int seamSamples = 48;

  final double canvasWidth, canvasHeight;
  final double blockLeft, blockTop, blockWidth, blockHeight;

  /// The signed seam travel actually used (after the focus rule); the first
  /// seam's.
  final double slant;
  final SplitPair params;

  /// The K − 1 seams, left to right (one for two flags).
  final List<SplitSeamLine> seams;
  final List<SplitFlagPlacement> flags;

  /// Number of flags (regions).
  int get count => seams.length + 1;

  /// Lays out [recipe] (K ≥ 2 flags + `splitPair`) on a [w]×[h] canvas. Null
  /// when the recipe is not a split pair of at least two flags. [aspects]
  /// (one per flag) overrides [aspectA]/[aspectB]; missing ones are
  /// [flagAspect].
  static SplitPairLayout? of(DesignRecipe recipe, double w, double h,
      {double aspectA = flagAspect,
      double aspectB = flagAspect,
      List<double>? aspects}) {
    final p = recipe.splitPair;
    final codes = recipe.content.flags;
    if (p == null || codes.length < 2) return null;
    final k = codes.length;
    final asp = [
      for (var i = 0; i < k; i++)
        aspects != null && i < aspects.length
            ? aspects[i]
            : i == 0
                ? aspectA
                : i == 1
                    ? aspectB
                    : flagAspect,
    ];
    final foci = [for (final c in codes) FlagFocus.of(c.code)];

    double slant, blockAspect, position;
    List<SplitSeamLine> seams;
    if (k == 2) {
      // Two flags: the original rule, unchanged.
      final fa = foci[0], fb = foci[1];
      final aspectA = asp[0], aspectB = asp[1];
      // Focus rule: the top goes to the flag that needs it.
      const high = 0.45;
      final needA = _needsTop(fa, p.rotateFlags, high);
      final needB = _needsTop(fb, p.rotateFlags, high);
      slant = p.seam == SplitSeam.straight ? 0.0 : p.seamSlant;
      blockAspect = p.blockAspect;
      position = p.seamPosition;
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
      // A wide canton (an ensign's Union Jack) needs the block a little
      // wider to fit the top of its half.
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
      seams = [SplitSeamLine(position, slant, p.seamCurve)];
    } else {
      final many = _manySeams(p, foci, asp, recipe.seed);
      slant = many.slant;
      blockAspect = many.blockAspect;
      seams = many.seams;
      position = p.seamPosition;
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

    final layout = SplitPairLayout._(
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
        // Narrower channels as flags are added, so the block stays mostly
        // flag (owner, 2026-12-16): the pack's gap at two flags, 2 / K of it
        // above.
        seamGap: k > 2 ? p.seamGap * 2 / k : p.seamGap,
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
      seams: seams,
      flags: const [],
    );
    final flags = [
      for (var i = 0; i < k; i++)
        layout._place(i, codes[i].code, foci[i], asp[i]),
    ];
    return SplitPairLayout._(
      canvasWidth: w,
      canvasHeight: h,
      blockLeft: bl,
      blockTop: bt,
      blockWidth: bw,
      blockHeight: bh,
      slant: slant,
      params: layout.params,
      seams: seams,
      flags: flags,
    );
  }

  /// The seams for K > 2 flags (M238):
  ///  * every seam has the pack's shape (seam kind, curve, slant), so the
  ///    regions read as one cut repeated; the curtain's travel is scaled to
  ///    the strip width (2.4 / K of it) so an end strip never thins to a
  ///    sliver;
  ///  * seams are spread for a fair share each: a curtain's seam i sits at
  ///    i / K, a diagonal's where it leaves i / K of the block's area to its
  ///    left (its corner bands are triangles); [SplitPair.seamPosition]'s
  ///    offset from 0.5 shifts every seam by its share (2 / K of it);
  ///  * the focus rule reads the end flags: the top goes to the first or
  ///    last flag when only it has a canton; when both do (unturned), the
  ///    seams stand straight; else [SplitPair.seamFlip];
  ///  * a curtain's seams vary a little, deterministically from the seed
  ///    (position, travel, curve), so the cut looks hand-made; a variation
  ///    that would make any strip's narrowest point 10% narrower than the
  ///    even layout's is dropped;
  ///  * the block widens (up to 1.15 + 0.1 per extra flag) when a canton
  ///    flag's strip is too narrow for its canton, like the two-flag rule.
  static ({
    double slant,
    double blockAspect,
    List<SplitSeamLine> seams
  }) _manySeams(SplitPair p, List<FlagFocus> foci, List<double> asp, int seed) {
    final k = foci.length;
    const high = 0.45;
    final rot = p.rotateFlags;
    final needFirst = _needsTop(foci.first, rot, high);
    final needLast = _needsTop(foci.last, rot, high);
    final curtain = p.seam == SplitSeam.curtain;
    var slant = p.seam == SplitSeam.straight
        ? 0.0
        : curtain
            ? p.seamSlant * math.min(1.0, 2.4 / k)
            : p.seamSlant * math.min(1.0, 3 / k);
    if (needFirst && !needLast) {
      slant = slant.abs();
    } else if (needLast && !needFirst) {
      slant = -slant.abs();
    } else if (needFirst && needLast && !rot) {
      slant = 0;
    } else if (p.seamFlip) {
      slant = -slant;
    }
    final d = p.seamPosition - 0.5;
    final plain = <SplitSeamLine>[
      for (var i = 1; i < k; i++)
        SplitSeamLine(
          p.seam == SplitSeam.diagonal
              ? _equalArea(i / k + d * 2 / k, slant)
              : i / k + d * 2 / k,
          slant,
          p.seamCurve,
        ),
    ];
    var seams = plain;
    if (curtain && slant != 0) {
      final rng = DeterministicRng.stream(seed, 'splitSeams:$k');
      final varied = <SplitSeamLine>[
        for (final s in plain)
          SplitSeamLine(
            s.position + rng.nextRange(-1, 1) * 0.08 / k,
            s.slant * (1 + rng.nextRange(-1, 1) * 0.12),
            (s.curve + rng.nextRange(-1, 1) * 0.15).clamp(0.0, 2.0),
          ),
      ];
      if (_minShare(p.seam, varied) >= 0.9 * _minShare(p.seam, plain)) {
        seams = varied;
      }
    }

    // Wider blocks for more flags, so each strip still shows a good part of
    // its flag (a strip shows about blockAspect / (4/3 · K) of a flag).
    var blockAspect =
        math.max(p.blockAspect, (rot ? _rotAspectPer : _aspectPer) * k);
    if (!rot) {
      final cap = blockAspect + 0.15;
      for (var i = 0; i < k; i++) {
        if (!_needsTop(foci[i], rot, high)) continue;
        final e = foci[i].emblem!;
        var share = 1.0;
        for (var j = 0; j <= 10; j++) {
          final t = e.top + e.height * j / 10;
          final l = i == 0 ? 0.0 : _lineX(p.seam, seams[i - 1], t);
          final r = i == k - 1 ? 1.0 : _lineX(p.seam, seams[i], t);
          share = math.min(share, r.clamp(0.0, 1.0) - l.clamp(0.0, 1.0));
        }
        if (share > 0) {
          final want = e.width * asp[i] * 0.7 / share;
          blockAspect = math.max(blockAspect, math.min(want, cap));
        }
      }
    }
    return (slant: slant, blockAspect: blockAspect, seams: seams);
  }

  /// Block aspect per flag for K > 2 (unturned / turned flags).
  static const double _aspectPer = 0.3, _rotAspectPer = 0.2;

  static double _lineX(SplitSeam seam, SplitSeamLine s, double t) =>
      _seamX(seam, s.position, s.slant, s.curve, t);

  /// The narrowest any region gets (block-width fraction) along its height.
  static double _minShare(SplitSeam seam, List<SplitSeamLine> seams) {
    var v = double.infinity;
    for (var j = 0; j <= 24; j++) {
      final t = j / 24;
      var prev = 0.0;
      for (final s in seams) {
        final x = _lineX(seam, s, t).clamp(0.0, 1.0);
        v = math.min(v, x - prev);
        prev = x;
      }
      v = math.min(v, 1 - prev);
    }
    return v;
  }

  /// The mid-height x of a diagonal seam with travel [slant] that leaves
  /// [target] of the block's area to its left.
  static double _equalArea(double target, double slant) {
    double area(double pos) {
      const n = 96;
      var a = 0.0;
      for (var j = 0; j < n; j++) {
        final t = (j + 0.5) / n;
        a += (pos + slant * (0.5 - t)).clamp(0.0, 1.0);
      }
      return a / n;
    }

    var lo = -1.0, hi = 2.0;
    for (var i = 0; i < 40; i++) {
      final mid = (lo + hi) / 2;
      if (area(mid) < target) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return (lo + hi) / 2;
  }

  static bool _needsTop(FlagFocus f, bool rotated, double high) {
    final e = f.emblem;
    if (e == null) return false;
    if (rotated) return false;
    // A canton / hoist emblem sitting in the upper part of the flag.
    return f.focusY < high && e.height < 0.8;
  }

  /// The first seam's x (fraction of block width) at block height [t] (0 top
  /// … 1 bottom).
  double seamAt(double t) => seamXAt(0, t);

  /// Seam [i]'s x (fraction of block width) at block height [t].
  double seamXAt(int i, double t) {
    final s = seams[i];
    return _seamX(params.seam, s.position, s.slant, s.curve, t);
  }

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

  /// The first seam's polyline in canvas pixels, top to bottom.
  List<(double, double)> get seamPoints => seamPointsOf(0);

  /// Seam [i]'s polyline in canvas pixels, top to bottom.
  List<(double, double)> seamPointsOf(int i) => [
        for (var j = 0; j <= seamSamples; j++)
          (
            blockLeft + seamXAt(i, j / seamSamples) * blockWidth,
            blockTop + j / seamSamples * blockHeight,
          ),
      ];

  double _minSeam(int i) {
    var v = double.infinity;
    for (var j = 0; j <= seamSamples; j++) {
      v = math.min(v, seamXAt(i, j / seamSamples));
    }
    return v;
  }

  double _maxSeam(int i) {
    var v = -double.infinity;
    for (var j = 0; j <= seamSamples; j++) {
      v = math.max(v, seamXAt(i, j / seamSamples));
    }
    return v;
  }

  /// Half the explicit gap, in block-width fractions.
  double get _halfGap => params.seamGap / 2;

  /// Slot [slot]'s region of the block (canvas pixels). [gaps] (one per
  /// seam) overrides [gap], which overrides [SplitPair.seamGap].
  List<(double, double)> regionOf(int slot,
      {double gap = -1, List<double>? gaps}) {
    double hgOf(int i) =>
        gaps != null ? gaps[i] / 2 : (gap < 0 ? _halfGap : gap / 2);
    final bl = blockLeft, bt = blockTop, bw = blockWidth, bh = blockHeight;
    List<(double, double)> seam(int i) => [
          for (var j = 0; j <= seamSamples; j++)
            (j / seamSamples, seamXAt(i, j / seamSamples)),
        ];
    final last = seams.length;
    if (slot == 0) {
      final hg = hgOf(0);
      return [
        (bl, bt),
        for (final (t, x) in seam(0))
          (bl + (x - hg).clamp(0.0, 1.0) * bw, bt + t * bh),
        (bl, bt + bh),
      ];
    }
    if (slot == last) {
      final hg = hgOf(slot - 1);
      return [
        for (final (t, x) in seam(slot - 1))
          (bl + (x + hg).clamp(0.0, 1.0) * bw, bt + t * bh),
        (bl + bw, bt + bh),
        (bl + bw, bt),
      ];
    }
    final hl = hgOf(slot - 1), hr = hgOf(slot);
    return [
      for (final (t, x) in seam(slot - 1))
        (bl + (x + hl).clamp(0.0, 1.0) * bw, bt + t * bh),
      for (final (t, x) in seam(slot).reversed)
        (bl + (x - hr).clamp(0.0, 1.0) * bw, bt + t * bh),
    ];
  }

  SplitFlagPlacement _place(int slot, String code, FlagFocus f, double aspect) {
    final rot = params.rotateFlags;
    final last = seams.length;
    // Turned flags: the hoist goes to the end of the block where this region
    // is widest when the flag's emblem sits at the hoist (a canton, a hoist
    // triangle); otherwise clockwise, the hoist at the top.
    final hoistEmblem = f.emblem != null && f.focusX < 0.45;
    final topWide = slot == 0
        ? seams[0].slant > 0
        : slot == last
            ? seams[slot - 1].slant < 0
            : _width(slot, 0.1) > _width(slot, 0.9) + 1e-9;
    final ccw = rot && hoistEmblem && !topWide;
    // Drawn size in "units" before scaling: unrotated r×1, rotated 1×r.
    final w0 = rot ? 1.0 : aspect, h0 = rot ? aspect : 1.0;
    final bl = blockLeft, bt = blockTop, bw = blockWidth, bh = blockHeight;
    final hg = _halfGap;
    // Horizontal extent the flag must cover (canvas px).
    final c0 =
        slot == 0 ? bl : bl + (_minSeam(slot - 1) + hg).clamp(0.0, 1.0) * bw;
    final c1 = slot == last
        ? bl + bw
        : bl + (_maxSeam(slot) - hg).clamp(0.0, 1.0) * bw;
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

    // The region's horizontal span (canvas px) at block height t.
    (double, double) spanAt(double t) {
      final l = slot == 0
          ? bl
          : bl + (seamXAt(slot - 1, t) + hg).clamp(0.0, 1.0) * bw;
      final r = slot == last
          ? bl + bw
          : bl + (seamXAt(slot, t) - hg).clamp(0.0, 1.0) * bw;
      return (l, r);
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

    // Share of the protected box inside the region, averaged over its rows.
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
    //    renderer extends an opaque flag's edge into the rest of the region.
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
    // Three or more flags: a narrow strip can't hold a whole emblem, and a
    // shrunk flag leaves bare garment in the middle of the block; every flag
    // keeps covering its region, placed to show the most of its emblem.
    // A larger flag, slid both ways, can bring the emblem into a slanted
    // region (a turned canton in a diagonal band); taken only when it shows
    // clearly more of it.
    if (seams.length > 1) {
      var bs = s, bl0 = bestCovered, bt0 = top, bv = bestCoveredVis;
      for (final grow in const [1.25, 1.5, 1.8]) {
        final sc = s * grow, dwc = sc * w0, dhc = sc * h0;
        final l0 = math.min(c1 - dwc, c0), l1 = math.max(c1 - dwc, c0);
        final t0 = math.min(bt + bh - dhc, bt),
            t1 = math.max(bt + bh - dhc, bt);
        for (var i = 0; i <= 24; i++) {
          for (var j = 0; j <= 12; j++) {
            final l = l0 + (l1 - l0) * i / 24, tp = t0 + (t1 - t0) * j / 12;
            final v = visible(l, tp, dwc, dhc);
            if (v > bv + 0.05) {
              (bs, bl0, bt0, bv) = (sc, l, tp, v);
            }
          }
        }
      }
      s = bs;
      dw = s * w0;
      dh = s * h0;
      top = bt0;
      return at(bl0);
    }

    // 3. Too wide for the region (Switzerland's cross, Nepal's pennant):
    //    shrink the flag until the box fits the narrowest of its rows. The
    //    box's height is tried along the block (a diagonal region is much
    //    wider at one end), keeping the placement that allows the largest
    //    flag; rows are re-measured at the new size (they move as it shrinks).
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

  /// A middle region's width (block-width fraction) at block height [t].
  double _width(int slot, double t) =>
      seamXAt(slot, t).clamp(0.0, 1.0) - seamXAt(slot - 1, t).clamp(0.0, 1.0);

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
