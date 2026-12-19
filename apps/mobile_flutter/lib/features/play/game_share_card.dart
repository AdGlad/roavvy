import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:path_provider/path_provider.dart';

// Image share cards for the two games (M361, ADR-199 R9). Same pipeline as
// the travel share cards (M303, ADR-193): the card paints straight onto a
// PictureRecorder canvas at full size, no widget tree.

const _kDisplayFont = 'ArchivoBlack';
const _kTealDeep = Color(0xFF0B3D39);
const _kPrimary = Color(0xFF0F6E66);
const _kRecordTeal = Color(0xFF0F9D8A);
const _kGold = Color(0xFFF5B301);
const _kInk = Color(0xFFFFFFFF);
const _kInkSoft = Color(0xCCFFFFFF);
const _kCellEmpty = Color(0x33FFFFFF);

/// The two game card sizes.
enum GameCardFormat {
  /// Instagram / WhatsApp Story (9:16).
  story(1080, 1920, 'Story 9:16', top: 250, bottom: 340),

  /// Feed post and messages (1:1).
  square(1080, 1080, 'Square 1:1', top: 80, bottom: 80);

  const GameCardFormat(
    this.width,
    this.height,
    this.label, {
    required this.top,
    required this.bottom,
  });

  final int width;
  final int height;
  final String label;

  /// Space social apps cover with their own buttons.
  final double top;
  final double bottom;

  double get aspectRatio => width / height;
}

/// One game's card look.
abstract class GameCardPainter {
  const GameCardPainter();

  /// Stable id (file names, analytics).
  String get id;

  void paint(Canvas canvas, GameCardFormat format);
}

/// Draws a [GameCardPainter] to an image, PNG or temp file.
class GameCardRenderer {
  const GameCardRenderer._();

  static ui.Image renderImage(GameCardPainter painter, GameCardFormat format) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, format.width.toDouble(), format.height.toDouble()),
    );
    painter.paint(canvas, format);
    final picture = recorder.endRecording();
    try {
      return picture.toImageSync(format.width, format.height);
    } finally {
      picture.dispose();
    }
  }

  static Future<Uint8List> renderPng(
    GameCardPainter painter,
    GameCardFormat format,
  ) async {
    final image = renderImage(painter, format);
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) throw StateError('PNG encoding failed');
      return bytes.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  /// Writes [png] to the temp folder as `roavvy-<id>-<format>.png`.
  static Future<File> writeTemp(
    Uint8List png,
    GameCardPainter painter,
    GameCardFormat format, {
    Future<Directory> Function()? tempDir,
  }) async {
    final dir = await (tempDir ?? getTemporaryDirectory)();
    final file = File('${dir.path}/roavvy-${painter.id}-${format.name}.png');
    await file.writeAsBytes(png, flush: true);
    return file;
  }
}

// ── Heritage ─────────────────────────────────────────────────────────────────

/// What the Heritage card shows. Spoiler-free (M371 H4): the card is shared
/// while others may still be playing the same day, so it carries no site
/// name or country, only the number, the grid and the streak.
class HeritageCardData {
  const HeritageCardData({
    required this.challengeNumber,
    required this.dateLabel,
    required this.solved,
    required this.cluesUsed,
    this.guessColors = const [],
    this.streakDays,
    this.stars,
  });

  final int challengeNumber;

  /// Stars earned (0–3) with `heritage_v2` (M373); null keeps the M371 card.
  /// Painted as filled vs outline star shapes, never colour alone.
  final int? stars;

  /// "2 of 3 stars" for the star row, or null without stars.
  String? get starsLabel => stars == null ? null : '$stars of 3 stars';
  final String dateLabel;
  final bool solved;

  /// Clues seen (1–5); the solving clue when solved.
  final int cluesUsed;

  /// One hot/cold colour per wrong guess, in order.
  final List<Color> guessColors;

  /// Days in the current streak, if known.
  final int? streakDays;

  /// "Solved with 3 clues" / "Played today".
  String get headline =>
      solved
          ? 'Solved with $cluesUsed clue${cluesUsed == 1 ? '' : 's'}'
          : 'Played today';

  /// The card's title line.
  String get title => 'ROAVVY · HERITAGE DAILY #$challengeNumber';

