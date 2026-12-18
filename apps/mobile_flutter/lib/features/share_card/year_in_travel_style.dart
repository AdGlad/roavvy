import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:shared_models/shared_models.dart';

import '../celebration/scan_celebration_events.dart' show recordTitle;
import '../journey/model/year_in_travel.dart';
import '../journey/model/year_in_travel_copy.dart';
import '../journey/widgets/journey_record_node.dart' show recordValueLabel;
import '../travel_timeline/country_scene_icons.dart' show flagEmoji;
import 'lit_globe_style.dart';
import 'share_card_data.dart';
import 'share_card_style.dart';

/// The slides of the Year in Travel story (M339, building on M310).
enum YearSlideKind {
  /// Countries, trips and nights away (or the home-year opener).
  intro,

  /// First visits; "old favourites" when every country was a return.
  firstVisits,

  /// The biggest trip unit.
  biggestTrip,

  /// Records set this year; the year at a glance when none were.
  records,

  /// The map lit up (the M304 Lit Globe for the year).
  map,

  /// "You travel like" with the traveller persona.
  persona,

  /// Home year only: "Planning next year?".
  nextYear,
}

/// Year in Travel slide colours: deep teal (records teal, darkened).
class YearSlideColors {
  const YearSlideColors._();
  static const tealLift = Color(0xFF14605C);
  static const teal = Color(0xFF0B3B3A);
  static const tealDeep = Color(0xFF051E1E);
  static const tile = Color(0x1FFFFFFF);
}

/// One Year in Travel slide as a share card, so each slide can be shared on
/// its own at 1080×1920 (ADR-193). Every slide names the year and Roavvy, so
/// it makes sense when it is the only one posted.
///
/// The [YearSlideKind.map] slide draws [globe] with the [ShareCardData]
/// passed to [paint] ([yearMapData]); the other slides read only [data].
class YearInTravelSlideStyle extends ShareCardStyle {
  const YearInTravelSlideStyle(this.data, this.kind, {this.globe});

  final YearInTravelData data;
  final YearSlideKind kind;
  final LitGlobeStyle? globe;

  /// The slides for [d], in order: six for a travel year, four for a home
  /// year.
  static List<YearSlideKind> slidesFor(YearInTravelData d) =>
      d.isHomeYear
          ? const [
            YearSlideKind.intro,
            YearSlideKind.map,
            YearSlideKind.persona,
            YearSlideKind.nextYear,
          ]
          : const [
            YearSlideKind.intro,
            YearSlideKind.firstVisits,
            YearSlideKind.biggestTrip,
            YearSlideKind.records,
            YearSlideKind.map,
            YearSlideKind.persona,
          ];

  /// The map slide's card data: this year's countries, or every country so
  /// far in a home year.
  static ShareCardData yearMapData(YearInTravelData d) {
    final codes = d.isHomeYear ? d.allTimeCodes : d.countryCodes.toSet();
    return ShareCardData(
      visitedCodes: codes,
      continentCount:
          {
            for (final c in codes)
              if (kCountryContinent[c] != null) kCountryContinent[c]!,
          }.length,
      tripCount: d.tripCount,
      latestYear: d.year,
      displayName: d.isHomeYear ? 'My world' : 'My year in travel',
      firstVisitOrder: [
        ...d.countryCodes,
        ...codes.where((c) => !d.countryCodes.contains(c)),
      ],
    );
  }

  @override
  String get id => 'year_${data.year}_${kind.name}';

  @override
  String get label => switch (kind) {
    YearSlideKind.intro => 'Your year',
    YearSlideKind.firstVisits =>
      data.firstVisitCodes.isEmpty ? 'Old favourites' : 'First visits',
    YearSlideKind.biggestTrip => 'Biggest trip',
    YearSlideKind.records => data.records.isEmpty ? 'At a glance' : 'Records',
    YearSlideKind.map => 'Your map',
    YearSlideKind.persona => 'Your persona',
    YearSlideKind.nextYear => 'Next year',
  };

  static const double _margin = 72;

  /// A count-up number at beat progress [t] (M347): the final value at
  /// t = 1, which is what share images always use.
  static String _count(int value, double t) =>
      t >= 1 ? '$value' : '${(value * t.clamp(0.0, 1.0)).round()}';

