import 'dart:math' as math;

import '../geo/flag_focus.dart';
import '../recipe/design_recipe.dart';
import 'heart_pair_layout.dart';
import '../recipe/split_pair.dart';

/// The part of one flag a two-country design shows (ADR-185 §4), in the
/// flag's own normalised space (see [FlagBox]).
///
/// [visible] bounds what is shown. [polygon], when given, is the exact shown
/// region (e.g. one side of a diagonal seam), also in flag space; the box
/// then only bounds it.
class FlagCrop {
  const FlagCrop({
    required this.slot,
    required this.code,
    required this.visible,
    this.polygon,
  });

  /// 0 = country A (left/top), 1 = country B.
  final int slot;
  final String code;
  final FlagBox visible;
  final List<(double, double)>? polygon;

  FlagFocus get focus => FlagFocus.of(code);

  /// Fraction (0..1) of the flag's emblem this crop keeps visible; 1 when
  /// the flag has no emblem.
  double get emblemVisible {
    final e = focus.emblem;
    if (e == null) return 1;
    final poly = polygon;
    if (poly == null) return focus.visibleFraction(visible);
    // Sample the emblem box on a grid and count points inside the polygon.
    const n = 24;
    var inside = 0;
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        final x = e.left + e.width * (i + 0.5) / n;
        final y = e.top + e.height * (j + 0.5) / n;
        if (visible.contains(x, y) && pointInPolygon(x, y, poly)) inside++;
      }
    }
    return inside / (n * n);
  }

  /// Even-odd point-in-polygon test.
  static bool pointInPolygon(double x, double y, List<(double, double)> poly) {
    var inside = false;
    for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
      final (xi, yi) = poly[i];
      final (xj, yj) = poly[j];
      if ((yi > y) != (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi) {
        inside = !inside;
      }
    }
    return inside;
  }
}

/// The line where the two flags of a pair design meet, in the artwork's
/// normalised space ((0,0) top-left, (1,1) bottom-right of the render).
class PairSeam {
  const PairSeam(this.points, {this.gap = 0});

  /// A straight vertical seam at x = [x].
  factory PairSeam.vertical(double x) => PairSeam([(x, 0), (x, 1)]);

  /// The seam as a polyline, top to bottom (at least two points).
  final List<(double, double)> points;

  /// Width of the garment-colour channel along the seam (fraction of the
  /// artwork width); > 0 means the seam is drawn, so flags never touch.
  final double gap;

  /// The seam's x at height [y] (linear between points; clamped).
  double xAt(double y) {
    if (points.length < 2) return points.isEmpty ? 0.5 : points.first.$1;
    for (var i = 0; i < points.length - 1; i++) {
      final (x0, y0) = points[i];
      final (x1, y1) = points[i + 1];
      if (y >= y0 && y <= y1) {
        final t = y1 == y0 ? 0.0 : (y - y0) / (y1 - y0);
        return x0 + (x1 - x0) * t;
      }
    }
    return y < points.first.$2 ? points.first.$1 : points.last.$1;
  }
}

/// One country's part of a group design (M240), in the artwork's normalised
/// space: the points inside EVERY polygon of [clips] (e.g. a shared heart's
/// outline and the slice's side of its seams).
class GroupRegion {
  const GroupRegion({
    required this.slot,
    required this.code,
    required this.clips,
  });

  final int slot;
  final String code;
  final List<List<(double, double)>> clips;