  /// The streak pill, when there is a streak.
  String? get streakLabel =>
      streakDays != null && streakDays! > 0 ? '$streakDays-day streak' : null;

  /// Every line of text the card paints (besides the fixed labels and
  /// footer). Spoiler-free by construction: nothing here names the site.
  List<String> get cardTexts => [
    title,
    dateLabel,
    headline,
    if (streakLabel != null) streakLabel!,
  ];
}

/// The Heritage card: "Heritage Daily #N", an emoji-style colour grid of
/// clues and guesses, and the streak. Never the answer (M371 H4).
class HeritageCardPainter extends GameCardPainter {
  const HeritageCardPainter(this.data);

  final HeritageCardData data;

  @override
  String get id => 'heritage';

  @override
  void paint(Canvas canvas, GameCardFormat format) {
    final w = format.width.toDouble();
    final h = format.height.toDouble();
    _background(canvas, w, h);

    final story = format == GameCardFormat.story;
    const side = 96.0;
    final maxW = w - side * 2;
    var y = format.top + (story ? 60 : 0);

    y +=
        _text(
          canvas,
          data.title,
          Offset(side, y),
          _label(story ? 34 : 30),
          maxWidth: maxW,
        ).height;
    y += 8;
    y +=
        _text(
          canvas,
          data.dateLabel,
          Offset(side, y),
          _body(story ? 34 : 30, _kInkSoft),
          maxWidth: maxW,
        ).height;
    y += story ? 90 : 44;

    // The big line is the headline ("Solved with 3 clues"), not the site.
    y +=
        _text(
          canvas,
          data.headline,
          Offset(side, y),
          _display(story ? 80 : 64, color: data.solved ? _kGold : _kInk),
          maxWidth: maxW,
          maxLines: 2,
        ).height;
    y += story ? 110 : 50;

    // M373: the star row (filled vs outline shapes), above the grid.
    final stars = data.stars;
    if (stars != null) {
      final size = story ? 120.0 : 96.0;
      final starGap = story ? 28.0 : 22.0;
      for (var i = 0; i < 3; i++) {
        _star(
          canvas,
          Offset(side + i * (size + starGap) + size / 2, y + size / 2),
          size / 2,
          filled: i < stars,
        );
      }
      y += size + (story ? 70 : 36);
    }

    // Clue row.
    final cell = story ? 132.0 : 104.0;
    final gap = story ? 24.0 : 20.0;
    _text(canvas, 'CLUES', Offset(side, y), _label(story ? 28 : 24));
    y += story ? 52 : 40;
    for (var i = 0; i < 5; i++) {
      final used = i < data.cluesUsed;
      final winning = data.solved && i == data.cluesUsed - 1;
      _cell(
        canvas,
        Offset(side + i * (cell + gap), y),
        cell,
        winning
            ? _kGold
            : used
            ? _kRecordTeal
            : _kCellEmpty,
      );
    }
    y += cell + (story ? 56 : 36);

    // Guess row: one cell per wrong guess (hot/cold colour), gold if solved.
    if (data.guessColors.isNotEmpty || data.solved) {
      _text(canvas, 'GUESSES', Offset(side, y), _label(story ? 28 : 24));
      y += story ? 52 : 40;
      final colors = [...data.guessColors.take(5), if (data.solved) _kGold];
      for (var i = 0; i < colors.length && i < 6; i++) {
        _cell(canvas, Offset(side + i * (cell + gap), y), cell, colors[i]);
      }
      y += cell;
    }

    // Streak pill, bottom left above the safe area.
    final bottomY = h - format.bottom - (story ? 40 : 10);
    final streak = data.streakLabel;
    if (streak != null) {
      _pill(
        canvas,
        streak,
        Offset(side, bottomY - (story ? 96 : 80)),
        story ? 44 : 38,
      );
    }
    _footer(canvas, w, bottomY, story);
  }
}

// ── World Leap ───────────────────────────────────────────────────────────────

/// What the World Leap card shows.
class WorldLeapCardData {
  const WorldLeapCardData({
    required this.dateLabel,
    required this.headline,
    required this.hops,
    required this.score,
    required this.route,
    this.weekBest,
    this.isWeekBest = false,
  });

  final String dateLabel;

