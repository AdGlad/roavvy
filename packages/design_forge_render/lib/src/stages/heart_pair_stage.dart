import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:design_forge/design_forge.dart';

import '../geometry/brush_edge.dart';
import 'render_stage.dart';

/// Paints two flags into brushed hearts when the recipe asks for it
/// ([DesignRecipe.heartPair]); a no-op otherwise. Replaces whatever the
/// composition drew (like the Brush Flag stage).
///
/// * Shared Heart (M210): one heart, A in the left lobe, B in the right,
///   meeting along the layout's seam; K countries cut it into K slices
///   (M239).
/// * Twin Hearts (M211): two hearts side by side, tilted toward each other;
///   K countries make K hearts in one or two rows (M239).
///
/// Each heart is a [BrushEdge.paintHatch] mask (scribbled stroke ends
/// spilling past the outline) filled with its flag. The flag is fitted by
/// [HeartPairLayout] and its edge pixels are extended past the flag, so a
/// spilled stroke carries the colour next to it. [BrushEdge.paintScratches]
/// distresses the result.
class HeartPairStage extends RenderStage {
  const HeartPairStage();

  @override
  String get id => 'heartPair';

  @override
  Future<void> apply(DesignRecipe recipe, RenderContext ctx) async {
    final p = recipe.heartPair;
    final flags = recipe.content.flags;
    if (p == null || flags.length < 2) return;
    // Every flag (M239): K slices of one heart, or K hearts.
    final layout = HeartPairLayout.computeAll(p,
        width: ctx.width.toDouble(),
        height: ctx.height.toDouble(),
        codes: [for (final f in flags) f.code]);
    ctx.artwork = await paintHearts(
      ctx,
      layout.slots,
      seed: DeterministicRng.hashString('heartPair:${recipe.seed}'),
      // A shared heart's two halves share one set of strokes and scratches.
      sharedStrokes: !p.isTwin,
      hatchAngle: p.hatchAngle,
      hatchWidth: p.hatchWidth,
      spill: p.spill,
      tails: p.tails,
      streaks: p.streaks,
      frayed: p.frayed,
      crossHatch: p.crossHatch,
      scratches: p.scratches,
    );
  }

  /// Paints [slots] (from [HeartPairLayout] or `HeartWallLayout`) as brushed
  /// hearts filled with their flags, onto a transparent canvas the size of
  /// [ctx]. [sharedStrokes]: all slots share one heart (a shared heart's
  /// halves) — one set of strokes and scratches, B clipped to its region.
  /// Otherwise each heart gets its own strokes (seeded per slot).
  static Future<ui.Image> paintHearts(
    RenderContext ctx,
    List<HeartSlot> slots, {
    required int seed,
    bool sharedStrokes = false,
    required double hatchAngle,
    required double hatchWidth,
    required double spill,
    required double tails,
    required double streaks,
    required bool frayed,
    double crossHatch = 0,
    required double scratches,
  }) async {
    final w = ctx.width.toDouble(), h = ctx.height.toDouble();
    final images = <ui.Image>[];
    final shaped = <bool>[];
    for (final s in slots) {
      final img = await ctx.assets.resolveFlag(s.code,
          width: s.flagDest.width.round().clamp(16, 4096),
          height: s.flagDest.height.round().clamp(16, 4096));
      final isShaped = await _isShaped(img);
      shaped.add(isShaped);
      // Edge colours are extended past the flag, so trim the raster's rim
      // first (some flag art has a thin white margin baked in, e.g. Panama).
      images.add(isShaped ? img : await _trim(img));
    }
    final full = ui.Rect.fromLTWH(0, 0, w, h);

    return ctx.rasterise((canvas) {
      canvas.saveLayer(full, ui.Paint());
      for (var i = 0; i < slots.length; i++) {
        final s = slots[i];
        final heart = _path(s.heart);
        final unit = math.max(s.heartBox.width, s.heartBox.height);
        final strokeSeed = sharedStrokes ? seed : seed ^ (0x9E37 * (i + 1));
        canvas.save();
        _turn(canvas, s);
        canvas.saveLayer(full, ui.Paint());
        BrushEdge.paintHatch(canvas, heart,
            angleDeg: hatchAngle,
            width: hatchWidth * unit,
            spill: spill,
            tails: tails,
            streaks: streaks,
            frayed: frayed,
            seed: strokeSeed);
        if (crossHatch > 0) {
          BrushEdge.paintHatch(canvas, heart,
              angleDeg: hatchAngle + 70,
              width: hatchWidth * unit,
              spill: spill * crossHatch,
              tails: tails,
              streaks: 0,
              frayed: frayed,
              seed: strokeSeed ^ 0xC055);
        }
        canvas.saveLayer(full, ui.Paint()..blendMode = ui.BlendMode.srcIn);
        // A is painted across the whole heart and each later slot over its
        // side of the seam before it, so no seam shows a hairline gap.
        final region = s.region;
        if (region != null && i > 0) canvas.clipPath(_path(region));
        _paintFlag(canvas, images[i], s, unit, backed: shaped[i]);
        canvas.restore();
        canvas.restore();
        canvas.restore();
      }
      // Scratches over the paint.
      for (var i = 0; i < slots.length; i++) {
        if (sharedStrokes && i > 0) break;
        final s = slots[i];
        canvas.save();
        _turn(canvas, s);
        BrushEdge.paintScratches(canvas, _path(s.heart),
            angleDeg: hatchAngle,
            amount: scratches,
            seed: seed ^ (0x51C7 * (i + 1)));
        canvas.restore();
      }
      canvas.restore();
    });
  }

