import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_models/shared_models.dart';

import '../challenge/heritage_result_widgets.dart' show kHeritageStarGold;

// A Heritage Passport stamp (M375): the site's existing Wikipedia photo in a
// circular stamp frame drawn as vectors (no generated images), with stars
// and the date. "You've been here!" stamps get a gold edge.

/// Stamp ink for stamps you have not been to (UX v3 teal).
const kPassportInk = Color(0xFF0F6E66);

/// "12 Dec 2026" for a `YYYY-MM-DD` date.
String passportDateLabel(String date) {
  final d = DateTime.tryParse(date);
  return d == null ? date : DateFormat('d MMM yyyy').format(d);
}

/// What VoiceOver reads for a stamp.
String passportStampSemantics({
  required String siteName,
  required PassportStamp stamp,
}) => [
  siteName,
  stamp.solved ? HeritageScore.semanticsLabel(stamp.stars) : 'Answer revealed',
  passportDateLabel(stamp.date),
  if (stamp.beenHere) "You've been here",
].join(', ');

/// The circular stamp with its photo. [size] is the outer diameter.
class PassportStampFrame extends StatelessWidget {
  const PassportStampFrame({
    super.key,
    required this.imageUrl,
    required this.beenHere,
    this.size = 96,
  });

  final String? imageUrl;
  final bool beenHere;
  final double size;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final inset = size * 0.16;
    final url = imageUrl;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: PassportStampPainter(
          ink: beenHere ? kHeritageStarGold : kPassportInk,
          paper: cs.surface,
          beenHere: beenHere,
        ),
        child: Padding(
          padding: EdgeInsets.all(inset),
          child: ClipOval(
            child:
                url == null || url.isEmpty
                    ? _placeholder(cs)
                    : Image.network(
                      url,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _placeholder(cs),
                    ),
          ),
        ),
      ),
    );
  }

  Widget _placeholder(ColorScheme cs) => ColoredBox(
    color: cs.surfaceContainerHigh,
    child: Icon(Icons.account_balance, color: cs.outline, size: size * 0.3),
  );
}

/// Draws a perforated circular stamp edge with an inner ring.
class PassportStampPainter extends CustomPainter {
  PassportStampPainter({
    required this.ink,
    required this.paper,
    required this.beenHere,
  });

  final Color ink;
  final Color paper;
  final bool beenHere;

  static const int _teeth = 36;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    // Perforated paper edge: a scalloped disc.
    final edge = Path();
    for (var i = 0; i <= _teeth * 2; i++) {
      final a = i * math.pi / _teeth;
      final rr = i.isEven ? r : r * 0.94;
      final p = c + Offset(math.cos(a) * rr, math.sin(a) * rr);
      i == 0 ? edge.moveTo(p.dx, p.dy) : edge.lineTo(p.dx, p.dy);
    }
    edge.close();
    canvas.drawPath(edge, Paint()..color = paper);
    canvas.drawPath(
      edge,
      Paint()
        ..color = ink.withValues(alpha: beenHere ? 1 : 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = beenHere ? r * 0.06 : r * 0.03,
    );
    // Inner rings (a double ring for "been here").
    final ring =
        Paint()
          ..color = ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * (beenHere ? 0.07 : 0.04);
    canvas.drawCircle(c, r * 0.8, ring);
    if (beenHere) {
      canvas.drawCircle(
        c,
        r * 0.88,
        Paint()
          ..color = ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.025,
      );
    }
  }

  @override
  bool shouldRepaint(PassportStampPainter old) =>
      old.ink != ink || old.paper != paper || old.beenHere != beenHere;
}

/// A stamp tile for the passport grid: frame, name, stars and date.
class PassportStampTile extends StatelessWidget {
  const PassportStampTile({
    super.key,
    required this.stamp,
    required this.site,
    this.onTap,
  });

  final PassportStamp stamp;
  final WorldHeritageSite? site;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = site?.name ?? 'World Heritage site';
    return Semantics(
      button: onTap != null,
      label: passportStampSemantics(siteName: name, stamp: stamp),
      excludeSemantics: true,
      child: InkWell(
        key: Key('passport-stamp-${stamp.date}'),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LayoutBuilder(
                builder:
                    (_, c) => PassportStampFrame(
                      imageUrl: site?.imageUrl,
                      beenHere: stamp.beenHere,
                      size: math.min(c.maxWidth, 96),
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                stamp.solved ? HeritageScore.starLine(stamp.stars) : 'Met',
                style: TextStyle(
                  color: stamp.solved ? kHeritageStarGold : null,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                passportDateLabel(stamp.date),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