  /// The kind end line, e.g. "Splash! 7 hops, your best this week".
  final String headline;
  final int hops;
  final int score;

  /// The run's stops as (lat, lng), start first.
  final List<(double, double)> route;

  /// Best score this week, if known.
  final int? weekBest;

  /// This run is the week's best.
  final bool isWeekBest;
}

/// The World Leap card: hops, a route sketch and the week's best.
class WorldLeapCardPainter extends GameCardPainter {
  const WorldLeapCardPainter(this.data);

  final WorldLeapCardData data;

  @override
  String get id => 'world_leap';

  @override
  void paint(Canvas canvas, GameCardFormat format) {
    final w = format.width.toDouble();
    final h = format.height.toDouble();
    _background(canvas, w, h);

    final story = format == GameCardFormat.story;
    const side = 96.0;
    final maxW = w - side * 2;
    var y = format.top + (story ? 60 : 0);

    y +=
        _text(
          canvas,
          'ROAVVY · WORLD LEAP',
          Offset(side, y),
          _label(story ? 34 : 30),
          maxWidth: maxW,
        ).height;
    y += 8;
    y +=
        _text(
          canvas,
          data.dateLabel,
          Offset(side, y),
          _body(story ? 34 : 30, _kInkSoft),
          maxWidth: maxW,
        ).height;
    y += story ? 70 : 30;

    // Big hop count.
    final hopsSize = _text(
      canvas,
      '${data.hops}',
      Offset(side, y),
      _display(story ? 220 : 150, color: _kGold),
    );
    _text(
      canvas,
      data.hops == 1 ? 'hop' : 'hops',
      Offset(side + hopsSize.width + 24, y + hopsSize.height * 0.45),
      _body(story ? 56 : 44, _kInk, bold: true),
    );
    y += hopsSize.height + (story ? 8 : 0);
    y +=
        _text(
          canvas,
          data.headline,
          Offset(side, y),
          _body(story ? 44 : 36, _kInk, bold: true),
          maxWidth: maxW,
          maxLines: 2,
        ).height;
    y += story ? 60 : 30;

    // Route sketch.
    final bottomY = h - format.bottom - (story ? 40 : 10);
    final sketchBottom = bottomY - (story ? 200 : 130);
    final sketch = Rect.fromLTRB(side, y, w - side, math.max(y, sketchBottom));
    if (sketch.height > 80) _route(canvas, sketch, data.route);

    final best =
        data.isWeekBest
            ? 'Best this week'
            : data.weekBest != null
            ? 'Week best ${data.weekBest}'
            : null;
    _pill(
      canvas,
      best == null ? 'Score ${data.score}' : 'Score ${data.score} · $best',
      Offset(side, bottomY - (story ? 96 : 80)),
      story ? 44 : 38,
    );
    _footer(canvas, w, bottomY, story);
  }

  static void _route(Canvas canvas, Rect box, List<(double, double)> pts) {
    final bg = Paint()..color = const Color(0x1AFFFFFF);
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, const Radius.circular(36)),
      bg,
    );
    if (pts.isEmpty) return;
    var minLat = pts.first.$1, maxLat = pts.first.$1;
    var minLng = pts.first.$2, maxLng = pts.first.$2;
    for (final p in pts) {
      minLat = math.min(minLat, p.$1);
      maxLat = math.max(maxLat, p.$1);
      minLng = math.min(minLng, p.$2);
      maxLng = math.max(maxLng, p.$2);
    }
    // Keep a sensible minimum span so one or two stops don't blow up.
    final spanLng = math.max(maxLng - minLng, 20.0);
    final spanLat = math.max(maxLat - minLat, 12.0);
    final cLng = (minLng + maxLng) / 2, cLat = (minLat + maxLat) / 2;
    final inner = box.deflate(72);
    final scale = math.min(inner.width / spanLng, inner.height / spanLat);
    Offset project((double, double) p) => Offset(
      inner.center.dx + (p.$2 - cLng) * scale,
      inner.center.dy - (p.$1 - cLat) * scale,
    );
    final offsets = pts.map(project).toList();
    final line =
        Paint()
          ..color = _kInk.withValues(alpha: 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
    for (var i = 1; i < offsets.length; i++) {
      final a = offsets[i - 1], b = offsets[i];
      final mid = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
      final d = b - a;
      // A gentle arc, like a hop.
      final ctrl = mid + Offset(d.dy, -d.dx) * 0.18;
      final path =
          Path()
            ..moveTo(a.dx, a.dy)
            ..quadraticBezierTo(ctrl.dx, ctrl.dy, b.dx, b.dy);
      canvas.drawPath(path, line);
    }
    for (var i = 0; i < offsets.length; i++) {
      final first = i == 0;
      final last = i == offsets.length - 1 && offsets.length > 1;
      canvas.drawCircle(
        offsets[i],
        first || last ? 22 : 16,
        Paint()..color = first ? _kInk : (last ? _kGold : _kRecordTeal),
      );
    }
  }
}

