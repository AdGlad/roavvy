import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:design_forge/design_forge.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'asset_resolver.dart';
import 'clip/passport_layout.dart';
import 'clip/passport_stamp_fallback.dart';

/// Loads a string asset for a key (flag code / silhouette slug / outline id),
/// e.g. from disk or the asset bundle.
typedef SvgStringLookup = Future<String> Function(String key);

/// Loads raw bytes for a key (e.g. a PNG stamp), from disk or the asset bundle.
typedef AssetBytesLookup = Future<Uint8List> Function(String key);

/// An [AssetResolver] that rasterises flag SVGs (and, optionally, silhouette
/// SVGs used as clip masks) via `flutter_svg` — fully headless (no widget tree,
/// no `BuildContext`). Rasterised images are cached so batch/live renders don't
/// re-parse SVGs.
class SvgFlagResolver implements AssetResolver, ClipDetailResolver {
  SvgFlagResolver(
    this._flagLookup, {
    SvgStringLookup? silhouetteLookup,
    SvgStringLookup? countryOutlineLookup,
    SvgStringLookup? continentOutlineLookup,
    AssetBytesLookup? passportStampLookup,
    SvgStringLookup? passportMetaLookup,
    SvgStringLookup? countryDetailLookup,
  })  : _silhouetteLookup = silhouetteLookup,
        _countryDetailLookup = countryDetailLookup,
        _countryOutlineLookup = countryOutlineLookup,
        _continentOutlineLookup = continentOutlineLookup,
        _passportStampLookup = passportStampLookup,
        _passportMetaLookup = passportMetaLookup;

  final SvgStringLookup _flagLookup;
  final SvgStringLookup? _silhouetteLookup;

  /// Country detail lines (`country_detail/<cc>.json`: `{w, h, borders,
  /// rivers}`, same frame as the outline), M313.
  final SvgStringLookup? _countryDetailLookup;

  /// Whether a country's detail layer includes its state / province borders
  /// and rivers (off: the outline only).
  static const bool _countryInteriorLines = false;

  /// Returns a `{w,h,polys:[[[x,y]…]…]}` JSON string for a country/continent id.
  final SvgStringLookup? _countryOutlineLookup;
  final SvgStringLookup? _continentOutlineLookup;

  /// Returns raw PNG bytes for a real passport entry/exit stamp (ink on
  /// transparent) — its alpha is used directly as the clip mask.
  final AssetBytesLookup? _passportStampLookup;

  /// Returns the stamp's JSON metadata (date x/y/font, image w/h) so the trip
  /// date can be drawn at the right spot, matching the passport t-shirt.
  final SvgStringLookup? _passportMetaLookup;

  final Map<String, Future<ui.Image>> _flagCache = {};
  final Map<String, Future<ui.Image?>> _maskCache = {};

  @override
  Future<ui.Image> resolveFlag(
    String code, {
    required int width,
    required int height,
  }) {
    final key = '$code@${width}x$height';
    return _flagCache.putIfAbsent(
        key, () => _rasterFill(_flagLookup, code.toLowerCase(), width, height));
  }

  @override
  Future<ui.Image?> resolveClipMask(
    ClipShape shape,
    String? code, {
    required int width,
    required int height,
  }) {
    if (code == null) return Future.value(null);
    final key = '${shape.name}:$code@${width}x$height';

    final isSilhouette = shape == ClipShape.animalSilhouette ||
        shape == ClipShape.plantSilhouette ||
        shape == ClipShape.landmarkSilhouette;
    if (isSilhouette && _silhouetteLookup != null) {
      return _maskCache.putIfAbsent(
          key, () => _rasterContain(_silhouetteLookup!, code, width, height));
    }
    if (shape == ClipShape.countryOutline && _countryOutlineLookup != null) {
      return _maskCache.putIfAbsent(key,
          () => _rasterOutline(_countryOutlineLookup!, code, width, height));
    }
    if (shape == ClipShape.continentOutline &&
        _continentOutlineLookup != null) {
      return _maskCache.putIfAbsent(key,
          () => _rasterOutline(_continentOutlineLookup!, code, width, height));
    }
    if (shape == ClipShape.passportStampOutline &&
        _passportStampLookup != null) {
      // code may be `slug` or `slug|DATE` (real trip date, drawn on the stamp).
      final bar = code.indexOf('|');
      final slug = bar < 0 ? code : code.substring(0, bar);
      final date = bar < 0 ? null : code.substring(bar + 1);
      return _maskCache.putIfAbsent(
          key, () => _stampInk(slug, date, width, height));
    }
    return Future.value(null);
  }

