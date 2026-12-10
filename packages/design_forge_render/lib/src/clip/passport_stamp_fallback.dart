import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:design_forge/design_forge.dart' show countryDisplayName;

import '../asset_resolver.dart';
import 'passport_layout.dart';
import 'shape_geometry.dart';

/// Built-in passport-stamp artwork, drawn from procedural geometry + text — no
/// bundled assets, no IO, fully deterministic.
///
/// This is the Passport family's floor: when a host ships no real stamp PNGs (or
/// has none for the selected countries), a Passport design still renders as
/// passport stamps rather than degrading into a plain flag print. Arrivals get
/// the serrated border block (`entryStamp`), departures the round rubber seal
/// (`passportStamp`), each carrying its country code and the trip date — the
/// same entry/exit + date semantics the real stamp artwork uses.
///
/// The output is an **alpha mask** (opaque ink on transparent) laid out by the
/// same [PassportLayout] as `SvgFlagResolver.resolvePassportCollage`, so the
/// artwork below shows through the stamps.
class PassportStampFallback {
  const PassportStampFallback._();

  static const _ink = ui.Color(0xFFFFFFFF);

  /// A [width]×[height] mask of [stamps] laid out by [PassportLayout] — the
  /// same shuffle, grid, jitter and uniform ink height as the real-stamp
  /// collage (M261). [seed] fixes the layout, [scatter] (0…1) the jitter
  /// within each grid cell, and [stampScale] scales every stamp alike.
  static Future<ui.Image> build(
    List<PassportStampRef> stamps, {
    required int width,
    required int height,
    int seed = 0,
    double scatter = 0.5,
    double stampScale = 1.0,
  }) async {
    final plan = PassportLayout.plan(stamps,
        width: width,
        height: height,
        seed: seed,
        scatter: scatter,
        stampScale: stampScale);
    final images = <ui.Image>[
      for (final ref in plan.stamps)
        await single(ref, plan.inkHeight, maxWidth: plan.maxWidth),
    ];
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    for (var i = 0; i < images.length; i++) {
      final img = images[i];
      final slot = plan.slots[i];
      final c = plan.centreFor(
          slot, ui.Size(img.width.toDouble(), img.height.toDouble()));
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(slot.rotationDeg * math.pi / 180);
      canvas.drawImage(img, ui.Offset(-img.width / 2, -img.height / 2),
          ui.Paint()..filterQuality = ui.FilterQuality.medium);
      canvas.restore();
    }
    final out = await recorder.endRecording().toImage(width, height);
    for (final img in images) {
      img.dispose();
    }
    return out;
  }

  /// One built-in stamp as a white-on-transparent mask whose ink is
  /// [inkHeight] tall (M261: the same rule as a real stamp, so a missing PNG
  /// is stood in for at the same size). A very wide stamp is limited to
  /// [maxWidth]. The image is exactly the stamp's ink box.
  static Future<ui.Image> single(PassportStampRef ref, double inkHeight,
      {double? maxWidth}) {
    const unit = 100.0;
    final bounds = _inkBounds(ref, unit);
    final box = PassportLayout.fit(
        bounds.size, inkHeight, maxWidth ?? double.infinity);
    final k = box.height / bounds.height;
    final w = math.max(1, box.width.ceil());
    final h = math.max(1, box.height.ceil());
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.translate(w / 2, h / 2);
    canvas.translate(-bounds.center.dx * k, -bounds.center.dy * k);
    _drawStamp(canvas, ref, unit * k);
    return recorder.endRecording().toImage(w, h);
  }

  /// The ink box of a stamp drawn by [_drawStamp] at [size], around the origin.
  static ui.Rect _inkBounds(PassportStampRef ref, double size) {
    final exit = _isExit(ref);
    final path = _outline(ref, size);
    final r = path?.getBounds() ??
        ui.Rect.fromCenter(
            center: ui.Offset.zero,
            width: size,
            height: exit ? size : size * 0.68);
    return r.inflate(size * 0.035 / 2);
  }

  static bool _isExit(PassportStampRef ref) =>
      ref.slug.toLowerCase().endsWith('_exit');

  static ui.Path? _outline(PassportStampRef ref, double size) {
    final exit = _isExit(ref);
    final rect = exit
        ? ui.Rect.fromCenter(center: ui.Offset.zero, width: size, height: size)
        : ui.Rect.fromCenter(
            center: ui.Offset.zero, width: size, height: size * 0.68);
    return ShapeGeometry.build(exit ? 'passportStamp' : 'entryStamp', rect, 0);
  }

  /// One stamp centred on the canvas origin, fitting a [size]² box.
  static void _drawStamp(ui.Canvas canvas, PassportStampRef ref, double size) {
    final exit = _isExit(ref);
    final cc = ref.slug.split('_').first.toUpperCase();
    final stroke = ui.Paint()
      ..color = _ink
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = size * 0.035
      ..isAntiAlias = true;

    // Departures are the round rubber seal, arrivals the serrated border block —
    // so entry and exit stay visually distinct, as on the real stamps.
    final path = _outline(ref, size);
    if (path != null) canvas.drawPath(path, stroke);

    // Inner keyline, as on a real stamp.
    final inner = exit
        ? ui.Rect.fromCenter(
            center: ui.Offset.zero, width: size * 0.78, height: size * 0.78)
        : ui.Rect.fromCenter(
            center: ui.Offset.zero, width: size * 0.86, height: size * 0.5);
    if (exit) {
      canvas.drawCircle(
          ui.Offset.zero, inner.width / 2, stroke..strokeWidth = size * 0.022);
    } else {
      canvas.drawRect(inner, stroke..strokeWidth = size * 0.022);
    }

    final label = exit ? 'DEPARTURE' : 'ARRIVAL';
    // The country's name, as on a real stamp, not its ISO code (M263).
    _text(canvas, countryDisplayName(cc).toUpperCase(), size * 0.16,
        ui.Offset(0, -size * 0.13),
        maxWidth: size * (exit ? 0.64 : 0.78));
    _text(canvas, label, size * 0.075, ui.Offset(0, size * 0.02));
    final date = ref.date?.trim();
    if (date != null && date.isNotEmpty) {
      _text(canvas, date, size * 0.095, ui.Offset(0, size * 0.13));
    }
  }

  /// Draw [text] centred at [centre] at [fontSize], smaller if it would be
  /// wider than [maxWidth].
  static void _text(
      ui.Canvas canvas, String text, double fontSize, ui.Offset centre,
      {double maxWidth = double.infinity}) {
    final para = (ui.ParagraphBuilder(ui.ParagraphStyle(
      textAlign: ui.TextAlign.left,
      fontSize: fontSize,
      fontWeight: ui.FontWeight.w800,
    ))
          ..pushStyle(ui.TextStyle(color: _ink, letterSpacing: fontSize * 0.08))
          ..addText(text))
        .build()
      ..layout(const ui.ParagraphConstraints(width: 100000));
    final w = para.longestLine <= 0 ? para.maxIntrinsicWidth : para.longestLine;
    final k = w > maxWidth ? maxWidth / w : 1.0;
    canvas.save();
    canvas.translate(centre.dx, centre.dy);
    canvas.scale(k);
    canvas.drawParagraph(para, ui.Offset(-w / 2, -para.height / 2));
    canvas.restore();
  }
}
