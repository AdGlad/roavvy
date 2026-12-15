import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:country_lookup/country_lookup.dart';
import 'package:flutter/painting.dart';

import '../map/country_centroids.dart';
import '../map/globe_projection.dart';
import 'share_card_data.dart';
import 'share_card_style.dart';

/// Share-card colours (the Roavvy night palette).
class ShareCardColors {
  const ShareCardColors._();
  static const night = Color(0xFF0F1A2B);
  static const nightDeep = Color(0xFF070C16);
  static const nightLift = Color(0xFF1D3A66);
  static const tile = Color(0xFF16243B);
  static const gold = Color(0xFFF2B544);
  static const fresh = Color(0xFF3FD0A0);
  static const ocean = Color(0xFF14315A);
  static const oceanDeep = Color(0xFF0A1730);
  static const land = Color(0xFF2A4A75);
  static const rim = Color(0xFF5AA2FF);
  static const white = Color(0xFFFFFFFF);
  static const soft = Color(0xB3FFFFFF);
  static const faint = Color(0x80FFFFFF);
}

/// The display face bundled for share cards (M303).
const String kShareDisplayFont = 'ArchivoBlack';

/// The Lit Globe card (M304): visited countries glow gold, new-this-scan
/// countries glow green, with the big count and the headline stats.
class LitGlobeStyle extends ShareCardStyle {
  LitGlobeStyle(List<CountryPolygon> polygons) : _byCode = _group(polygons);

  final Map<String, List<List<(double, double, double)>>> _byCode;

  @override
  String get id => 'lit_globe';

  @override
  String get label => 'Lit globe';

  static Map<String, List<List<(double, double, double)>>> _group(
    List<CountryPolygon> polygons,
  ) {
    final out = <String, List<List<(double, double, double)>>>{};
    for (final p in polygons) {
      if (p.vertices.length < 3 || p.isoCode == 'AQ') continue;
      out.putIfAbsent(p.isoCode, () => []).add([
        for (final v in p.vertices) GlobeProjection.unitVector(v.$1, v.$2),
      ]);
    }
    return out;
  }

  // ── Layout ──────────────────────────────────────────────────────────────

  static _Layout _layout(ShareCardFormat f) => switch (f) {
    ShareCardFormat.story => const _Layout(
      topLine: 262,
      globeCentre: Offset(540, 705),
      globeRadius: 385,
      heroTop: 1112,
      heroSize: 220,
      chipsTop: 1372,
      stripTop: 1462,
      stripHeight: 112,
      footer: 1648,
    ),
    ShareCardFormat.post => const _Layout(
      topLine: 70,
      globeCentre: Offset(540, 452),
      globeRadius: 322,
      heroTop: 800,
      heroSize: 176,
      chipsTop: 1010,
      stripTop: 1094,
      stripHeight: 104,
      footer: 1262,
    ),
  };

  static double _ease(double x) {
    final c = x.clamp(0.0, 1.0);
    return 1 - math.pow(1 - c, 3).toDouble();
  }

  static double _phase(double t, double from, double to) =>
      ((t - from) / (to - from)).clamp(0.0, 1.0);

