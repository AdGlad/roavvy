import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:design_forge/design_forge.dart';

import 'render_stage.dart';

/// Paints every flag of the recipe in a grid that wraps onto new rows when
/// the recipe asks for it ([DesignRecipe.flagGrid], the Flag Grid
/// signature, M244); a no-op otherwise. Replaces whatever the composition
/// drew. Geometry comes from [FlagGridLayout].
class FlagGridStage extends RenderStage {
  const FlagGridStage();

  @override
  String get id => 'flagGrid';

  /// The hairline colour: a neutral grey that reads on white and black.
  static const ui.Color outlineColour = ui.Color(0x80808080);

  @override
  Future<void> apply(DesignRecipe recipe, RenderContext ctx) async {
    final g = recipe.flagGrid;
    if (g == null || recipe.content.flags.isEmpty) return;
    final layout = FlagGridLayout.compute(g,
        width: ctx.width.toDouble(),
        height: ctx.height.toDouble(),
        codes: [for (final f in recipe.content.flags) f.code],
        seed: recipe.seed);

    // Each flag at about its drawn size (its own aspect when [contain]).
    final images = <ui.Image>[];
    final shaped = <bool>[];
    for (final c in layout.cells) {
      final img = await ctx.assets.resolveFlag(c.code,
          width: c.width.round().clamp(16, 4096),
          height: c.height.round().clamp(16, 4096));
      images.add(img);
      shaped.add(await _isShaped(img));
    }

    ctx.artwork = await ctx.rasterise((canvas) {
      final paint = ui.Paint()
        ..filterQuality = ui.FilterQuality.high
        ..isAntiAlias = true;
      for (var i = 0; i < layout.cells.length; i++) {
        final c = layout.cells[i];
        final img = images[i];
        final cell = ui.Rect.fromLTWH(c.left, c.top, c.width, c.height);
        final dest = g.contain ? _contain(img, cell) : cell;
        final src = g.contain
            ? ui.Rect.fromLTWH(
                0, 0, img.width.toDouble(), img.height.toDouble())
            : _coverSource(img, cell);
        final r = g.cornerRadius *
            math.min(dest.width, dest.height).clamp(0.0, double.infinity);
        final rrect = ui.RRect.fromRectAndRadius(dest, ui.Radius.circular(r));

        canvas.save();
        if (c.rotationDeg != 0) {
          canvas
            ..translate(c.centreX, c.centreY)
            ..rotate(c.rotationDeg * math.pi / 180)
            ..translate(-c.centreX, -c.centreY);
        }
        // A pennant (Nepal) is drawn bare: no rounded box, no outline, so
        // its see-through part stays shirt.
        if (shaped[i]) {
          canvas.drawImageRect(img, src, dest, paint);
          canvas.restore();
          continue;
        }
        canvas.save();
        canvas.clipRRect(rrect);
        canvas.drawImageRect(img, src, dest, paint);
        canvas.restore();
        if (g.outline > 0) {
          canvas.drawRRect(
              rrect,
              ui.Paint()
                ..style = ui.PaintingStyle.stroke
                ..strokeWidth = math.max(1.0, g.outline * c.height)
                ..color = outlineColour
                ..isAntiAlias = true);
        }
        canvas.restore();
      }
    });
  }

  /// True when more than 2% of [img] is see-through (a pennant, not a
  /// rectangle).
  static Future<bool> _isShaped(ui.Image img) async {
    final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return false;
    final px = data.buffer.asUint8List();
    var clear = 0, total = 0;
    for (var i = 3; i < px.length; i += 4 * 7) {
      total++;
      if (px[i] < 128) clear++;
    }
    return total > 0 && clear / total > 0.02;
  }

  /// The largest rect with [img]'s aspect, centred in [cell].
  static ui.Rect _contain(ui.Image img, ui.Rect cell) {
    final a = img.width / img.height;
    var w = cell.width, h = cell.width / a;
    if (h > cell.height) {
      h = cell.height;
      w = h * a;
    }
    return ui.Rect.fromCenter(center: cell.center, width: w, height: h);
  }

  /// The centred part of [img] with [cell]'s aspect (cover crop).
  static ui.Rect _coverSource(ui.Image img, ui.Rect cell) {
    final iw = img.width.toDouble(), ih = img.height.toDouble();
    final a = cell.width / cell.height;
    var w = iw, h = iw / a;
    if (h > ih) {
      h = ih;
      w = h * a;
    }
    return ui.Rect.fromLTWH((iw - w) / 2, (ih - h) / 2, w, h);
  }
}
