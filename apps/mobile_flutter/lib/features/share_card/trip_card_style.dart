import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:shared_models/shared_models.dart';

import '../../core/country_names.dart';
import '../travel_timeline/country_scene_icons.dart' show flagEmoji;
import 'lit_globe_style.dart' show ShareCardColors, kShareDisplayFont;
import 'share_card_data.dart';
import 'share_card_style.dart';

/// Everything the Trip share card shows about one trip (M333, ADR-197).
///
/// Pure data: no photos, no location. The photos the person picks are passed
/// to [TripCardStyle] as decoded pixels, so nothing else about them (EXIF,
/// GPS, asset ids) can reach the exported image.
class TripCardData {
  const TripCardData({
    required this.countryCode,
    required this.startedOn,
    required this.endedOn,
    this.photoCount = 0,
    this.unescoCount = 0,
    this.placeCount = 0,
    this.isFirstVisit = false,
  });

  /// Builds the card data for [trip].
  factory TripCardData.fromTrip(
    TripRecord trip, {
    bool isFirstVisit = false,
    int unescoCount = 0,
    int placeCount = 0,
  }) => TripCardData(
    countryCode: trip.countryCode.toUpperCase(),
    startedOn: trip.startedOn,
    endedOn: trip.endedOn,
    photoCount: trip.photoCount,
    unescoCount: unescoCount,
    placeCount: placeCount,
    isFirstVisit: isFirstVisit,
  );

  /// The most photos a Trip card holds.
  static const int maxPhotos = 4;

  final String countryCode;
  final DateTime startedOn;
  final DateTime endedOn;
  final int photoCount;
  final int unescoCount;
  final int placeCount;
  final bool isFirstVisit;

  String get countryName => kCountryNames[countryCode] ?? countryCode;

  /// Whole nights between the first and last day (0 for a day trip).
  int get nights {
    final a = DateTime.utc(startedOn.year, startedOn.month, startedOn.day);
    final b = DateTime.utc(endedOn.year, endedOn.month, endedOn.day);
    final n = b.difference(a).inDays;
    return n < 0 ? 0 : n;
  }

  /// "Day trip", "1 night", "7 nights".
  String get nightsLabel => switch (nights) {
    0 => 'Day trip',
    1 => '1 night',
    final n => '$n nights',
  };

  /// "2 Apr 2023", "2–9 Apr 2023", "28 Mar – 4 Apr 2023" or
  /// "30 Dec 2023 – 2 Jan 2024".
  String get dateRangeLabel {
    final a = startedOn, b = endedOn;
    final full = DateFormat('d MMM yyyy');
    if (a.year == b.year && a.month == b.month && a.day == b.day) {
      return full.format(a);
    }
    if (a.year == b.year && a.month == b.month) {
      return '${a.day}–${full.format(b)}';
    }
    if (a.year == b.year) {
      return '${DateFormat('d MMM').format(a)} – ${full.format(b)}';
    }
    return '${full.format(a)} – ${full.format(b)}';
  }

  /// The highlight chips, in order: first visit, nights, photos, places,
  /// UNESCO. Zero counts are left out.
  List<String> get highlights => [
    if (isFirstVisit) 'First visit',
    nightsLabel,
    if (photoCount > 0) '$photoCount ${photoCount == 1 ? 'photo' : 'photos'}',
    if (placeCount > 0) '$placeCount ${placeCount == 1 ? 'region' : 'regions'}',
    if (unescoCount > 0) '$unescoCount UNESCO',
  ];

  /// The share text that travels with the image. Names the country and the
  /// month only; never a place or coordinates.
  String get shareText =>
      'My trip to $countryName, ${DateFormat('MMMM yyyy').format(startedOn)} '
      '· mapped by Roavvy · roavvy.com';

  /// At most [maxPhotos] of [picked], in the order picked.
  static List<T> clampPhotos<T>(List<T> picked) =>
      picked.length <= maxPhotos ? picked : picked.sublist(0, maxPhotos);
}

/// The Trip card (M333): up to four of the person's own photos from the
/// trip, the country and dates, and the trip's highlights. With no photos it
/// shows the flag instead, so the card always looks complete.
///
/// [photos] are already-decoded pixels: the renderer draws them onto a fresh
/// canvas and encodes a PNG, so no EXIF or location metadata from the
/// originals is carried over.
class TripCardStyle extends ShareCardStyle {
  TripCardStyle(this.trip, {List<ui.Image> photos = const []})
    : photos = TripCardData.clampPhotos(photos);

  final TripCardData trip;
  final List<ui.Image> photos;

  @override
  String get id => 'trip';

  @override
  String get label => 'Trip';

  static const double _margin = 72;
  static const double _gap = 14;

  /// The photo area for [format].
  static Rect photoRect(ShareCardFormat format) {
    final top = format.top + 92;
    final height = format == ShareCardFormat.story ? 900.0 : 700.0;
    return Rect.fromLTWH(
      _margin,
      top,
      format.width - _margin * 2,
      height.toDouble(),
    );
  }

  /// Where each of [count] photos goes inside [area].
  static List<Rect> photoSlots(Rect area, int count) {
    const g = _gap;
    switch (count) {
      case <= 0:
        return const [];
      case 1:
        return [area];
      case 2:
        final w = (area.width - g) / 2;
        return [
          Rect.fromLTWH(area.left, area.top, w, area.height),
          Rect.fromLTWH(area.left + w + g, area.top, w, area.height),
        ];
      case 3:
        final big = (area.width - g) * 0.6;
        final small = area.width - g - big;
        final h = (area.height - g) / 2;
        return [
          Rect.fromLTWH(area.left, area.top, big, area.height),
          Rect.fromLTWH(area.left + big + g, area.top, small, h),
          Rect.fromLTWH(area.left + big + g, area.top + h + g, small, h),
        ];
      default:
        final w = (area.width - g) / 2;
        final h = (area.height - g) / 2;
        return [
          for (var row = 0; row < 2; row++)
            for (var col = 0; col < 2; col++)
              Rect.fromLTWH(
                area.left + col * (w + g),
                area.top + row * (h + g),
                w,
                h,
              ),
        ];
    }
  }