// ── Shared drawing ───────────────────────────────────────────────────────────

void _background(Canvas canvas, double w, double h) {
  final rect = Rect.fromLTWH(0, 0, w, h);
  canvas.drawRect(
    rect,
    Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [_kTealDeep, _kPrimary],
      ).createShader(rect),
  );
}

/// A five-point star centred on [c]: gold fill when [filled], else a soft
/// outline (a different shape, so it reads without colour).
void _star(Canvas canvas, Offset c, double r, {required bool filled}) {
  final path = Path();
  for (var i = 0; i < 10; i++) {
    final radius = i.isEven ? r : r * 0.45;
    final a = -math.pi / 2 + i * math.pi / 5;
    final p = Offset(c.dx + radius * math.cos(a), c.dy + radius * math.sin(a));
    if (i == 0) {
      path.moveTo(p.dx, p.dy);
    } else {
      path.lineTo(p.dx, p.dy);
    }
  }
  path.close();
  canvas.drawPath(
    path,
    filled
        ? (Paint()..color = _kGold)
        : (Paint()
          ..color = const Color(0x66FFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.12
          ..strokeJoin = StrokeJoin.round),
  );
}

void _cell(Canvas canvas, Offset at, double size, Color color) {
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(at.dx, at.dy, size, size),
      Radius.circular(size * 0.18),
    ),
    Paint()..color = color,
  );
}

void _pill(Canvas canvas, String text, Offset at, double fontSize) {
  final tp = _layout(
    text,
    _body(fontSize, const Color(0xFF1A1A1A), bold: true),
  );
  final padH = fontSize * 0.8, padV = fontSize * 0.45;
  final r = Rect.fromLTWH(
    at.dx,
    at.dy,
    tp.width + padH * 2,
    tp.height + padV * 2,
  );
  canvas.drawRRect(
    RRect.fromRectAndRadius(r, Radius.circular(r.height / 2)),
    Paint()..color = _kGold,
  );
  tp.paint(canvas, Offset(at.dx + padH, at.dy + padV));
}

void _footer(Canvas canvas, double w, double bottomY, bool story) {
  final tp = _layout('roavvy.com', _label(story ? 30 : 26));
  tp.paint(canvas, Offset(w - 96 - tp.width, bottomY - tp.height));
}

TextStyle _label(double size) => TextStyle(
  color: _kInkSoft,
  fontSize: size,
  fontWeight: FontWeight.w700,
  letterSpacing: size * 0.12,
);

TextStyle _body(double size, Color color, {bool bold = false}) => TextStyle(
  color: color,
  fontSize: size,
  fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
  height: 1.2,
);

TextStyle _display(double size, {Color color = _kInk}) => TextStyle(
  fontFamily: _kDisplayFont,
  color: color,
  fontSize: size,
  height: 1.08,
);

TextPainter _layout(
  String text,
  TextStyle style, {
  double maxWidth = double.infinity,
  int maxLines = 1,
}) => TextPainter(
  text: TextSpan(text: text, style: style),
  textDirection: TextDirection.ltr,
  maxLines: maxLines,
  ellipsis: '…',
)..layout(maxWidth: maxWidth);

Size _text(
  Canvas canvas,
  String text,
  Offset at,
  TextStyle style, {
  double maxWidth = double.infinity,
  int maxLines = 1,
}) {
  final tp = _layout(text, style, maxWidth: maxWidth, maxLines: maxLines);
  tp.paint(canvas, at);
  return tp.size;
}