  @override
  void paint(
    Canvas canvas,
    ShareCardData data,
    ShareCardFormat format, {
    double t = 1,
  }) {
    final size = format.size;
    final l = _layout(format);

    // Background.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(size.width / 2, l.globeCentre.dy - l.globeRadius * 0.2),
          size.height * 0.75,
          const [
            ShareCardColors.nightLift,
            ShareCardColors.night,
            ShareCardColors.nightDeep,
          ],
          const [0.0, 0.5, 1.0],
        ),
    );
    _paintStars(canvas, size);

    _paintGlobe(canvas, data, l, t);
    _paintTopLine(canvas, data, l, size);
    _paintStats(canvas, data, l, size, t);
    _paintFooter(canvas, l, size);
  }

  // ── Globe ───────────────────────────────────────────────────────────────

  /// The view (lat, lng in degrees) that shows the most of the person's
  /// countries face-on; countries new this scan count double.
  (double, double) _cameraTarget(ShareCardData data) {
    final points = <((double, double, double), double)>[];
    for (final code in data.visitedCodes) {
      final c = kCountryCentroids[code];
      if (c == null) continue;
      points.add((
        GlobeProjection.unitVector(c.$1, c.$2),
        data.newCodes.contains(code) ? 2.0 : 1.0,
      ));
    }
    if (points.isEmpty) return (20, 10);
    var best = (20.0, 10.0);
    var bestScore = -1.0;
    for (final lat in const [-15.0, 0.0, 15.0, 30.0, 40.0]) {
      final v = GlobeProjection.unitVector(lat, 0);
      for (var lng = -180.0; lng < 180; lng += 10) {
        final rad = lng * math.pi / 180;
        // View direction for (lat, lng): rotate (lat, 0) around the y axis.
        final vx = v.$3 * math.sin(rad), vy = v.$2, vz = v.$3 * math.cos(rad);
        var score = 0.0;
        for (final (u, w) in points) {
          final dot = u.$1 * vx + u.$2 * vy + u.$3 * vz;
          // Facing countries score most; near the edge they score little.
          if (dot > 0.15) score += w * dot;
        }
        if (score > bestScore + 1e-9) {
          bestScore = score;
          best = (lat, lng);
        }
      }
    }
    return best;
  }

  void _paintGlobe(Canvas canvas, ShareCardData data, _Layout l, double t) {
    final target = _cameraTarget(data);
    final spin = (1 - _ease(t)) * 0.7;
    final projection = GlobeProjection(
      rotLat: target.$1 * math.pi / 180,
      rotLng: -target.$2 * math.pi / 180 + spin,
    );
    final d = l.globeRadius * 2;
    final globeSize = Size(d, d);
    final origin = l.globeCentre - Offset(l.globeRadius, l.globeRadius);
    final centre = l.globeCentre;
    final r = l.globeRadius;

    // Atmosphere glow.
    canvas.drawCircle(
      centre,
      r * 1.1,
      Paint()
        ..shader = ui.Gradient.radial(
          centre,
          r * 1.1,
          [
            ShareCardColors.rim.withValues(alpha: 0),
            ShareCardColors.rim.withValues(alpha: 0.0),
            ShareCardColors.rim.withValues(alpha: 0.35),
            ShareCardColors.rim.withValues(alpha: 0),
          ],
          const [0.0, 0.86, 0.91, 1.0],
        ),
    );
    // Ocean.
    canvas.drawCircle(
      centre,
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          centre + Offset(-r * 0.35, -r * 0.4),
          r * 1.4,
          const [ShareCardColors.ocean, ShareCardColors.oceanDeep],
        ),
    );

    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.clipPath(Path()..addOval(Offset.zero & globeSize));

    // When each country lights up: in first-visit order between t 0.08–0.68.
    final order =
        data.firstVisitOrder.isEmpty
            ? data.visitedCodes.toList()
            : data.firstVisitOrder;
    final lightAt = <String, double>{};
    for (var i = 0; i < order.length; i++) {
      lightAt[order[i]] =
          order.length == 1 ? 0.08 : 0.08 + 0.6 * i / (order.length - 1);
    }
    double litFor(String code) {
      final at = lightAt[code];
      if (at == null) return 1;
      return _phase(t, at, at + 0.06);
    }

    final unvisited = Path();
    final lit = <int, Path>{}; // alpha bucket 1..4 → path
    final litNew = <int, Path>{};
    final dots = <(Offset, Color, double)>[];

    for (final entry in _byCode.entries) {
      final code = entry.key;
      final visited = data.visitedCodes.contains(code);
      final level = visited ? litFor(code) : 0.0;
      final bucket = (level * 4).ceil();
      final target =
          bucket == 0
              ? unvisited
              : (data.newCodes.contains(code) ? litNew : lit).putIfAbsent(
                bucket,
                Path.new,
              );
      var minX = double.infinity, minY = double.infinity;
      var maxX = -double.infinity, maxY = -double.infinity;
      var any = false;
      for (final ring in entry.value) {
        var started = false;
        for (final v in ring) {
          final p = projection.projectUnit(v, globeSize);
          if (p == null) {
            if (started) {
              target.close();
              started = false;
            }
            continue;
          }
          any = true;
          if (p.dx < minX) minX = p.dx;
          if (p.dy < minY) minY = p.dy;
          if (p.dx > maxX) maxX = p.dx;
          if (p.dy > maxY) maxY = p.dy;
          if (!started) {
            target.moveTo(p.dx, p.dy);
            started = true;
          } else {
            target.lineTo(p.dx, p.dy);
          }
        }
        if (started) target.close();
      }
      if (visited && any && bucket > 0) {
        final extent = math.max(maxX - minX, maxY - minY);
        if (extent < r * 0.03) {
          dots.add((
            Offset((minX + maxX) / 2, (minY + maxY) / 2),
            data.newCodes.contains(code)
                ? ShareCardColors.fresh
                : ShareCardColors.gold,
            bucket / 4,
          ));
        }
      }
    }
    // Visited countries with no outline in the dataset still get a dot.
    for (final code in data.visitedCodes) {
      if (_byCode.containsKey(code)) continue;
      final c = kCountryCentroids[code];
      if (c == null) continue;
      final p = projection.project(c.$1, c.$2, globeSize);
      if (p == null) continue;
      final level = litFor(code);
      if (level <= 0) continue;
      dots.add((
        p,
        data.newCodes.contains(code)
            ? ShareCardColors.fresh
            : ShareCardColors.gold,
        level,
      ));
    }

    canvas.drawPath(unvisited, Paint()..color = ShareCardColors.land);
    canvas.drawPath(
      unvisited,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = ShareCardColors.rim.withValues(alpha: 0.25),
    );

    void drawLit(Map<int, Path> paths, Color colour) {
      for (final e in paths.entries) {
        final a = e.key / 4;
        canvas.drawPath(
          e.value,
          Paint()
            ..color = colour.withValues(alpha: 0.7 * a)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.035),
        );
        canvas.drawPath(e.value, Paint()..color = colour.withValues(alpha: a));
        canvas.drawPath(
          e.value,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = ShareCardColors.white.withValues(alpha: 0.55 * a),
        );
      }
    }

    drawLit(lit, ShareCardColors.gold);
    drawLit(litNew, ShareCardColors.fresh);

    final dotR = r * 0.018;
    for (final (p, colour, a) in dots) {
      canvas.drawCircle(
        p,
        dotR * 2.2,
        Paint()
          ..color = colour.withValues(alpha: 0.55 * a)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, dotR * 1.4),
      );
      canvas.drawCircle(p, dotR, Paint()..color = colour.withValues(alpha: a));
    }

    // Night-side shading for depth.
    canvas.drawCircle(
      Offset(r, r),
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(r * 0.7, r * 0.6),
          r * 1.5,
          [
            const Color(0x00000000),
            const Color(0x00000000),
            const Color(0x8C000814),
          ],
          const [0.0, 0.55, 1.0],
        ),
    );
    canvas.restore();
  }

  void _paintStars(Canvas canvas, Size size) {
    final rnd = math.Random(7);
    final p = Paint();
    for (var i = 0; i < 90; i++) {
      final o = Offset(
        rnd.nextDouble() * size.width,
        rnd.nextDouble() * size.height,
      );
      p.color = ShareCardColors.white.withValues(
        alpha: 0.08 + rnd.nextDouble() * 0.25,
      );
      canvas.drawCircle(o, 0.8 + rnd.nextDouble() * 1.8, p);
    }
  }

  // ── Text ────────────────────────────────────────────────────────────────

  static const double _margin = 72;

  void _paintTopLine(Canvas canvas, ShareCardData data, _Layout l, Size size) {
    final name = data.displayName?.trim();
    final who =
        (name == null || name.isEmpty) ? 'MY WORLD' : name.toUpperCase();
    final years = data.yearsLabel;
    _text(
      canvas,
      years == null ? who : '$who  ·  $years',
      Offset(_margin, l.topLine),
      TextStyle(
        color: ShareCardColors.soft,
        fontSize: 30,
        fontWeight: FontWeight.w600,
        letterSpacing: 4,
      ),
      maxWidth: size.width - _margin * 2 - 220,
    );
    _text(
      canvas,
      'ROAVVY',
      Offset(size.width - _margin, l.topLine - 4),
      const TextStyle(
        fontFamily: kShareDisplayFont,
        color: ShareCardColors.gold,
        fontSize: 36,
        letterSpacing: 3,
      ),
      align: TextAlign.right,
    );
  }

  void _paintStats(
    Canvas canvas,
    ShareCardData data,
    _Layout l,
    Size size,
    double t,
  ) {
    final count = data.countryCount;
    final shown =
        t >= 1 ? count : (count * _ease(_phase(t, 0.1, 0.75))).round();
    final heroStyle = TextStyle(
      fontFamily: kShareDisplayFont,
      color: ShareCardColors.gold,
      fontSize: l.heroSize,
      height: 1.0,
      letterSpacing: -l.heroSize * 0.03,
    );
    final hero = _text(
      canvas,
      '$shown',
      Offset(_margin - 6, l.heroTop),
      heroStyle,
    );

    final reveal = t >= 1 ? 1.0 : _phase(t, 0.7, 0.85);
    if (reveal <= 0) return;
    final a = reveal;

    final sideX = _margin + hero.width + 28;
    final sideW = size.width - sideX - _margin;
    _text(
      canvas,
      count == 1 ? 'country' : 'countries',
      Offset(sideX, l.heroTop + l.heroSize * 0.2),
      TextStyle(
        fontFamily: kShareDisplayFont,
        color: ShareCardColors.white.withValues(alpha: a),
        fontSize: l.heroSize * 0.26,
        height: 1.0,
      ),
      maxWidth: sideW,
    );
    _text(
      canvas,
      '${data.worldPercentLabel} of the world',
      Offset(sideX, l.heroTop + l.heroSize * 0.55),
      TextStyle(
        color: ShareCardColors.soft.withValues(alpha: 0.7 * a),
        fontSize: l.heroSize * 0.19,
        fontWeight: FontWeight.w600,
        height: 1.0,
      ),
      maxWidth: sideW,
    );

    // Chips.
    final chips = <(String, Color, Color)>[
      if (data.continentCount > 0)
        (
          '${data.continentCount} of ${ShareCardData.continentTotal} continents',
          ShareCardColors.gold,
          ShareCardColors.night,
        ),
      if (data.newCodes.isNotEmpty)
        (
          '+${data.newCodes.length} new this scan',
          ShareCardColors.fresh,
          ShareCardColors.night,
        ),
      if (data.levelLabel != null && data.levelLabel!.trim().isNotEmpty)
        (
          data.levelLabel!.trim(),
          ShareCardColors.white.withValues(alpha: 0.12),
          ShareCardColors.white,
        ),
    ];
    var x = _margin;
    for (final (label, bg, fg) in chips) {
      final style = TextStyle(
        color: fg.withValues(alpha: a),
        fontSize: 30,
        fontWeight: FontWeight.w700,
      );
      final tp = _layoutText(label, style);
      final w = tp.width + 44;
      if (x + w > size.width - _margin) break;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, l.chipsTop, w, 62),
        const Radius.circular(31),
      );
      canvas.drawRRect(rect, Paint()..color = bg.withValues(alpha: bg.a * a));
      tp.paint(canvas, Offset(x + 22, l.chipsTop + (62 - tp.height) / 2));
      x += w + 16;
    }

    // Stats strip.
    final tiles = <(String, String)>[
      if (data.tripCount > 0)
        ('${data.tripCount}', data.tripCount == 1 ? 'trip' : 'trips'),
      if (data.mostVisitedName != null)
        ('${data.mostVisitedName} ×${data.mostVisitedTrips}', 'most visited'),
      if (data.firstYear != null) ('${data.firstYear}', 'travelling since'),
    ];
    if (tiles.isEmpty) return;
    const gap = 16.0;
    final tileW =
        (size.width - _margin * 2 - gap * (tiles.length - 1)) / tiles.length;
    for (var i = 0; i < tiles.length; i++) {
      final left = _margin + i * (tileW + gap);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, l.stripTop, tileW, l.stripHeight),
          const Radius.circular(22),
        ),
        Paint()..color = ShareCardColors.tile.withValues(alpha: 0.9 * a),
      );
      _text(
        canvas,
        tiles[i].$1,
        Offset(left + 24, l.stripTop + 18),
        TextStyle(
          fontFamily: kShareDisplayFont,
          color: ShareCardColors.white.withValues(alpha: a),
          fontSize: 38,
          height: 1.0,
        ),
        maxWidth: tileW - 48,
        shrinkToFit: true,
      );
      _text(
        canvas,
        tiles[i].$2.toUpperCase(),
        Offset(left + 24, l.stripTop + l.stripHeight - 42),
        TextStyle(
          color: ShareCardColors.faint.withValues(alpha: 0.5 * a),
          fontSize: 22,
          fontWeight: FontWeight.w600,
          letterSpacing: 2,
        ),
        maxWidth: tileW - 48,
      );
    }
  }

  void _paintFooter(Canvas canvas, _Layout l, Size size) {
    _text(
      canvas,
      'Mapped from my photos with Roavvy  ·  roavvy.com',
      Offset(size.width / 2, l.footer),
      const TextStyle(
        color: ShareCardColors.faint,
        fontSize: 26,
        fontWeight: FontWeight.w500,
        letterSpacing: 1,
      ),
      align: TextAlign.center,
    );
  }

  // ── Text helpers ────────────────────────────────────────────────────────

  static TextPainter _layoutText(
    String text,
    TextStyle style, {
    double maxWidth = double.infinity,
    TextAlign align = TextAlign.left,
  }) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textAlign: align,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
    return tp;
  }

  /// Paints one line of [text]. [at] is the left edge (or right edge for
  /// right-aligned, centre for centred). Returns the painted size.
  static Size _text(
    Canvas canvas,
    String text,
    Offset at,
    TextStyle style, {
    double maxWidth = double.infinity,
    TextAlign align = TextAlign.left,
    bool shrinkToFit = false,
  }) {
    var s = style;
    var tp = _layoutText(text, s);
    if (shrinkToFit && maxWidth.isFinite) {
      while (tp.width > maxWidth && (s.fontSize ?? 14) > 18) {
        s = s.copyWith(fontSize: (s.fontSize ?? 14) * 0.9);
        tp = _layoutText(text, s);
      }
    }
    if (tp.width > maxWidth) tp = _layoutText(text, s, maxWidth: maxWidth);
    final dx = switch (align) {
      TextAlign.right || TextAlign.end => at.dx - tp.width,
      TextAlign.center => at.dx - tp.width / 2,
      _ => at.dx,
    };
    tp.paint(canvas, Offset(dx, at.dy));
    return tp.size;
  }
}

class _Layout {
  const _Layout({
    required this.topLine,
    required this.globeCentre,
    required this.globeRadius,
    required this.heroTop,
    required this.heroSize,
    required this.chipsTop,
    required this.stripTop,
    required this.stripHeight,
    required this.footer,
  });

  final double topLine;
  final Offset globeCentre;
  final double globeRadius;
  final double heroTop;
  final double heroSize;
  final double chipsTop;
  final double stripTop;
  final double stripHeight;
  final double footer;
}