  /// The x-intervals of the region on the horizontal line at [y], sorted.
  List<(double, double)> intervalsAt(double y) {
    List<(double, double)>? acc;
    for (final poly in clips) {
      final xs = <double>[];
      for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
        final (xi, yi) = poly[i];
        final (xj, yj) = poly[j];
        if ((yi > y) != (yj > y)) {
          xs.add((xj - xi) * (y - yi) / (yj - yi) + xi);
        }
      }
      xs.sort();
      final spans = <(double, double)>[
        for (var k = 0; k + 1 < xs.length; k += 2) (xs[k], xs[k + 1]),
      ];
      acc = acc == null ? spans : _intersect(acc, spans);
      if (acc.isEmpty) return const [];
    }
    return acc ?? const [];
  }

  /// Whether ([x], [y]) is inside the region.
  bool contains(double x, double y) {
    for (final (a, b) in intervalsAt(y)) {
      if (x >= a && x < b) return true;
    }
    return false;
  }

  static List<(double, double)> _intersect(
      List<(double, double)> a, List<(double, double)> b) {
    final out = <(double, double)>[];
    var i = 0, j = 0;
    while (i < a.length && j < b.length) {
      final lo = math.max(a[i].$1, b[j].$1);
      final hi = math.min(a[i].$2, b[j].$2);
      if (hi > lo) out.add((lo, hi));
      if (a[i].$2 < b[j].$2) {
        i++;
      } else {
        j++;
      }
    }
    return out;
  }
}

/// What a pair composition reports about its geometry so pair QA can check
/// it (ADR-185 §4): which part of each flag is shown, and where the seam is.
///
/// Geometry is derived from the recipe alone — pure, no rendering — so the
/// same recipe always reports the same crops. A composition that lays out two
/// flags adds its family to [of]; until then QA falls back to a vertical seam
/// through the middle and skips the emblem check.
///
/// Group designs (K ≥ 3 countries, M240) also report one [GroupRegion] per
/// country ([regions]) and the K − 1 seams between neighbours ([seams]);
/// [seam] is then the first of them.
class PairGeometry {
  const PairGeometry({
    required this.crops,
    this.seam,
    this.allSeams,
    this.regions,
  });

  final List<FlagCrop> crops;
  final PairSeam? seam;

  /// Every seam, left to right (K − 1 for K regions); null = just [seam].
  final List<PairSeam>? allSeams;

  /// Each country's region in artwork space, in list order; null when the
  /// composition does not report them (then QA splits by [seams]).
  final List<GroupRegion>? regions;

  /// The seams between neighbouring regions, left to right.
  List<PairSeam> get seams => allSeams ?? [if (seam != null) seam!];

  /// How many countries the geometry lays out.
  int get count => regions?.length ?? crops.length;

  /// The geometry [recipe] draws, or null when its composition does not
  /// report one (single-flag designs, and pair compositions not yet wired).
  static PairGeometry? of(DesignRecipe recipe) {
    // Shared Heart / Twin Hearts (M210/M211).
    final hearts = HeartPairLayout.ofRecipe(recipe);
    if (hearts != null) {
      if (hearts.slots.length > 2) return _heartGroup(hearts, recipe);
      return hearts.toPairGeometry(scale: recipe.composition.sizeClass.scale);
    }
    return switch (recipe.composition.family) {
      DesignFamily.splitPair => _splitPair(recipe),
      _ => null,
    };
  }

  /// The seams between neighbouring [regions] (i and i + 1), traced row by
  /// row: where region i + 1 begins (the later flag is drawn over the one
  /// before), or the middle of the channel when they never touch. A pair of
  /// neighbours that share no row (e.g. the end of one row of hearts and the
  /// start of the next) has no seam.
  static List<PairSeam> seamsFromRegions(List<GroupRegion> regions,
      {int rows = 200}) {
    final seams = <PairSeam>[];
    for (var i = 0; i + 1 < regions.length; i++) {
      final pts = <(double, double)>[];
      var minGap = double.infinity;
      for (var r = 0; r < rows; r++) {
        final y = (r + 0.5) / rows;
        final a = regions[i].intervalsAt(y);
        final b = regions[i + 1].intervalsAt(y);
        if (a.isEmpty || b.isEmpty) continue;
        final aMax = a.last.$2, bMin = b.first.$1;
        final g = bMin - aMax;
        pts.add((g > 0 ? (aMax + bMin) / 2 : bMin, y));
        minGap = math.min(minGap, math.max(0, g));
      }
      if (pts.length < 2) continue;
      seams.add(PairSeam(pts, gap: minGap > 0.002 ? minGap : 0));
    }
    return seams;
  }