  @override
  Future<ui.Image?> resolveClipDetail(
    ClipShape shape,
    String? code, {
    required int width,
    required int height,
  }) {
    if (code == null) return Future.value(null);
    final key = 'detail:${shape.name}:$code@${width}x$height';
    final isSilhouette = shape == ClipShape.animalSilhouette ||
        shape == ClipShape.plantSilhouette ||
        shape == ClipShape.landmarkSilhouette;
    if (isSilhouette && _silhouetteLookup != null) {
      // A line-art symbol's lines sit beside its mask as `<slug>.detail`,
      // traced on the same canvas, so the same contain-fit lines them up.
      return _maskCache.putIfAbsent(
          key,
          () => _rasterContain(
              _silhouetteLookup!, '$code.detail', width, height));
    }
    if (shape == ClipShape.countryOutline && _countryDetailLookup != null) {
      return _maskCache.putIfAbsent(
          key, () => _rasterCountryDetail(code, width, height));
    }
    return Future.value(null);
  }

  /// State / province borders and rivers as strokes, framed like
  /// [_rasterOutline] (same w/h, same 0.94 fit).
  Future<ui.Image?> _rasterCountryDetail(
      String code, int width, int height) async {
    Map<String, dynamic> data;
    try {
      data = jsonDecode(await _countryDetailLookup!(code.toLowerCase()))
          as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
    final w0 = (data['w'] as num?)?.toDouble() ?? 0;
    final h0 = (data['h'] as num?)?.toDouble() ?? 0;
    if (w0 <= 0 || h0 <= 0) return null;
    ui.Path lines(String field) {
      final path = ui.Path();
      for (final line in (data[field] as List? ?? const [])) {
        final pts = line as List;
        for (var i = 0; i < pts.length; i++) {
          final p = pts[i] as List;
          final x = (p[0] as num).toDouble(), y = (p[1] as num).toDouble();
          i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
        }
      }
      return path;
    }

    final borders = lines('borders'), rivers = lines('rivers');
    // The bold outer contour, like a line-art symbol's, from the outline file.
    final contour = ui.Path();
    if (_countryOutlineLookup != null) {
      try {
        final o = jsonDecode(await _countryOutlineLookup!(code.toLowerCase()))
            as Map<String, dynamic>;
        for (final poly in (o['polys'] as List? ?? const [])) {
          final pts = poly as List;
          for (var i = 0; i < pts.length; i++) {
            final p = pts[i] as List;
            final x = (p[0] as num).toDouble(), y = (p[1] as num).toDouble();
            i == 0 ? contour.moveTo(x, y) : contour.lineTo(x, y);
          }
          contour.close();
        }
      } catch (_) {}
    }
    return _record(width, height, (canvas) {
      final s = math.min(width / w0, height / h0) * 0.94;
      canvas.translate((width - w0 * s) / 2, (height - h0 * s) / 2);
      canvas.scale(s, s);
      // Line widths in output pixels, whatever the country's scale.
      final unit = math.min(width, height) / s;
      final paint = ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeCap = ui.StrokeCap.round
        ..strokeJoin = ui.StrokeJoin.round
        ..color = const ui.Color(0xFFFFFFFF)
        ..isAntiAlias = true;
      canvas.drawPath(contour, paint..strokeWidth = unit * 0.008);
      // Owner 2026-12-16: no interior lines on the country, just the bold
      // outline. The borders / rivers stay in the data for a later option.
      if (_countryInteriorLines) {
        canvas.drawPath(borders, paint..strokeWidth = unit * 0.0045);
        canvas.drawPath(rivers, paint..strokeWidth = unit * 0.0028);
      }
    });
  }

  Future<ui.Image?> _decodePng(AssetBytesLookup lookup, String key) async {
    try {
      final codec = await ui.instantiateImageCodec(await lookup(key));
      return (await codec.getNextFrame()).image;
    } catch (_) {
      return null;
    }
  }

  /// The real artwork for [slug], with the slug it was found under (M263).
  ///
  /// A country with artwork for only one direction uses that stamp for both:
  /// its own real stamp always beats the built-in one, which beside real
  /// stamps looks made up. Null only when the country has no artwork at all.
  Future<(String, ui.Image)?> _stampArt(String slug) async {
    final other = slug.endsWith('_entry')
        ? slug.replaceFirst(RegExp(r'_entry$'), '_exit')
        : slug.replaceFirst(RegExp(r'_exit$'), '_entry');
    for (final s in {slug, other}) {
      final image = await _decodePng(_passportStampLookup!, s);
      if (image != null) return (s, image);
    }
    return null;
  }

  /// The bounds of each stamp PNG's visible ink, by slug (M261: stamps are
  /// sized by their ink, not by their padded canvas).
  final Map<String, Future<ui.Rect?>> _trimCache = {};

  Future<ui.Rect?> _trim(String slug, ui.Image stamp) =>
      _trimCache.putIfAbsent(slug, () => PassportLayout.alphaBounds(stamp));

  Future<_StampDateSpec?> _dateSpec(String slug, String? date) async {
    if (date == null || date.trim().isEmpty || _passportMetaLookup == null) {
      return null;
    }
    try {
      return _StampDateSpec.parse(await _passportMetaLookup!(slug));
    } catch (_) {
      return null; // no date overlay
    }
  }

  /// Draw the [trim] part of [stamp] into [dst], plus the trip [date] at the
  /// metadata position (`middle`-anchored, in the PNG's image coordinates),
  /// so the alpha is exactly the stamp outline + date — no added border.
  void _drawInk(ui.Canvas canvas, ui.Image stamp, ui.Rect trim,
      _StampDateSpec? spec, String? date, ui.Rect dst) {
    final s = dst.width / trim.width;
    canvas.drawImageRect(
        stamp, trim, dst, ui.Paint()..filterQuality = ui.FilterQuality.medium);
    if (spec == null) return;
    final para = (ui.ParagraphBuilder(ui.ParagraphStyle(
      textAlign: ui.TextAlign.left,
      fontSize: spec.fontSize * s,
      fontWeight: _fontWeight(spec.fontWeight),
    ))
          ..pushStyle(ui.TextStyle(
              color: const ui.Color(0xFFFFFFFF),
              letterSpacing: spec.letterSpacing * s))
          ..addText(date!.trim()))
        .build()
      ..layout(const ui.ParagraphConstraints(width: 100000));
    final tw =
        para.longestLine <= 0 ? para.maxIntrinsicWidth : para.longestLine;
    final th = para.height;
    canvas.drawParagraph(
        para,
        ui.Offset(dst.left + (spec.x - trim.left) * s - tw / 2,
            dst.top + (spec.y - trim.top) * s - th / 2));
  }

  /// A stamp's **ink** as a [w]×[h] alpha image: its visible ink contain-fit
  /// and centred, plus the trip [date]. Used as a single-stamp clip mask.
  Future<ui.Image?> _stampInk(String ref, String? date, int w, int h) async {
    final art = await _stampArt(ref);
    if (art == null) return null;
    final (slug, stamp) = art;
    final trim = await _trim(slug, stamp);
    if (trim == null) {
      stamp.dispose();
      return null;
    }
    final spec = await _dateSpec(slug, date);
    final out = await _record(w, h, (canvas) {
      final s = math.min(w / trim.width, h / trim.height) * 0.96;
      final dw = trim.width * s, dh = trim.height * s;
      _drawInk(canvas, stamp, trim, spec, date,
          ui.Rect.fromLTWH((w - dw) / 2, (h - dh) / 2, dw, dh));
    });
    stamp.dispose();
    return out;
  }

  /// A collage stamp's ink (+ [date]) as an alpha image exactly its ink box,
  /// [inkHeight] tall (or [maxWidth] wide for a very wide stamp) — M261.
  Future<ui.Image?> _stampInkSized(
      String ref, String? date, double inkHeight, double maxWidth) async {
    final art = await _stampArt(ref);
    if (art == null) return null;
    final (slug, stamp) = art;
    final trim = await _trim(slug, stamp);
    if (trim == null) {
      stamp.dispose();
      return null;
    }
    final spec = await _dateSpec(slug, date);
    final box = PassportLayout.fit(trim.size, inkHeight, maxWidth);
    final w = math.max(1, box.width.ceil()), h = math.max(1, box.height.ceil());
    final out = await _record(w, h, (canvas) {
      _drawInk(
          canvas,
          stamp,
          trim,
          spec,
          date,
          ui.Rect.fromLTWH((w - box.width) / 2, (h - box.height) / 2, box.width,
              box.height));
    });
    stamp.dispose();
    return out;
  }

  static ui.FontWeight _fontWeight(int w) =>
      ui.FontWeight.values[((w ~/ 100) - 1).clamp(0, 8)];

  /// One collage stamp (M261): [ref]'s ink [inkHeight] tall (very wide stamps
  /// limited to [maxWidth]), inked per [ink] — filled with the country's own
  /// flag, or solid black / white on transparent. With [fallback], a stamp
  /// with no artwork gets the built-in stamp at the same size; otherwise it
  /// is null.
  Future<ui.Image?> passportStamp(
    PassportStampRef ref, {
    required double inkHeight,
    double maxWidth = double.infinity,
    PassportInk ink = PassportInk.flag,
    bool fallback = false,
  }) async {
    if (_passportStampLookup == null && !fallback) return null;
    final slug = ref.slug.toLowerCase();
    var mask = _passportStampLookup == null
        ? null
        : await _stampInkSized(slug, ref.date, inkHeight, maxWidth);
    // A country with no real artwork in either direction (see [_stampArt])
    // gets the built-in stamp in its slot, inked like the rest, rather than
    // vanishing from the page (M255).
    if (mask == null && fallback) {
      mask = await PassportStampFallback.single(
          PassportStampRef(slug, ref.date), inkHeight,
          maxWidth: maxWidth);
    }
    if (mask == null) return null;
    final inkMask = mask;
    final w = mask.width, h = mask.height;
    final rect = ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
    ui.Image out;
    if (ink == PassportInk.flag) {
      final cc = slug.split('_').first;
      final side = math.max(w, h);
      final flag = await resolveFlag(cc, width: side, height: side);
      out = await _record(w, h, (canvas) {
        canvas.saveLayer(rect, ui.Paint());
        final fs = math.max(w / flag.width, h / flag.height);
        canvas.drawImageRect(
            flag,
            ui.Rect.fromLTWH(
                0, 0, flag.width.toDouble(), flag.height.toDouble()),
            ui.Rect.fromCenter(
                center: ui.Offset(w / 2, h / 2),
                width: flag.width * fs,
                height: flag.height * fs),
            ui.Paint()..filterQuality = ui.FilterQuality.medium);
        canvas.drawImage(inkMask, ui.Offset.zero,
            ui.Paint()..blendMode = ui.BlendMode.dstIn);
        canvas.restore();
      });
    } else {
      final colour = ink == PassportInk.black
          ? const ui.Color(0xFF000000)
          : const ui.Color(0xFFFFFFFF);
      out = await _record(w, h, (canvas) {
        canvas.saveLayer(rect, ui.Paint());
        canvas.drawRect(rect, ui.Paint()..color = colour);
        canvas.drawImage(inkMask, ui.Offset.zero,
            ui.Paint()..blendMode = ui.BlendMode.dstIn);
        canvas.restore();
      });
    }
    mask.dispose();
    return out;
  }

  @override
  Future<ui.Image?> resolvePassportCollage(
    List<PassportStampRef> stamps, {
    required int width,
    required int height,
    int seed = 0,
    double scatter = 0.5,
    double stampScale = 1.0,
    PassportInk ink = PassportInk.flag,
  }) async {
    if (_passportStampLookup == null || stamps.isEmpty) return null;
    final key =
        'collage:${[for (final s in stamps) '${s.slug}=${s.date}'].join(",")}'
        '@${width}x$height#$seed:${scatter.toStringAsFixed(2)}'
        ':${stampScale.toStringAsFixed(2)}:${ink.name}';
    return _maskCache.putIfAbsent(key, () async {
      // M261: one shared layout (PassportStampFallback uses it too): every
      // stamp the same ink height, the original shuffle + grid + jitter.
      final plan = PassportLayout.plan(stamps,
          width: width,
          height: height,
          seed: seed,
          scatter: scatter,
          stampScale: stampScale);
      if (plan.stamps.isEmpty) return null;
      final real = <ui.Image?>[
        for (final ref in plan.stamps)
          await passportStamp(ref,
              inkHeight: plan.inkHeight, maxWidth: plan.maxWidth, ink: ink),
      ];
      // No real artwork at all: the caller draws the built-in collage.
      if (real.every((i) => i == null)) return null;
      final items = <ui.Image>[
        for (var i = 0; i < plan.stamps.length; i++)
          real[i] ??
              (await passportStamp(plan.stamps[i],
                  inkHeight: plan.inkHeight,
                  maxWidth: plan.maxWidth,
                  ink: ink,
                  fallback: true))!,
      ];

      return _record(width, height, (canvas) {
        for (var i = 0; i < items.length; i++) {
          final img = items[i];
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
        for (final img in items) {
          img.dispose();
        }
      });
    });
  }

  /// Rasterise a flag SVG at its **native aspect ratio**, scaled to fit within
  /// width×height. The returned image therefore carries the flag's true
  /// proportions (e.g. 3:2), so the composition stage can fit/cover it without
  /// distortion (no more stretched discs). Returns the largest non-distorted
  /// raster that fits the requested box.
  Future<ui.Image> _rasterFill(
      SvgStringLookup lookup, String key, int width, int height) async {
    final info = await vg.loadPicture(SvgStringLoader(await lookup(key)), null);
    final picture = info.picture;
    final src = info.size;
    final s = (src.width <= 0 || src.height <= 0)
        ? 1.0
        : math.min(width / src.width, height / src.height);
    final w = math.max(1, (src.width * s).round());
    final h = math.max(1, (src.height * s).round());
    final image = await _record(w, h, (canvas) {
      canvas.scale(s, s);
      canvas.drawPicture(picture);
    });
    picture.dispose();
    return image;
  }

  /// Rasterise an SVG aspect-fit (contain) and centred into width×height on a
  /// transparent background — for silhouette clip masks (the opaque shape is the
  /// mask). Returns null if the asset is missing.
  Future<ui.Image?> _rasterContain(
      SvgStringLookup lookup, String key, int width, int height) async {
    String svg;
    try {
      svg = _sanitizeSvg(await lookup(key));
    } catch (_) {
      return null;
    }
    final info = await vg.loadPicture(SvgStringLoader(svg), null);
    final picture = info.picture;
    final src = info.size;
    final image = await _record(width, height, (canvas) {
      final s = src.width == 0 || src.height == 0
          ? 1.0
          : math.min(width / src.width, height / src.height) * 0.92;
      final dw = src.width * s;
      final dh = src.height * s;
      canvas.translate((width - dw) / 2, (height - dh) / 2);
      canvas.scale(s, s);
      canvas.drawPicture(picture);
    });
    picture.dispose();
    return image;
  }

  /// Repairs common malformations in the bundled potrace silhouette SVGs so the
  /// stricter `flutter_svg` compiler accepts them:
  ///  * strips the `<!DOCTYPE …>` and `<metadata>…</metadata>` blocks;
  ///  * fixes the misplaced self-closing slash `<path d="…"/ fill-rule="…">`
  ///    → `<path d="…" fill-rule="…"/>` (potrace emits the `/` in the wrong spot).
  static String _sanitizeSvg(String svg) {
    var s = svg
        .replaceFirst(RegExp(r'<!DOCTYPE[^>]*>', dotAll: true), '')
        .replaceAll(RegExp(r'<metadata>.*?</metadata>', dotAll: true), '');
    // Move a stray `/ ` (slash + space + trailing attributes) to a proper `/>`.
    s = s.replaceAllMapped(RegExp(r'/(\s+[^>/]*?)>'), (m) => '${m[1]}/>');
    return s;
  }

  /// Rasterise a country/continent OUTLINE (`{w,h,polys}` polygon JSON) into a
  /// filled alpha mask, aspect-fit and centred. Returns null if missing/invalid.
  Future<ui.Image?> _rasterOutline(
      SvgStringLookup lookup, String key, int width, int height) async {
    Map<String, dynamic> data;
    try {
      data =
          jsonDecode(await lookup(key.toLowerCase())) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
    final w0 = (data['w'] as num?)?.toDouble() ?? 0;
    final h0 = (data['h'] as num?)?.toDouble() ?? 0;
    final polys = data['polys'] as List?;
    if (w0 <= 0 || h0 <= 0 || polys == null || polys.isEmpty) return null;

    final path = ui.Path();
    for (final poly in polys) {
      final pts = poly as List;
      for (var i = 0; i < pts.length; i++) {
        final p = pts[i] as List;
        final x = (p[0] as num).toDouble();
        final y = (p[1] as num).toDouble();
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      path.close();
    }

    return _record(width, height, (canvas) {
      final s = math.min(width / w0, height / h0) * 0.94;
      canvas.translate((width - w0 * s) / 2, (height - h0 * s) / 2);
      canvas.scale(s, s);
      canvas.drawPath(
        path,
        ui.Paint()
          ..color = const ui.Color(0xFFFFFFFF)
          ..style = ui.PaintingStyle.fill
          ..isAntiAlias = true,
      );
    });
  }

  Future<ui.Image> _record(
      int width, int height, void Function(ui.Canvas) draw) {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    draw(canvas);
    return recorder.endRecording().toImage(width, height);
  }
}

/// The date-overlay spec parsed from a stamp's `mobile_meta/<base>.json` — where
/// and how to draw the trip date, in the PNG's native image coordinate space.
/// Mirrors the fields the production passport t-shirt uses.
class _StampDateSpec {
  const _StampDateSpec({
    required this.x,
    required this.y,
    required this.fontSize,
    required this.fontWeight,
    required this.letterSpacing,
  });

  final double x;
  final double y;
  final double fontSize;
  final int fontWeight;
  final double letterSpacing;

  static _StampDateSpec parse(String jsonStr) {
    final j = jsonDecode(jsonStr) as Map<String, dynamic>;
    final d = (j['date'] as Map).cast<String, dynamic>();
    return _StampDateSpec(
      x: (d['x'] as num).toDouble(),
      y: (d['y'] as num).toDouble(),
      fontSize: (d['font_size'] as num).toDouble(),
      fontWeight: (d['font_weight'] as num?)?.toInt() ?? 700,
      letterSpacing: (d['letter_spacing'] as num?)?.toDouble() ?? 0.0,
    );
  }
}