  /// Rotates [canvas] about the slot's pivot.
  static void _turn(ui.Canvas canvas, HeartSlot s) {
    if (s.rotationDeg == 0) return;
    final (px, py) = s.pivot;
    canvas
      ..translate(px, py)
      ..rotate(s.rotationDeg * math.pi / 180)
      ..translate(-px, -py);
  }

  /// The flag drawn into its fitted box, edge pixels extended outward. A
  /// non-rectangular flag ([backed], Nepal's pennant) sits on white, so the
  /// heart stays a heart.
  static void _paintFlag(
      ui.Canvas canvas, ui.Image img, HeartSlot s, double unit,
      {bool backed = false}) {
    final d = s.flagDest;
    final area = s.heartBox.inflate(unit * 0.35);
    final rect = ui.Rect.fromLTWH(area.left, area.top, area.width, area.height);
    if (backed) {
      canvas.drawRect(rect, ui.Paint()..color = const ui.Color(0xFFFFFFFF));
    }
    final m = Float64List(16)
      ..[0] = d.width / img.width
      ..[5] = d.height / img.height
      ..[10] = 1
      ..[12] = d.left
      ..[13] = d.top
      ..[15] = 1;
    canvas.drawRect(
        rect,
        ui.Paint()
          ..shader = ui.ImageShader(
              img, ui.TileMode.clamp, ui.TileMode.clamp, m,
              filterQuality: ui.FilterQuality.high));
  }

  /// [img] without a 1.5% rim (at least 2 px) on every side.
  static Future<ui.Image> _trim(ui.Image img) {
    final ix = math.max(2.0, img.width * 0.015);
    final iy = math.max(2.0, img.height * 0.015);
    final w = math.max(1, (img.width - 2 * ix).round());
    final h = math.max(1, (img.height - 2 * iy).round());
    final rec = ui.PictureRecorder();
    ui.Canvas(rec).drawImageRect(
        img,
        ui.Rect.fromLTWH(ix, iy, img.width - 2 * ix, img.height - 2 * iy),
        ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
        ui.Paint()..filterQuality = ui.FilterQuality.high);
    return rec.endRecording().toImage(w, h);
  }

  /// True when more than 2% of [img] is see-through (a pennant, not a
  /// rectangle).
  static Future<bool> _isShaped(ui.Image img) async {
    final data =
        await img.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    final px = data!.buffer.asUint8List();
    var clear = 0, total = 0;
    for (var i = 3; i < px.length; i += 4 * 7) {
      total++;
      if (px[i] < 128) clear++;
    }
    return total > 0 && clear * 50 > total;
  }

  static ui.Path _path(List<(double, double)> pts) {
    final path = ui.Path();
    for (var i = 0; i < pts.length; i++) {
      final (x, y) = pts[i];
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    return path..close();
  }
}