  /// A group geometry from per-country regions: crops as given, seams traced
  /// from the regions.
  static PairGeometry group(List<FlagCrop> crops, List<GroupRegion> regions) {
    final seams = seamsFromRegions(regions);
    return PairGeometry(
      crops: crops,
      seam: seams.isEmpty ? null : seams.first,
      allSeams: seams,
      regions: regions,
    );
  }

  /// Shared Heart / Twin Hearts with three or more slots (M239). Each region
  /// is the slot's heart (turned about its pivot) cut by its slice.
  // TODO(M239): use the layout's own K − 1 seam polylines once
  // HeartPairLayout exposes them; until then they are traced from the slots.
  static PairGeometry _heartGroup(HeartPairLayout l, DesignRecipe recipe) {
    final scale = recipe.composition.sizeClass.scale;
    (double, double) norm((double, double) p) => (
          0.5 + (p.$1 / l.width - 0.5) * scale,
          0.5 + (p.$2 / l.height - 0.5) * scale,
        );
    List<(double, double)> place(List<(double, double)> poly, HeartSlot s) {
      final a = s.rotationDeg * math.pi / 180;
      final c = math.cos(a), sn = math.sin(a);
      final (px, py) = s.pivot;
      return [
        for (final (x, y) in poly)
          norm((
            px + (x - px) * c - (y - py) * sn,
            py + (x - px) * sn + (y - py) * c
          )),
      ];
    }

    return group(
      [for (final s in l.slots) s.crop()],
      [
        for (final s in l.slots)
          GroupRegion(slot: s.slot, code: s.code, clips: [
            place(s.heart, s),
            if (s.region != null) place(s.region!, s),
          ]),
      ],
    );
  }

  /// [SplitPairLayout] on a unit-height canvas of the recipe's shape. Only
  /// unrotated designs report (a turned design's seam is not vertical-ish).
  static PairGeometry? _splitPair(DesignRecipe recipe) {
    if (recipe.composition.rotation != 0) return null;
    final aspect = canvasAspectOf(recipe.composition.canvasOrientation);
    final layout = SplitPairLayout.of(recipe, aspect * 1000, 1000);
    if (layout == null) return null;
    final scale = recipe.composition.sizeClass.scale;
    if (layout.flags.length > 2) {
      // TODO(M238): use the layout's own K − 1 seams (and their gaps) once
      // SplitPairLayout exposes them; until then they are traced from the
      // flags' regions.
      (double, double) n((double, double) p) => (
            0.5 + (p.$1 / layout.canvasWidth - 0.5) * scale,
            0.5 + (p.$2 / layout.canvasHeight - 0.5) * scale,
          );
      return group(
        [for (final f in layout.flags) _crop(f)],
        [
          for (final f in layout.flags)
            GroupRegion(slot: f.slot, code: f.code, clips: [
              [for (final p in f.region) n(p)]
            ]),
        ],
      );
    }
    final seam = layout.renderSeam(scale);
    return PairGeometry(
      crops: [
        for (final f in layout.flags) _crop(f),
      ],
      seam: PairSeam(seam.seam, gap: seam.gap),
    );
  }

  static FlagCrop _crop(SplitFlagPlacement f) {
    final poly = f.flagPolygon;
    var l = double.infinity, t = double.infinity;
    var r = -double.infinity, b = -double.infinity;
    for (final (x, y) in poly) {
      if (x < l) l = x;
      if (x > r) r = x;
      if (y < t) t = y;
      if (y > b) b = y;
    }
    l = l.clamp(0.0, 1.0);
    t = t.clamp(0.0, 1.0);
    r = r.clamp(0.0, 1.0);
    b = b.clamp(0.0, 1.0);
    return FlagCrop(
      slot: f.slot,
      code: f.code,
      visible: FlagBox(l, t, r - l, b - t),
      polygon: poly,
    );
  }
}