  @override
  void paint(
    Canvas canvas,
    ShareCardData data,
    ShareCardFormat format, {
    double t = 1,
  }) {
    final size = format.size;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height),
          const [
            ShareCardColors.nightLift,
            ShareCardColors.night,
            ShareCardColors.nightDeep,
          ],
          const [0.0, 0.45, 1.0],
        ),
    );

    _paintTopLine(canvas, format, size);
    final area = photoRect(format);
    if (photos.isEmpty) {
      _paintFlag(canvas, area);
    } else {
      _paintPhotos(canvas, area);
    }
    _paintTitle(canvas, format, size, area);
    _paintFooter(canvas, format, size);
  }

  void _paintTopLine(Canvas canvas, ShareCardFormat format, Size size) {
    _text(
      canvas,
      'MY TRIP  ·  ${trip.startedOn.year}',
      Offset(_margin, format.top + 12),
      const TextStyle(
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
      Offset(size.width - _margin, format.top + 8),
      const TextStyle(
        fontFamily: kShareDisplayFont,
        color: ShareCardColors.gold,
        fontSize: 36,
        letterSpacing: 3,
      ),
      align: TextAlign.right,
    );
  }

  void _paintPhotos(Canvas canvas, Rect area) {
    final slots = photoSlots(area, photos.length);
    for (var i = 0; i < slots.length; i++) {
      final slot = slots[i];
      final image = photos[i];
      final rrect = RRect.fromRectAndRadius(slot, const Radius.circular(28));
      canvas.save();
      canvas.clipRRect(rrect);
      canvas.drawRect(slot, Paint()..color = ShareCardColors.tile);
      paintImage(
        canvas: canvas,
        rect: slot,
        image: image,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.high,
      );
      canvas.restore();
    }
  }

  void _paintFlag(Canvas canvas, Rect area) {
    final rrect = RRect.fromRectAndRadius(area, const Radius.circular(28));
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = ui.Gradient.radial(
          area.center,
          math.max(area.width, area.height) * 0.6,
          [ShareCardColors.gold.withValues(alpha: 0.28), ShareCardColors.tile],
        ),
    );
    final emoji = flagEmoji(trip.countryCode);
    final tp = TextPainter(
      text: TextSpan(text: emoji, style: const TextStyle(fontSize: 300)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset(
        area.center.dx - tp.width / 2,
        area.center.dy - tp.height / 2 - 20,
      ),
    );
  }

  void _paintTitle(
    Canvas canvas,
    ShareCardFormat format,
    Size size,
    Rect area,
  ) {
    final maxW = size.width - _margin * 2;
    var y = area.bottom + 48;
    final title = _text(
      canvas,
      trip.countryName,
      Offset(_margin - 4, y),
      const TextStyle(
        fontFamily: kShareDisplayFont,
        color: ShareCardColors.white,
        fontSize: 96,
        height: 1.0,
      ),
      maxWidth: maxW,
      shrinkToFit: true,
    );
    y += title.height + 18;
    final dates = _text(
      canvas,
      trip.dateRangeLabel,
      Offset(_margin, y),
      const TextStyle(
        color: ShareCardColors.soft,
        fontSize: 38,
        fontWeight: FontWeight.w600,
      ),
      maxWidth: maxW,
    );
    y += dates.height + 30;

    var x = _margin;
    final highlights = trip.highlights;
    for (var i = 0; i < highlights.length; i++) {
      final first = trip.isFirstVisit && i == 0;
      final fg = first ? ShareCardColors.night : ShareCardColors.white;
      final bg =
          first
              ? ShareCardColors.gold
              : ShareCardColors.white.withValues(alpha: 0.12);
      final tp = _layoutText(
        highlights[i],
        TextStyle(color: fg, fontSize: 30, fontWeight: FontWeight.w700),
      );
      final w = tp.width + 44;
      if (x + w > size.width - _margin) {
        x = _margin;
        y += 62 + 14;
      }
      if (y + 62 > size.height - format.bottom - 60) break;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, w, 62),
          const Radius.circular(31),
        ),
        Paint()..color = bg,
      );
      tp.paint(canvas, Offset(x + 22, y + (62 - tp.height) / 2));
      x += w + 14;
    }
  }

  void _paintFooter(Canvas canvas, ShareCardFormat format, Size size) {
    _text(
      canvas,
      'My travels with Roavvy  ·  roavvy.com',
      Offset(size.width / 2, size.height - format.bottom - 46),
      const TextStyle(
        color: ShareCardColors.faint,
        fontSize: 26,
        fontWeight: FontWeight.w500,
        letterSpacing: 1,
      ),
      align: TextAlign.center,
    );
  }

  // ── Text helpers (as in LitGlobeStyle) ─────────────────────────────────

  static TextPainter _layoutText(
    String text,
    TextStyle style, {
    double maxWidth = double.infinity,
  }) => TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    maxLines: 1,
    ellipsis: '…',
  )..layout(maxWidth: maxWidth);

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
      while (tp.width > maxWidth && (s.fontSize ?? 14) > 28) {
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