  /// [t] is the slide's beat progress on screen (M347 count-up and persona
  /// reveal); exports paint the final state (t = 1).
  @override
  void paint(
    Canvas canvas,
    ShareCardData data,
    ShareCardFormat format, {
    double t = 1,
  }) {
    final size = format.size;
    if (kind == YearSlideKind.map && globe != null) {
      globe!.paint(canvas, data, format, t: t);
      return;
    }
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height),
          const [
            YearSlideColors.tealLift,
            YearSlideColors.teal,
            YearSlideColors.tealDeep,
          ],
          const [0.0, 0.45, 1.0],
        ),
    );
    _paintTopLine(canvas, format, size);
    final top = format.top + 130;
    switch (kind) {
      case YearSlideKind.intro:
        _paintIntro(canvas, format, size, top, t);
      case YearSlideKind.firstVisits:
        _paintFirstVisits(canvas, format, size, top, t);
      case YearSlideKind.biggestTrip:
        _paintBiggestTrip(canvas, format, size, top);
      case YearSlideKind.records:
        _paintRecords(canvas, format, size, top);
      case YearSlideKind.map:
        _paintMapFallback(canvas, format, size, top, t);
      case YearSlideKind.persona:
        _paintPersona(canvas, format, size, top, t);
      case YearSlideKind.nextYear:
        _paintNextYear(canvas, format, size, top);
    }
    _paintFooter(canvas, format, size);
  }

  // ── Slides ──────────────────────────────────────────────────────────────

  double get _maxW => 1080 - _margin * 2;

  void _paintIntro(Canvas c, ShareCardFormat f, Size size, double y, double t) {
    final d = data;
    y += _label(c, 'YOUR ${d.year} IN TRAVEL', y) + 40;
    if (d.isHomeYear) {
      y += _heading(c, 'A home year', y, fontSize: 130) + 30;
      y +=
          _body(
            c,
            '${d.year} was for rest, plans and daydreams.',
            y,
            maxLines: 3,
          ) +
          60;
      if (d.allTimeCountryCount > 0) {
        y += _hero(c, _count(d.allTimeCountryCount, t), y) + 10;
        _body(
          c,
          '${d.allTimeCountryCount == 1 ? 'country' : 'countries'} so far  ·  '
          '${d.worldPercentLabel} of the world',
          y,
        );
      }
      return;
    }
    y += _hero(c, _count(d.countryCount, t), y) + 10;
    y +=
        _heading(
          c,
          d.countryCount == 1 ? 'country' : 'countries',
          y,
          fontSize: 86,
        ) +
        40;
    y += _body(c, YearInTravelCopy.summaryLine(d), y, maxLines: 2) + 50;
    _chips(
      c,
      [for (final cont in d.continents) (cont, d.newContinents.contains(cont))],
      y,
      size.height - f.bottom - 120,
    );
  }

  void _paintFirstVisits(
    Canvas c,
    ShareCardFormat f,
    Size size,
    double y,
    double t,
  ) {
    final d = data;
    final fresh = d.firstVisitCodes.isNotEmpty;
    final codes = fresh ? d.firstVisitCodes : d.countryCodes;
    y += _label(c, fresh ? 'FIRST VISITS · ${d.year}' : 'OLD FAVOURITES', y);
    y += 40;
    if (fresh) {
      y += _hero(c, _count(codes.length, t), y) + 10;
      y +=
          _heading(
            c,
            codes.length == 1 ? 'new country' : 'new countries',
            y,
            fontSize: 76,
          ) +
          50;
    } else {
      y += _heading(c, 'Back to the places you love', y, fontSize: 90) + 50;
    }
    _flagRows(c, codes, y, size.height - f.bottom - 120);
  }

  void _paintBiggestTrip(Canvas c, ShareCardFormat f, Size size, double y) {
    final b = data.biggestTrip;
    y += _label(c, 'BIGGEST TRIP · ${data.year}', y) + 50;
    if (b == null) return;
    final flags = b.countryCodes.take(5).map(flagEmoji).join(' ');
    y +=
        _text(
          c,
          flags,
          Offset(_margin, y),
          const TextStyle(fontSize: 120),
        ).height;
    y += 40;
    final title =
        b.countryCodes.length == 1
            ? YearInTravelCopy.country(b.countryCodes.first)
            : '${b.countryCodes.length} countries';
    y += _heading(c, title, y, fontSize: 104) + 30;
    final nights =
        b.nights == 0
            ? 'A day trip'
            : YearInTravelCopy.plural(b.nights, 'night');
    y +=
        _text(
          c,
          nights,
          Offset(_margin - 4, y),
          const TextStyle(
            fontFamily: kShareDisplayFont,
            color: ShareCardColors.gold,
            fontSize: 120,
            height: 1.0,
          ),
          maxWidth: _maxW,
          shrinkToFit: true,
        ).height;
    y += 30;
    y += _body(c, YearInTravelCopy.dateRange(b.start, b.end), y) + 40;
    if (b.countryCodes.length > 1) {
      _body(
        c,
        b.countryCodes.map(YearInTravelCopy.country).join('  ·  '),
        y,
        maxLines: 4,
      );
    }
  }

  void _paintRecords(Canvas c, ShareCardFormat f, Size size, double y) {
    final d = data;
    final bottom = size.height - f.bottom - 120;
    if (d.records.isEmpty) {
      y += _label(c, '${d.year} AT A GLANCE', y) + 50;
      for (final (value, label) in [
        (
          '${d.continents.length}',
          d.continents.length == 1 ? 'continent' : 'continents',
        ),
        ('${d.nightsAway}', d.nightsAway == 1 ? 'night away' : 'nights away'),
        ('${d.allTimeCountryCount}', 'countries so far'),
      ]) {
        y += _statRow(c, value, label, y) + 28;
      }
      y += 40;
      _seasonsRow(c, y, bottom);
      return;
    }
    y += _label(c, 'RECORDS SET IN ${d.year}', y) + 50;
    for (final r in d.records) {
      if (y + 170 > bottom) break;
      final rec = r.record;
      final compass =
          rec.id.startsWith('record_furthest') && r.countryCode != null;
      final value =
          compass
              ? YearInTravelCopy.country(r.countryCode!)
              : recordValueLabel(rec);
      final rect = Rect.fromLTWH(_margin, y, _maxW, 150);
      c.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(28)),
        Paint()..color = YearSlideColors.tile,
      );
      _text(
        c,
        '🏆',
        Offset(_margin + 28, y + 40),
        const TextStyle(fontSize: 60),
      );
      _text(
        c,
        recordTitle(rec.id),
        Offset(_margin + 120, y + 26),
        const TextStyle(
          color: ShareCardColors.soft,
          fontSize: 34,
          fontWeight: FontWeight.w600,
        ),
        maxWidth: _maxW - 150,
      );
      _text(
        c,
        value,
        Offset(_margin + 120, y + 72),
        const TextStyle(
          fontFamily: kShareDisplayFont,
          color: ShareCardColors.gold,
          fontSize: 50,
          height: 1.0,
        ),
        maxWidth: _maxW - 150,
        shrinkToFit: true,
      );
      y += 150 + 24;
    }
  }

  void _paintMapFallback(
    Canvas c,
    ShareCardFormat f,
    Size size,
    double y,
    double t,
  ) {
    // Without polygons (tests, dev entrypoints) the map slide is the count.
    y += _label(c, 'MY ${data.year} MAP', y) + 40;
    final n = data.isHomeYear ? data.allTimeCountryCount : data.countryCount;
    y += _hero(c, _count(n, t), y) + 10;
    _heading(
      c,
      n == 1 ? 'country lit up' : 'countries lit up',
      y,
      fontSize: 76,
    );
  }

  void _paintPersona(
    Canvas c,
    ShareCardFormat f,
    Size size,
    double y,
    double t,
  ) {
    final d = data;
    // Reveal (M347): the ring fills over the first 75% of the beat, then
    // the name fades in. t = 1 is the final card.
    final ring = t >= 1 ? 1.0 : (t / 0.75).clamp(0.0, 1.0);
    final name = t >= 1 ? 1.0 : ((t - 0.75) / 0.25).clamp(0.0, 1.0);
    y += _label(c, 'MY ${d.year} IN TRAVEL', y) + 60;
    // Emblem.
    const r = 150.0;
    final centre = Offset(size.width / 2, y + r);
    c.drawCircle(
      centre,
      r,
      Paint()
        ..shader = ui.Gradient.radial(centre, r, [
          ShareCardColors.gold.withValues(alpha: 0.35),
          YearSlideColors.tile,
        ]),
    );
    c.drawArc(
      Rect.fromCircle(center: centre, radius: r),
      -math.pi / 2,
      math.pi * 2 * ring,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..color = ShareCardColors.gold,
    );
    final glyph = _layoutText(
      personaGlyph(d.persona),
      const TextStyle(fontSize: 150),
    );
    glyph.paint(
      c,
      Offset(centre.dx - glyph.width / 2, centre.dy - glyph.height / 2),
    );
    y += r * 2 + 70;
    y +=
        _text(
          c,
          'You travel like',
          Offset(size.width / 2, y),
          const TextStyle(
            color: ShareCardColors.soft,
            fontSize: 48,
            fontWeight: FontWeight.w600,
          ),
          align: TextAlign.center,
        ).height;
    y += 20;
    y +=
        _text(
          c,
          d.persona.title,
          Offset(size.width / 2, y),
          TextStyle(
            fontFamily: kShareDisplayFont,
            color: ShareCardColors.white.withValues(alpha: name),
            fontSize: 112,
            height: 1.0,
          ),
          maxWidth: _maxW,
          align: TextAlign.center,
          shrinkToFit: true,
        ).height;
    y += 40;
    y +=
        _centred(
          c,
          YearInTravelCopy.personaTagline(d.persona),
          y,
          const TextStyle(
            color: ShareCardColors.white,
            fontSize: 44,
            fontWeight: FontWeight.w600,
          ),
        ) +
        20;
    y +=
        _centred(
          c,
          YearInTravelCopy.personaReason(d),
          y,
          const TextStyle(
            color: ShareCardColors.gold,
            fontSize: 44,
            fontWeight: FontWeight.w700,
          ),
        ) +
        70;
    _seasonsRow(c, y, size.height - f.bottom - 120);
  }

  void _paintNextYear(Canvas c, ShareCardFormat f, Size size, double y) {
    y += _label(c, 'LOOKING AHEAD', y) + 50;
    y += _heading(c, 'Planning ${data.year + 1}?', y, fontSize: 110) + 40;
    y +=
        _body(
          c,
          'Your next new place is out there. Roavvy will light it up.',
          y,
          maxLines: 3,
        ) +
        70;
    _seasonsRow(c, y, size.height - f.bottom - 120);
  }

  // ── Pieces ──────────────────────────────────────────────────────────────

  /// The emblem glyph for each persona.
  static String personaGlyph(TravellerPersona p) => switch (p) {
    TravellerPersona.collector => '🌍',
    TravellerPersona.trailblazer => '🧭',
    TravellerPersona.deepDiver => '🤿',
    TravellerPersona.returner => '💛',
    TravellerPersona.weekender => '🎒',
    TravellerPersona.homeYear => '🏡',
  };

  void _seasonsRow(Canvas c, double y, double bottom) {
    final years = data.seasonYears;
    if (years.isEmpty || y + 200 > bottom) {
      if (y + 60 <= bottom) _body(c, YearInTravelCopy.seasonLine(data), y);
      return;
    }
    y += _label(c, 'TRAVEL SEASONS', y) + 26;
    const dot = 34.0;
    final step = _maxW / 5;
    for (var i = 0; i < years.length; i++) {
      final s = years[i];
      final cx = _margin + step * (i + 0.5);
      final hit = s.hasNewPlace;
      final p =
          Paint()
            ..color = hit ? ShareCardColors.gold : ShareCardColors.faint
            ..style = hit ? PaintingStyle.fill : PaintingStyle.stroke
            ..strokeWidth = 5;
      c.drawCircle(Offset(cx, y + dot), dot, p);
      _text(
        c,
        '${s.year}',
        Offset(cx, y + dot * 2 + 14),
        TextStyle(
          color: hit ? ShareCardColors.white : ShareCardColors.faint,
          fontSize: 28,
          fontWeight: FontWeight.w700,
        ),
        align: TextAlign.center,
      );
    }
    y += dot * 2 + 70;
    _body(c, YearInTravelCopy.seasonLine(data), y);
  }

  void _flagRows(Canvas c, List<String> codes, double y, double bottom) {
    const rowH = 104.0;
    final fit = math.max(1, ((bottom - y) / rowH).floor());
    final shown = codes.length > fit ? fit - 1 : codes.length;
    for (var i = 0; i < shown; i++) {
      _text(
        c,
        flagEmoji(codes[i]),
        Offset(_margin, y + i * rowH),
        const TextStyle(fontSize: 70),
      );
      _text(
        c,
        YearInTravelCopy.country(codes[i]),
        Offset(_margin + 120, y + i * rowH + 14),
        const TextStyle(
          color: ShareCardColors.white,
          fontSize: 48,
          fontWeight: FontWeight.w700,
        ),
        maxWidth: _maxW - 120,
      );
    }
    if (shown < codes.length) {
      _body(c, '+${codes.length - shown} more', y + shown * rowH + 14);
    }
  }

  void _chips(Canvas c, List<(String, bool)> chips, double y, double bottom) {
    var x = _margin;
    for (final (label, isNew) in chips) {
      final text = isNew ? '$label  ·  new' : label;
      final tp = _layoutText(
        text,
        TextStyle(
          color: isNew ? ShareCardColors.night : ShareCardColors.white,
          fontSize: 32,
          fontWeight: FontWeight.w700,
        ),
      );
      final w = tp.width + 48;
      if (x + w > 1080 - _margin) {
        x = _margin;
        y += 80;
      }
      if (y + 66 > bottom) break;
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, w, 66),
          const Radius.circular(33),
        ),
        Paint()..color = isNew ? ShareCardColors.gold : YearSlideColors.tile,
      );
      tp.paint(c, Offset(x + 24, y + (66 - tp.height) / 2));
      x += w + 16;
    }
  }

  double _statRow(Canvas c, String value, String label, double y) {
    final v = _text(
      c,
      value,
      Offset(_margin - 4, y),
      const TextStyle(
        fontFamily: kShareDisplayFont,
        color: ShareCardColors.gold,
        fontSize: 110,
        height: 1.0,
      ),
    );
    _text(
      c,
      label,
      Offset(_margin + v.width + 30, y + 40),
      const TextStyle(
        color: ShareCardColors.white,
        fontSize: 48,
        fontWeight: FontWeight.w700,
      ),
      maxWidth: _maxW - v.width - 30,
    );
    return v.height;
  }

  double _label(Canvas c, String text, double y) =>
      _text(
        c,
        text,
        Offset(_margin, y),
        const TextStyle(
          color: ShareCardColors.gold,
          fontSize: 32,
          fontWeight: FontWeight.w700,
          letterSpacing: 5,
        ),
        maxWidth: _maxW,
      ).height;

  double _hero(Canvas c, String text, double y) =>
      _text(
        c,
        text,
        Offset(_margin - 8, y),
        const TextStyle(
          fontFamily: kShareDisplayFont,
          color: ShareCardColors.gold,
          fontSize: 280,
          height: 1.0,
          letterSpacing: -8,
        ),
      ).height;

  double _heading(Canvas c, String text, double y, {double fontSize = 96}) =>
      _wrapped(
        c,
        text,
        y,
        TextStyle(
          fontFamily: kShareDisplayFont,
          color: ShareCardColors.white,
          fontSize: fontSize,
          height: 1.05,
        ),
        maxLines: 2,
      );

  double _body(Canvas c, String text, double y, {int maxLines = 1}) => _wrapped(
    c,
    text,
    y,
    const TextStyle(
      color: ShareCardColors.soft,
      fontSize: 42,
      fontWeight: FontWeight.w600,
      height: 1.25,
    ),
    maxLines: maxLines,
  );

  double _wrapped(
    Canvas c,
    String text,
    double y,
    TextStyle style, {
    int maxLines = 2,
  }) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: maxLines,
      ellipsis: '…',
    )..layout(maxWidth: _maxW);
    tp.paint(c, Offset(_margin, y));
    return tp.height;
  }

  double _centred(Canvas c, String text, double y, TextStyle style) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: _maxW);
    tp.paint(c, Offset(_margin + (_maxW - tp.width) / 2, y));
    return tp.height;
  }

  void _paintTopLine(Canvas canvas, ShareCardFormat format, Size size) {
    _text(
      canvas,
      'MY ${data.year} IN TRAVEL',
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

  void _paintFooter(Canvas canvas, ShareCardFormat format, Size size) {
    _text(
      canvas,
      'My ${data.year} in travel with Roavvy  ·  roavvy.com',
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
