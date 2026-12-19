import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:country_lookup/country_lookup.dart' show CountryPolygon;
import 'package:flutter/animation.dart' show Curves;
import 'package:flutter/painting.dart';
import 'package:shared_models/shared_models.dart';

import '../celebration/scan_celebration_events.dart' show recordTitle;
import '../journey/model/year_in_travel.dart';
import '../journey/model/year_in_travel_copy.dart';
import '../journey/recap/recap_script.dart';
import '../journey/recap/recap_theme.dart';
import '../journey/widgets/journey_record_node.dart' show recordValueLabel;
import '../map/country_centroids.dart';
import '../travel_timeline/country_scene_icons.dart' show flagEmoji;
import 'share_card_data.dart';
import 'share_card_style.dart';

/// The slides of the Year in Travel story (M339; redesigned in M348).
enum YearSlideKind {
  /// "Your 2026 in travel" (or "so far" while the year runs).
  intro,

  /// Where you went: the count, flags stamping in, new continents.
  firstVisits,

  /// The year's stops on the map in date order, the route drawing in.
  route,

  /// The biggest trip unit.
  biggestTrip,

  /// Month strip, nights, photos and "compared with last year".
  numbers,

  /// World share ring and per-continent bars.
  progress,

  /// Records set this year (up to three hexagons).
  records,

  /// Home year: the places you've been, lit on the map.
  map,

  /// "You travel like" with the persona and its reason.
  persona,

  /// Home year only: "Planning next year?" (until M351's next slide).
  nextYear,
}

/// The renderer for a recap slide kind, or null when the kind has no
/// renderer yet (guess, trip of the year, next and share: M349–M351).
YearSlideKind? yearSlideKindOf(RecapSlideKind kind) => switch (kind) {
  RecapSlideKind.intro => YearSlideKind.intro,
  RecapSlideKind.firstVisits => YearSlideKind.firstVisits,
  RecapSlideKind.route => YearSlideKind.route,
  RecapSlideKind.biggestTrip => YearSlideKind.biggestTrip,
  RecapSlideKind.numbers => YearSlideKind.numbers,
  RecapSlideKind.progress => YearSlideKind.progress,
  RecapSlideKind.records => YearSlideKind.records,
  RecapSlideKind.map => YearSlideKind.map,
  RecapSlideKind.persona => YearSlideKind.persona,
  RecapSlideKind.nextYear => YearSlideKind.nextYear,
  // M351: the Next slide is interactive on screen; its card is this one.
  RecapSlideKind.next => YearSlideKind.nextYear,
  _ => null,
};

/// The chapter (ground) each slide belongs to.
RecapChapter recapChapterOf(YearSlideKind k) => switch (k) {
  YearSlideKind.intro => RecapChapter.opening,
  YearSlideKind.firstVisits => RecapChapter.where,
  YearSlideKind.route || YearSlideKind.map => RecapChapter.route,
  YearSlideKind.biggestTrip => RecapChapter.trips,
  YearSlideKind.numbers || YearSlideKind.progress => RecapChapter.numbers,
  YearSlideKind.records => RecapChapter.records,
  YearSlideKind.persona => RecapChapter.you,
  YearSlideKind.nextYear => RecapChapter.next,
};

/// Flag stamp timing (plan motion table): each flag scales 1.3 → 1.0 over
/// [flagMs], one every [staggerMs]; at most [maxCircles] circles, the last
/// one "+N" when there are more. A new continent callout follows.
abstract final class RecapStamp {
  static const int staggerMs = 120;
  static const int flagMs = 360;
  static const int calloutMs = 500;
  static const int maxCircles = 12;

  /// Circles drawn for [n] countries (the last is "+N" when n > max).
  static int circles(int n) => math.min(n, maxCircles);

  /// Flags shown as flags (the rest fold into "+N").
  static int flagsShown(int n) => n > maxCircles ? maxCircles - 1 : n;

  /// The stamp beat's length in ms.
  static int totalMs(int n, {bool callout = false}) {
    final c = circles(n);
    if (c == 0) return callout ? calloutMs : 0;
    return (c - 1) * staggerMs + flagMs + (callout ? calloutMs : 0);
  }

  /// Fractions of the beat at which each circle lands (for the haptic).
  static List<double> marks(int n, {bool callout = false}) {
    final total = totalMs(n, callout: callout);
    if (total == 0) return const [];
    return [
      for (var i = 0; i < circles(n); i++) (i * staggerMs + flagMs) / total,
    ];
  }

  /// Progress (0–1) of circle [i] at beat progress [t].
  static double progressOf(int i, int n, double t, {bool callout = false}) {
    if (t >= 1) return 1;
    final ms = t * totalMs(n, callout: callout);
    return ((ms - i * staggerMs) / flagMs).clamp(0.0, 1.0);
  }

  /// Progress (0–1) of the callout at beat progress [t].
  static double calloutOf(int n, double t) {
    if (t >= 1) return 1;
    final total = totalMs(n, callout: true);
    return ((t * total - (total - calloutMs)) / calloutMs).clamp(0.0, 1.0);
  }
}

/// "Compared with {previous year}" chips (M348): only gains and firsts,
/// never a loss; empty when there is no previous year to compare with.
List<String> recapCompareChips(YearInTravelData d) {
  final p = d.previous;
  if (p == null) return const [];
  final chips = <String>[];
  String signed(int n, String one, String many) => '+$n ${n == 1 ? one : many}';
  final dc = d.countryCount - p.countryCount;
  if (dc > 0) chips.add(signed(dc, 'country', 'countries'));
  final dt = d.tripCount - p.tripCount;
  if (dt > 0) chips.add(signed(dt, 'trip', 'trips'));
  final dn = d.nightsAway - p.nightsAway;
  if (dn > 0) chips.add(signed(dn, 'night', 'nights'));
  for (final c in d.newContinents) {
    chips.add('First time in $c');
  }
  if (chips.isEmpty) {
    chips.add(
      '${YearInTravelCopy.plural(p.countryCount, 'country', 'countries')} '
      'in ${p.year}',
    );
  }
  return chips;
}

/// "20,000".
String recapThousands(int n) {
  final s = n.abs().toString();
  final b = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

/// Bundled country outlines for the route and places maps, as (lat, lng)
/// rings with their bounds. Never network tiles.
class RecapWorldMap {
  RecapWorldMap(List<CountryPolygon> polygons) {
    for (final p in polygons) {
      if (p.vertices.length < 3 || p.isoCode == 'AQ') continue;
      var minLat = 90.0, maxLat = -90.0, minLng = 180.0, maxLng = -180.0;
      for (final v in p.vertices) {
        minLat = math.min(minLat, v.$1);
        maxLat = math.max(maxLat, v.$1);
        minLng = math.min(minLng, v.$2);
        maxLng = math.max(maxLng, v.$2);
      }
      rings.add((
        p.isoCode.toUpperCase(),
        p.vertices,
        Rect.fromLTRB(minLng, minLat, maxLng, maxLat),
      ));
    }
  }

  /// (country, ring, bounds as lng/lat rect).
  final List<(String, List<(double, double)>, Rect)> rings = [];
}

/// What a slide may draw besides the data: flag images, flag colours (the
/// biggest trip's colour field), the hero photo (screen only) and the map.
class RecapSlideAssets {
  const RecapSlideAssets({
    this.flags = const {},
    this.flagColours = const {},
    this.heroPhoto,
    this.worldMap,
    this.photos = const {},
    this.pickedPhoto,
  });

  static const none = RecapSlideAssets();

  /// Photo asset id → pixels (M349). Share cards may carry only the photos
  /// the user picked: see `RecapShareGuard.forShare`.
  final Map<String, ui.Image> photos;

  /// Country code → flag image (from the bundled flag SVGs).
  final Map<String, ui.Image> flags;

  /// Country code → up to four flag colours.
  final Map<String, List<Color>> flagColours;

  /// The biggest trip's hero photo. Drawn on screen only: share cards carry
  /// only photos the user picked (ADR-198; the picker is M349).
  final ui.Image? heroPhoto;

  final RecapWorldMap? worldMap;

  /// A photo the user picked (M349/M350). The only photo a share card may
  /// carry; on screen it wins over [heroPhoto].
  final ui.Image? pickedPhoto;

  RecapSlideAssets copyWith({
    Map<String, ui.Image>? flags,
    Map<String, List<Color>>? flagColours,
    ui.Image? heroPhoto,
    RecapWorldMap? worldMap,
    Map<String, ui.Image>? photos,
    ui.Image? pickedPhoto,
  }) => RecapSlideAssets(
    flags: flags ?? this.flags,
    flagColours: flagColours ?? this.flagColours,
    heroPhoto: heroPhoto ?? this.heroPhoto,
    worldMap: worldMap ?? this.worldMap,
    photos: photos ?? this.photos,
    pickedPhoto: pickedPhoto ?? this.pickedPhoto,
  );
}

/// One Year in Travel slide (M348 graphic system). The same code draws the
/// slide on screen at device size ([paintSlide]) and the 1080×1920 share
/// card ([paint]), so the share card is the slide. The share card adds a top
/// line and, in the bottom band where the screen has its actions, "made
/// with Roavvy".
class YearInTravelSlideStyle extends ShareCardStyle {
  const YearInTravelSlideStyle(
    this.data,
    this.kind, {
    this.assets = RecapSlideAssets.none,
    this.soFar = false,
    this.trip,
  });

  final YearInTravelData data;
  final YearSlideKind kind;
  final RecapSlideAssets assets;

  /// True while the year is still running ("Your 2026 so far").
  final bool soFar;

  /// On a [YearSlideKind.biggestTrip] card: the trip of the year to show
  /// instead of the biggest trip (M350 share slide).
  final YearTripUnit? trip;

  /// The slides for [d], in [RecapScript] order.
  static List<YearSlideKind> slidesFor(YearInTravelData d) => [
    for (final s in RecapScript.build(d))
      if (yearSlideKindOf(s.kind) case final k?) k,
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

  /// The slide's ground.
  RecapGround get ground =>
      recapGround(recapChapterOf(kind), persona: data.persona);

  @override
  String get id =>
      'year_${data.year}_${kind.name}${trip == null ? '' : '_toy'}';

  @override
  String get label => switch (kind) {
    YearSlideKind.intro => 'Your year',
    YearSlideKind.firstVisits => 'Where you went',
    YearSlideKind.route => 'Your route',
    YearSlideKind.biggestTrip => 'Biggest trip',
    YearSlideKind.numbers => 'Your numbers',
    YearSlideKind.progress => 'Your world',
    YearSlideKind.records => 'Records',
    YearSlideKind.map => 'Places you\'ve been',
    YearSlideKind.persona => 'Your persona',
    YearSlideKind.nextYear => 'Next year',
  };

  /// The emblem glyph for each persona.
  static String personaGlyph(TravellerPersona p) => switch (p) {
    TravellerPersona.collector => '🌍',
    TravellerPersona.trailblazer => '🧭',
    TravellerPersona.deepDiver => '🤿',
    TravellerPersona.returner => '💛',
    TravellerPersona.weekender => '🎒',
    TravellerPersona.homeYear => '🏡',
  };

  /// The share card: the slide at the format's size, final state by default.
  @override
  void paint(
    Canvas canvas,
    ShareCardData data,
    ShareCardFormat format, {
    double t = 1,
  }) => paintSlide(canvas, format.size, t: t, share: true);

  /// Where each flag sits on the slide at [size] (final state), in canvas
  /// pixels: the tap targets for "flip a flag" (M349).
  List<(String, Rect)> flagTargets(Size size) {
    final hits = <(String, Rect)>[];
    final rec = ui.PictureRecorder();
    paintSlide(Canvas(rec), size, flagHits: hits);
    rec.endRecording().dispose();
    return hits;
  }

  /// Draws the slide into [size] at beat progress [t]. [share] adds the
  /// share bands and leaves out the (unpicked) hero photo.
  void paintSlide(
    Canvas canvas,
    Size size, {
    double t = 1,
    bool share = false,
    List<(String, Rect)>? flagHits,
  }) {
    final p = _Pen(canvas, size)..flagHits = flagHits;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final g = ground;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, size.height), [
          g.top,
          g.bottom,
        ]),
    );
    final top = share ? RecapType.shareTop : 20.0;
    final bottom = share ? p.h - RecapType.shareBand : p.h - 16;
    final box = _Box(top, bottom);
    switch (kind) {
      case YearSlideKind.intro:
        _intro(p, box, t);
      case YearSlideKind.firstVisits:
        _whereYouWent(p, box, t);
      case YearSlideKind.route:
        _route(p, box, t);
      case YearSlideKind.biggestTrip:
        _biggestTrip(p, box, t, share);
      case YearSlideKind.numbers:
        _numbers(p, box, t);
      case YearSlideKind.progress:
        _progress(p, box, t);
      case YearSlideKind.records:
        _records(p, box, t);
      case YearSlideKind.map:
        _places(p, box, t);
      case YearSlideKind.persona:
        _persona(p, box, t);
      case YearSlideKind.nextYear:
        _next(p, box);
    }
    if (share) _shareBands(p, g);
    canvas.restore();
  }

  // ── Slides ──────────────────────────────────────────────────────────────

  static String _count(int value, double t) =>
      t >= 1 ? '$value' : '${(value * t.clamp(0.0, 1.0)).round()}';

  double _hero(_Box b) =>
      (b.height * 0.15).clamp(RecapType.heroMin, RecapType.heroMax);

  void _intro(_Pen p, _Box b, double t) {
    final d = data;
    var y = b.top + 8;
    if (soFar) {
      p.chip('SO FAR', _Pen.m, y, RecapColors.gold, RecapColors.navy);
      y += 40;
    } else {
      y += 12;
    }
    y += p.text(
      'Your',
      _Pen.m,
      y,
      p.body(RecapType.bodyLarge, RecapColors.white),
    );
    y += 4;
    final hero = _hero(b);
    y += p.text('${d.year}', _Pen.m - 3, y, p.display(hero, RecapColors.gold));
    y += 6;
    y += p.text(
      d.isHomeYear
          ? 'at home'
          : soFar
          ? 'in travel so far'
          : 'in travel',
      _Pen.m,
      y,
      p.display(RecapType.personaName, RecapColors.white),
      maxLines: 2,
      minPt: 24,
    );
    final tiles =
        d.isHomeYear
            ? [
              (_count(d.allTimeCountryCount, t), 'COUNTRIES SO FAR'),
              (d.worldPercentLabel, 'OF THE WORLD'),
            ]
            : [
              (
                _count(d.countryCount, t),
                d.countryCount == 1 ? 'COUNTRY' : 'COUNTRIES',
              ),
              (_count(d.tripCount, t), d.tripCount == 1 ? 'TRIP' : 'TRIPS'),
              (_count(d.nightsAway, t), 'NIGHTS AWAY'),
            ];
    const tileH = 96.0;
    final line =
        d.isHomeYear
            ? 'A home year: rest, plans and daydreams.'
            : d.continents.length > 1
            ? 'Across ${d.continents.length} continents'
            : d.continents.isEmpty
            ? ''
            : 'In ${d.continents.first}';
    final gap = ((b.bottom - y - tileH - 60) / 2).clamp(20.0, 90.0);
    y += gap;
    p.tiles(tiles, y, tileH);
    y += tileH + 18;
    if (line.isNotEmpty && y + 24 <= b.bottom) {
      p.text(
        line,
        _Pen.m,
        y,
        p.body(RecapType.body, RecapColors.soft),
        maxLines: 2,
      );
    }
  }

  void _whereYouWent(_Pen p, _Box b, double t) {
    final d = data;
    final codes = d.countryCodes;
    final fresh = d.firstVisitCodes.toSet();
    final callout = d.newContinents.isNotEmpty;
    var y = b.top + 8;
    y += p.text('WHERE YOU WENT', _Pen.m, y, p.label(RecapColors.gold)) + 14;
    final hero = _hero(b);
    y += p.text(
      '${d.countryCount}',
      _Pen.m - 3,
      y,
      p.display(hero, RecapColors.white),
    );
    y += 4;
    y += p.text(
      d.countryCount == 1 ? 'country' : 'countries',
      _Pen.m,
      y,
      p.display(RecapType.heading, RecapColors.white),
    );
    y += 8;
    y += p.text(
      fresh.isEmpty
          ? 'Back to the places you love'
          : fresh.length == d.countryCount
          ? fresh.length == 1
              ? 'For the first time'
              : 'All for the first time'
          : '${fresh.length} for the first time',
      _Pen.m,
      y,
      p.body(
        RecapType.bodyLarge,
        fresh.isEmpty ? RecapColors.soft : RecapColors.gold,
      ),
    );
    y += 22;
    const calloutH = 100.0;
    final flagsBottom = callout ? b.bottom - calloutH - 16 : b.bottom;
    final n = codes.length;
    if (n <= 4) {
      // Rows: flag, name, NEW.
      for (var i = 0; i < n; i++) {
        if (y + 52 > flagsBottom) break;
        final s = RecapStamp.progressOf(i, n, t, callout: callout);
        final code = codes[i];
        final isNew = fresh.contains(code);
        p.flag(this, code, Offset(_Pen.m + 22, y + 24), s, rim: isNew);
        p.text(
          YearInTravelCopy.country(code),
          _Pen.m + 58,
          y + (isNew ? 2 : 10),
          p.body(
            RecapType.bodyLarge,
            RecapColors.white.withValues(alpha: s.clamp(0, 1)),
          ),
          maxW: _Pen.w - 58,
          minPt: RecapType.body,
        );
        if (isNew && s > 0) {
          p.chip(
            'NEW',
            _Pen.m + 58,
            y + 30,
            RecapColors.gold,
            RecapColors.navy,
            small: true,
          );
        }
        y += 60;
      }
    } else {
      const cols = 6;
      const cell = 57.0; // (342 - 44) / 5 ≈ 59.6; keeps the rim inside.
      final shown = RecapStamp.flagsShown(n);
      final circles = RecapStamp.circles(n);
      for (var i = 0; i < circles; i++) {
        final row = i ~/ cols, col = i % cols;
        final cy = y + 24 + row * 66;
        if (cy + 30 > flagsBottom) break;
        final c = Offset(_Pen.m + 22 + col * (cell + 2.6), cy);
        final s = RecapStamp.progressOf(i, n, t, callout: callout);
        if (i < shown) {
          final isNew = fresh.contains(codes[i]);
          p.flag(this, codes[i], c, s, rim: isNew);
          if (isNew && s >= 0.5) {
            p.chip(
              'NEW',
              c.dx - 17,
              c.dy + 15,
              RecapColors.gold,
              RecapColors.navy,
              small: true,
            );
          }
        } else {
          p.more('+${n - shown}', c, s);
        }
      }
    }
    if (callout) {
      final a = RecapStamp.calloutOf(n, t);
      if (a > 0) {
        final cy = b.bottom - calloutH;
        p.c.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, a));
        p.rrect(
          Rect.fromLTWH(_Pen.m, cy, _Pen.w, calloutH),
          16,
          Paint()..color = RecapColors.tile,
        );
        p.rrect(
          Rect.fromLTWH(_Pen.m, cy, _Pen.w, calloutH),
          16,
          Paint()
            ..color = RecapColors.gold
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2 * p.u,
        );
        p.text(
          d.newContinents.length == 1 ? 'NEW CONTINENT' : 'NEW CONTINENTS',
          _Pen.m + 16,
          cy + 14,
          p.label(RecapColors.soft),
        );
        p.text(
          'First time in ${d.newContinents.join(' & ')}',
          _Pen.m + 16,
          cy + 36,
          p.display(20, RecapColors.white),
          maxW: _Pen.w - 32,
          minPt: 16,
          maxLines: 2,
        );
        p.c.restore();
      }
    }
  }

  /// The route's stops as (lat, lng), date order; centroids stand in for
  /// trips without geotags.
  List<(String, double, double)> get _stops => [
    for (final s in data.routeStops)
      if (s.located)
        (s.countryCode, s.latitude!, s.longitude!)
      else if (kCountryCentroids[s.countryCode] case final c?)
        (s.countryCode, c.$1, c.$2),
  ];

  void _route(_Pen p, _Box b, double t) {
    final d = data;
    final stops = _stops;
    var y = b.top + 8;
    y += p.text('YOUR ROUTE', _Pen.m, y, p.label(RecapColors.gold)) + 12;
    final km = d.distanceKm;
    if (km != null) {
      y += p.text(
        'at least',
        _Pen.m,
        y,
        p.body(RecapType.body, RecapColors.soft),
      );
      y += p.text(
        '${recapThousands(km.round())} km',
        _Pen.m - 2,
        y,
        p.display(44, RecapColors.gold),
        minPt: 28,
      );
    } else {
      y += p.text(
        YearInTravelCopy.plural(stops.length, 'stop'),
        _Pen.m - 2,
        y,
        p.display(44, RecapColors.white),
      );
    }
    y += 2;
    y += p.text(
      '${YearInTravelCopy.plural(stops.length, 'stop')} in date order',
      _Pen.m,
      y,
      p.body(RecapType.body, RecapColors.soft),
    );
    y += 16;
    final n = d.northernmost, s = d.southernmost;
    final extremes =
        n != null && s != null && (n.latitude - s.latitude).abs() >= 1;
    final below = (extremes ? 84.0 : 0.0) + (km != null ? 40.0 : 0.0);
    final mapH = (b.bottom - y - below).clamp(120.0, 360.0);
    final rect = Rect.fromLTWH(_Pen.m, y, _Pen.w, mapH);
    _drawMap(p, rect, stops, t);
    y += mapH + 14;
    if (extremes && y + 72 <= b.bottom) {
      const w = (_Pen.w - 10) / 2;
      p.extremeTile('FURTHEST NORTH', n, _Pen.m, y, w);
      p.extremeTile('FURTHEST SOUTH', s, _Pen.m + w + 10, y, w);
      y += 84;
    }
    if (km != null && y + 30 <= b.bottom + 4) {
      p.text(
        'Straight lines between your photos, so the real distance is more.',
        _Pen.m,
        y,
        p.body(RecapType.min, RecapColors.soft, weight: FontWeight.w500),
        maxLines: 2,
      );
    }
  }

  /// A flat (equirectangular) map in [rect] (pt), fitted to [stops], with
  /// the route drawn to [t] and stops popping as it reaches them.
  void _drawMap(
    _Pen p,
    Rect rect,
    List<(String, double, double)> stops,
    double t,
  ) {
    final r = Rect.fromLTWH(
      rect.left * p.u,
      rect.top * p.u,
      rect.width * p.u,
      rect.height * p.u,
    );
    final rr = RRect.fromRectAndRadius(r, Radius.circular(18 * p.u));
    p.c.save();
    p.c.clipRRect(rr);
    p.c.drawRRect(rr, Paint()..color = const Color(0x33000000));

    // View: the stops' bounds, padded, at the rect's aspect.
    var minLat = 90.0, maxLat = -90.0, minLng = 180.0, maxLng = -180.0;
    for (final s in stops) {
      minLat = math.min(minLat, s.$2);
      maxLat = math.max(maxLat, s.$2);
      minLng = math.min(minLng, s.$3);
      maxLng = math.max(maxLng, s.$3);
    }
    if (stops.isEmpty || maxLng - minLng > 200) {
      minLat = -56;
      maxLat = 80;
      minLng = -170;
      maxLng = 190;
    }
    final midLat = ((minLat + maxLat) / 2).clamp(-60.0, 60.0);
    final k = math.cos(midLat * math.pi / 180);
    var x0 = minLng * k - 12, x1 = maxLng * k + 12;
    var y0 = -maxLat - 10, y1 = -minLat + 10;
    if (x1 - x0 < 40) {
      final c = (x0 + x1) / 2;
      x0 = c - 20;
      x1 = c + 20;
    }
    final aspect = r.width / r.height;
    if ((x1 - x0) / (y1 - y0) < aspect) {
      final c = (x0 + x1) / 2, half = (y1 - y0) * aspect / 2;
      x0 = c - half;
      x1 = c + half;
    } else {
      final c = (y0 + y1) / 2, half = (x1 - x0) / aspect / 2;
      y0 = c - half;
      y1 = c + half;
    }
    final scale = r.width / (x1 - x0);
    Offset proj(double lat, double lng) =>
        Offset(r.left + (lng * k - x0) * scale, r.top + (-lat - y0) * scale);

    // Land.
    final map = assets.worldMap;
    final visited = data.countryCodes.toSet();
    if (map != null) {
      final view = Rect.fromLTRB(x0 / k, -y1, x1 / k, -y0);
      final land = Path(), lit = Path();
      for (final (code, ring, bounds) in map.rings) {
        if (!bounds.overlaps(view)) continue;
        final path = visited.contains(code) ? lit : land;
        var first = true;
        (double, double)? prev;
        for (final v in ring) {
          final o = proj(v.$1, v.$2);
          if (first || (prev != null && (v.$2 - prev.$2).abs() > 180)) {
            path.moveTo(o.dx, o.dy);
            first = false;
          } else {
            path.lineTo(o.dx, o.dy);
          }
          prev = v;
        }
        path.close();
      }
      p.c.drawPath(land, Paint()..color = RecapColors.land);
      p.c.drawPath(lit, Paint()..color = RecapColors.landVisited);
    } else {
      final grid =
          Paint()
            ..color = const Color(0x1AFFFFFF)
            ..style = PaintingStyle.stroke
            ..strokeWidth = p.u;
      for (var lat = -60.0; lat <= 80; lat += 20) {
        final a = proj(lat, -180), z = proj(lat, 180);
        p.c.drawLine(a, z, grid);
      }
      for (var lng = -180.0; lng <= 180; lng += 20) {
        final a = proj(85, lng), z = proj(-85, lng);
        p.c.drawLine(a, z, grid);
      }
    }

    // Route.
    final pts = [for (final s in stops) proj(s.$2, s.$3)];
    final reachedAt = <double>[0];
    if (pts.length > 1) {
      final route = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (var i = 1; i < pts.length; i++) {
        final a = pts[i - 1], z = pts[i];
        final mid = (a + z) / 2;
        final dir = z - a;
        final normal = Offset(-dir.dy, dir.dx) * 0.18;
        final ctrl = mid + normal;
        route.quadraticBezierTo(ctrl.dx, ctrl.dy, z.dx, z.dy);
      }
      final metrics = route.computeMetrics().toList();
      final total = metrics.fold<double>(0, (s, m) => s + m.length);
      final drawn = Path();
      var left = total * t.clamp(0.0, 1.0);
      for (final m in metrics) {
        if (left <= 0) break;
        drawn.addPath(m.extractPath(0, math.min(left, m.length)), Offset.zero);
        left -= m.length;
      }
      p.c.drawPath(
        drawn,
        Paint()
          ..color = RecapColors.gold
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 2.5 * p.u,
      );
      // Where along the route each stop is reached (0–1).
      var acc = 0.0;
      for (var i = 1; i < pts.length; i++) {
        acc += (pts[i] - pts[i - 1]).distance;
        reachedAt.add(acc);
      }
      final straight = acc == 0 ? 1.0 : acc;
      for (var i = 0; i < reachedAt.length; i++) {
        reachedAt[i] /= straight;
      }
    }
    for (var i = 0; i < pts.length; i++) {
      final at = i < reachedAt.length ? reachedAt[i] : 0.0;
      final pop = t >= 1 ? 1.0 : ((t - at) / 0.06 + 1).clamp(0.0, 1.0);
      if (pop <= 0) continue;
      final end = i == 0 || i == pts.length - 1;
      final radius = (end ? 6.0 : 4.5) * p.u * (pop < 1 ? 0.6 + 0.6 * pop : 1);
      p.c.drawCircle(
        pts[i],
        radius + 2 * p.u,
        Paint()..color = RecapColors.gold,
      );
      p.c.drawCircle(pts[i], radius, Paint()..color = RecapColors.white);
    }
    p.c.restore();
  }

  void _biggestTrip(_Pen p, _Box b, double t, bool share) {
    final trip = this.trip ?? data.biggestTrip;
    final size = p.size;
    // Share cards carry only a photo the user picked (ADR-198 rule 4).
    final photo =
        share ? assets.pickedPhoto : (assets.pickedPhoto ?? assets.heroPhoto);
    if (photo != null) {
      p.cover(photo, Offset.zero & size);
    } else {
      // Flag colour field: the main country's colours as soft bands.
      final code = trip?.countryCodes.first;
      final colours =
          (code == null ? null : assets.flagColours[code]) ??
          const [RecapColors.teal, RecapColors.ocean, RecapColors.navy];
      final bandW = size.width / colours.length;
      for (var i = 0; i < colours.length; i++) {
        p.c.drawRect(
          Rect.fromLTWH(bandW * i, 0, bandW + 1, size.height),
          Paint()..color = colours[i],
        );
      }
    }
    p.c.drawRect(Offset.zero & size, Paint()..color = RecapColors.scrim);
    if (trip == null) return;
    final hero = _hero(b);
    var y = math.max(b.top + 8, b.bottom - (hero + 250));
    y +=
        p.text(
          this.trip == null ? 'YOUR BIGGEST TRIP' : 'YOUR TRIP OF THE YEAR',
          _Pen.m,
          y,
          p.label(RecapColors.white),
        ) +
        12;
    final title =
        trip.countryCodes.length == 1
            ? YearInTravelCopy.country(trip.countryCodes.first)
            : (trip.title ??
                YearInTravelCopy.plural(
                  trip.countryCodes.length,
                  'country',
                  'countries',
                ));
    y += p.text(
      title,
      _Pen.m,
      y,
      p.display(RecapType.personaName, RecapColors.white),
      maxLines: 2,
      minPt: 22,
    );
    y += 12;
    final flags = trip.countryCodes.take(6).toList();
    for (var i = 0; i < flags.length; i++) {
      p.flag(
        this,
        flags[i],
        Offset(_Pen.m + 16 + i * 38, y + 16),
        1,
        radius: 16,
      );
    }
    if (trip.countryCodes.length > 6) {
      p.text(
        '+${trip.countryCodes.length - 6}',
        _Pen.m + 6 * 38 + 4,
        y + 6,
        p.body(RecapType.body, RecapColors.white),
      );
    }
    y += 44;
    if (trip.nights == 0) {
      y += p.text('A day trip', _Pen.m, y, p.display(40, RecapColors.white));
    } else {
      y += p.text(
        _count(trip.nights, t),
        _Pen.m - 3,
        y,
        p.display(hero, RecapColors.white),
      );
      y += 4;
      y += p.text(
        trip.nights == 1 ? 'night' : 'nights',
        _Pen.m,
        y,
        p.display(RecapType.heading, RecapColors.white),
      );
    }
    y += 10;
    final facts = [
      YearInTravelCopy.dateRange(trip.start, trip.end),
      if (trip.photoCount > 0)
        YearInTravelCopy.plural(trip.photoCount, 'photo'),
    ].join('  ·  ');
    p.text(facts, _Pen.m, y, p.body(18, RecapColors.white), maxLines: 2);
  }

  static const _monthLetters = [
    'J', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D', //
  ];
  static const _monthNames = [
    'January', 'February', 'March', 'April', 'May', 'June', //
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  void _numbers(_Pen p, _Box b, double t) {
    final d = data;
    var y = b.top + 8;
    y += p.text('YOUR NUMBERS', _Pen.m, y, p.label(RecapColors.mint)) + 12;
    final hero = (_hero(b) * 0.9).clamp(RecapType.heroMin, RecapType.heroMax);
    y += p.text(
      _count(d.nightsAway, t),
      _Pen.m - 3,
      y,
      p.display(hero, RecapColors.gold),
    );
    y += 4;
    y += p.text(
      d.nightsAway == 1 ? 'night away' : 'nights away',
      _Pen.m,
      y,
      p.display(RecapType.heading, RecapColors.white),
    );
    y += 18;

    // Month strip.
    const stripH = 72.0;
    final maxN = d.monthNights.fold<int>(0, math.max);
    final busiest = d.busiestMonth;
    const slot = _Pen.w / 12;
    for (var m = 0; m < 12; m++) {
      final x = _Pen.m + m * slot + 3;
      final v = maxN == 0 ? 0.0 : d.monthNights[m] / maxN;
      final h = math.max(3.0, stripH * v * t.clamp(0.0, 1.0));
      p.rrect(
        Rect.fromLTWH(x, y + stripH - h, slot - 6, h),
        4,
        Paint()
          ..color =
              m + 1 == busiest
                  ? RecapColors.gold
                  : d.monthNights[m] > 0
                  ? RecapColors.mint
                  : RecapColors.tile,
      );
      p.text(
        _monthLetters[m],
        x,
        y + stripH + 4,
        p.body(
          RecapType.min,
          m + 1 == busiest ? RecapColors.gold : RecapColors.mint,
          weight: FontWeight.w700,
        ),
        maxW: slot - 6,
        align: TextAlign.center,
      );
    }
    y += stripH + 24;
    if (busiest != null) {
      y += p.text(
        'Busiest month: ${_monthNames[busiest - 1]}',
        _Pen.m,
        y,
        p.body(RecapType.body, RecapColors.mint),
      );
    }
    y += 16;
    const tileH = 72.0;
    if (y + tileH <= b.bottom) {
      p.tiles(
        [
          (_count(d.photoCount, t), d.photoCount == 1 ? 'PHOTO' : 'PHOTOS'),
          (_count(d.tripCount, t), d.tripCount == 1 ? 'TRIP' : 'TRIPS'),
        ],
        y,
        tileH,
        numberPt: 26,
      );
      y += tileH + 18;
    }
    final chips = recapCompareChips(d);
    if (chips.isNotEmpty && y + 54 <= b.bottom) {
      y += p.text(
        'COMPARED WITH ${d.previous!.year}',
        _Pen.m,
        y,
        p.label(RecapColors.mint),
      );
      y += 8;
      p.chips(chips, y, b.bottom);
    }
  }

  void _progress(_Pen p, _Box b, double t) {
    final d = data;
    var y = b.top + 8;
    y += p.text('YOUR WORLD', _Pen.m, y, p.label(RecapColors.mint)) + 14;
    final rows = d.continentProgress.take(6).toList();
    final rowsH = 30.0 + rows.length * 44;
    final r = ((b.bottom - y - rowsH - 60) / 2 - 8).clamp(44.0, 76.0);
    final centre = Offset(RecapType.refWidth / 2, y + r + 4);
    const stroke = 14.0;
    p.c.drawCircle(
      centre * p.u,
      r * p.u,
      Paint()
        ..color = RecapColors.tile
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke * p.u,
    );
    p.c.drawArc(
      Rect.fromCircle(center: centre * p.u, radius: r * p.u),
      -math.pi / 2,
      2 * math.pi * math.max(0.004, d.worldShare) * t.clamp(0.0, 1.0),
      false,
      Paint()
        ..color = RecapColors.gold
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = stroke * p.u,
    );
    final pct = p.display(r > 60 ? 32 : 26, RecapColors.white);
    final ph = p.measure(d.worldPercentLabel, pct);
    p.text(
      d.worldPercentLabel,
      centre.dx - r,
      centre.dy - ph / 2 - 12,
      pct,
      maxW: r * 2,
      align: TextAlign.center,
    );
    p.text(
      'OF THE WORLD',
      centre.dx - r,
      centre.dy + ph / 2 - 2,
      p.label(RecapColors.mint, pt: RecapType.min),
      maxW: r * 2,
      align: TextAlign.center,
    );
    y += r * 2 + 18;
    y += p.text(
      '${d.allTimeCountryCount} of ${YearInTravelData.worldCountryCount} countries',
      _Pen.m,
      y,
      p.body(18, RecapColors.white),
      align: TextAlign.center,
    );
    y += 18;
    if (rows.isEmpty) return;
    y +=
        p.text('CONTINENTS THIS YEAR', _Pen.m, y, p.label(RecapColors.mint)) +
        8;
    for (final c in rows) {
      if (y + 40 > b.bottom) break;
      final isNew = d.newContinents.contains(c.continent);
      p.text(
        c.continent,
        _Pen.m,
        y,
        p.body(RecapType.body, RecapColors.white),
        maxW: _Pen.w - 80,
      );
      p.text(
        '${c.visited}/${c.total}',
        _Pen.m,
        y,
        p.body(RecapType.body, RecapColors.mint),
        align: TextAlign.right,
      );
      y += 24;
      p.rrect(
        Rect.fromLTWH(_Pen.m, y, _Pen.w, 8),
        4,
        Paint()..color = RecapColors.tile,
      );
      p.rrect(
        Rect.fromLTWH(
          _Pen.m,
          y,
          math.max(8, _Pen.w * c.share * t.clamp(0.0, 1.0)),
          8,
        ),
        4,
        Paint()..color = isNew ? RecapColors.gold : RecapColors.mint,
      );
      y += 20;
    }
  }

  void _records(_Pen p, _Box b, double t) {
    final d = data;
    var y = b.top + 8;
    y +=
        p.text(
          'RECORDS SET IN ${d.year}',
          _Pen.m,
          y,
          p.label(RecapColors.gold),
        ) +
        12;
    final recs = d.records.take(3).toList();
    y += p.text(
      recs.length == 1
          ? 'A new personal best'
          : '${recs.length} new personal bests',
      _Pen.m,
      y,
      p.display(RecapType.heading, RecapColors.white),
      maxLines: 2,
      minPt: 20,
    );
    final rowH = ((b.bottom - y - 20) / math.max(1, recs.length)).clamp(
      90.0,
      112.0,
    );
    y += 20;
    for (var i = 0; i < recs.length; i++) {
      final s = t >= 1 ? 1.0 : (t * recs.length * 1.4 - i).clamp(0.0, 1.0);
      final rec = recs[i].record;
      final compass =
          rec.id.startsWith('record_furthest') && recs[i].countryCode != null;
      final value =
          compass
              ? YearInTravelCopy.country(recs[i].countryCode!)
              : recordValueLabel(rec);
      const r = 38.0;
      final c = Offset(_Pen.m + r, y + rowH / 2);
      p.hexagon(c, r, 1.3 - 0.3 * Curves.easeOut.transform(s), s);
      p.text(
        recordTitle(rec.id),
        _Pen.m + r * 2 + 18,
        c.dy - 28,
        p.body(RecapType.body, RecapColors.soft),
        maxW: _Pen.w - r * 2 - 18,
      );
      p.text(
        value,
        _Pen.m + r * 2 + 18,
        c.dy - 4,
        p.display(RecapType.heading, RecapColors.gold),
        maxW: _Pen.w - r * 2 - 18,
        minPt: 16,
      );
      y += rowH;
    }
  }

  void _places(_Pen p, _Box b, double t) {
    final d = data;
    final codes = d.isHomeYear ? d.allTimeCodes : d.countryCodes.toSet();
    var y = b.top + 8;
    y +=
        p.text('PLACES YOU\'VE BEEN', _Pen.m, y, p.label(RecapColors.gold)) +
        14;
    y += p.text(
      _count(codes.length, t),
      _Pen.m - 3,
      y,
      p.display(_hero(b), RecapColors.gold),
    );
    y += 4;
    y += p.text(
      codes.length == 1 ? 'country so far' : 'countries so far',
      _Pen.m,
      y,
      p.display(RecapType.heading, RecapColors.white),
    );
    y += 24;
    final map = assets.worldMap;
    if (map != null) {
      // The whole world, edge to edge.
      final r = Rect.fromLTWH(0, y * p.u, p.size.width, p.size.width / 2.4);
      const x0 = -170.0, x1 = 190.0, y0 = -84.0, y1 = 58.0;
      final sx = r.width / (x1 - x0), sy = r.height / (y1 - y0);
      Offset proj(double lat, double lng) =>
          Offset(r.left + (lng - x0) * sx, r.top + (-lat - y0) * sy);
      final land = Path(), lit = Path();
      for (final (code, ring, _) in map.rings) {
        final path = codes.contains(code) ? lit : land;
        var first = true;
        (double, double)? prev;
        for (final v in ring) {
          final lng = v.$2 < x0 ? v.$2 + 360 : v.$2;
          final o = proj(v.$1, lng);
          if (first || (prev != null && (lng - prev.$2).abs() > 180)) {
            path.moveTo(o.dx, o.dy);
            first = false;
          } else {
            path.lineTo(o.dx, o.dy);
          }
          prev = (v.$1, lng);
        }
        path.close();
      }
      p.c.drawPath(land, Paint()..color = RecapColors.land);
      p.c.drawPath(
        lit,
        Paint()
          ..color = RecapColors.gold.withValues(
            alpha: 0.25 + 0.75 * t.clamp(0.0, 1.0),
          ),
      );
      y += r.height / p.u + 20;
    }
    if (y + 24 <= b.bottom) {
      p.text(
        '${d.worldPercentLabel} of the world',
        _Pen.m,
        y,
        p.body(RecapType.bodyLarge, RecapColors.white),
      );
    }
  }

  void _persona(_Pen p, _Box b, double t) {
    final d = data;
    final ring = t >= 1 ? 1.0 : (t / 0.75).clamp(0.0, 1.0);
    final name = t >= 1 ? 1.0 : ((t - 0.75) / 0.25).clamp(0.0, 1.0);
    var y = b.top + 8;
    y += p.text(
      'YOU TRAVEL LIKE',
      _Pen.m,
      y,
      p.label(RecapColors.white),
      align: TextAlign.center,
    );
    y += 20;
    final r = (b.height * 0.15).clamp(56.0, 92.0);
    final c = Offset(RecapType.refWidth / 2, y + r);
    p.c.drawCircle(c * p.u, r * p.u, Paint()..color = const Color(0x1AFFFFFF));
    for (final f in [0.78, 0.56]) {
      p.c.drawCircle(
        c * p.u,
        r * f * p.u,
        Paint()
          ..color = const Color(0x26FFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * p.u,
      );
    }
    p.c.drawArc(
      Rect.fromCircle(center: c * p.u, radius: r * p.u),
      -math.pi / 2,
      2 * math.pi * ring,
      false,
      Paint()
        ..color = RecapColors.gold
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 6 * p.u,
    );
    final glyphStyle = TextStyle(fontSize: r * 0.8 * p.u);
    final gh = p.measure(personaGlyph(d.persona), glyphStyle);
    p.text(
      personaGlyph(d.persona),
      c.dx - r,
      c.dy - gh / 2,
      glyphStyle,
      maxW: r * 2,
      align: TextAlign.center,
    );
    y += r * 2 + 24;
    y += p.text(
      d.persona.title,
      _Pen.m,
      y,
      p.display(
        RecapType.personaName,
        RecapColors.white.withValues(alpha: name),
      ),
      align: TextAlign.center,
      minPt: 24,
    );
    y += 10;
    y += p.text(
      YearInTravelCopy.personaTagline(d.persona),
      _Pen.m,
      y,
      p.body(18, RecapColors.white.withValues(alpha: 0.8 * name)),
      align: TextAlign.center,
      maxLines: 2,
    );
    y += 20;
    final reason = d.personaReason;
    final line =
        reason.isEmpty
            ? ''
            : '${reason[0].toUpperCase()}${reason.substring(1)}.';
    if (line.isNotEmpty && y + 60 <= b.bottom) {
      final style = p.body(
        RecapType.bodyLarge,
        RecapColors.white.withValues(alpha: name),
      );
      final h = p.measure(line, style, maxW: _Pen.w - 32, maxLines: 3);
      p.rrect(
        Rect.fromLTWH(_Pen.m, y, _Pen.w, h + 28),
        16,
        Paint()..color = Color.fromRGBO(255, 255, 255, 0.12 * name),
      );
      p.text(
        line,
        _Pen.m + 16,
        y + 14,
        style,
        maxW: _Pen.w - 32,
        maxLines: 3,
        align: TextAlign.center,
      );
    }
  }

  void _next(_Pen p, _Box b) {
    var y = b.top + 8;
    y += p.text('LOOKING AHEAD', _Pen.m, y, p.label(RecapColors.navy)) + 14;
    y += p.text(
      'Make ${data.year + 1} yours.',
      _Pen.m,
      y,
      p.display(RecapType.personaName + 8, RecapColors.navy),
      maxLines: 2,
      minPt: 24,
    );
    y += 16;
    p.text(
      'Your next new place is out there. Roavvy will light it up.',
      _Pen.m,
      y,
      p.body(RecapType.bodyLarge, RecapColors.navy),
      maxLines: 3,
    );
  }

  void _shareBands(_Pen p, RecapGround g) {
    final soft =
        g.text == RecapColors.white ? RecapColors.soft : RecapColors.navy;
    p.text(
      'MY ${data.year} IN TRAVEL',
      _Pen.m,
      24,
      p.label(soft),
      maxW: _Pen.w - 90,
    );
    p.text(
      'ROAVVY',
      _Pen.m,
      22,
      p.display(
        15,
        g.text == RecapColors.white ? RecapColors.gold : RecapColors.navy,
      ),
      align: TextAlign.right,
    );
    p.text(
      'made with Roavvy  ·  roavvy.com',
      _Pen.m,
      p.h - RecapType.shareBand + 40,
      p.body(RecapType.label, soft, weight: FontWeight.w600),
      align: TextAlign.center,
    );
  }
}

/// The content area of a slide, in points.
class _Box {
  const _Box(this.top, this.bottom);
  final double top;
  final double bottom;
  double get height => bottom - top;
}

/// Draws in points on a 390 pt wide slide, scaled to the canvas.
class _Pen {
  _Pen(this.c, this.size) : u = size.width / RecapType.refWidth;

  final Canvas c;
  final Size size;

  /// Canvas pixels per point.
  final double u;

  /// Collects each flag's code and circle while painting (M349 flip).
  List<(String, Rect)>? flagHits;

  static const double m = RecapType.margin;
  static const double w = RecapType.refWidth - 2 * RecapType.margin;

  /// Slide height in points.
  double get h => size.height / u;

  TextStyle display(double pt, Color color) => TextStyle(
    fontFamily: RecapType.display,
    fontSize: pt * u,
    color: color,
    height: 1.05,
  );

  TextStyle body(
    double pt,
    Color color, {
    FontWeight weight = FontWeight.w600,
  }) => TextStyle(
    fontSize: math.max(pt, RecapType.min) * u,
    color: color,
    fontWeight: weight,
    height: 1.25,
  );

  TextStyle label(Color color, {double pt = RecapType.label}) => TextStyle(
    fontSize: pt * u,
    color: color,
    fontWeight: FontWeight.w800,
    letterSpacing: pt * RecapType.labelTracking * u,
  );

  TextPainter _lay(
    String s,
    TextStyle style,
    double maxW,
    int maxLines,
    TextAlign align,
  ) => TextPainter(
    text: TextSpan(text: s, style: style),
    textDirection: TextDirection.ltr,
    textAlign: align,
    maxLines: maxLines,
    ellipsis: '…',
  )..layout(maxWidth: maxW * u);

  /// Height in points of [s] laid out in [maxW].
  double measure(
    String s,
    TextStyle style, {
    double maxW = w,
    int maxLines = 1,
  }) => _lay(s, style, maxW, maxLines, TextAlign.left).height / u;

  /// Paints [s] in a box from ([x], [y]) [maxW] wide; shrinks to [minPt]
  /// before it truncates. Returns the height used, in points.
  double text(
    String s,
    double x,
    double y,
    TextStyle style, {
    double maxW = w,
    TextAlign align = TextAlign.left,
    int maxLines = 1,
    double? minPt,
  }) {
    var st = style;
    var tp = _lay(s, st, maxW, maxLines, align);
    if (minPt != null) {
      final floor = minPt * u;
      while (tp.didExceedMaxLines && (st.fontSize ?? 14) > floor + 0.01) {
        st = st.copyWith(fontSize: math.max(floor, st.fontSize! * 0.9));
        tp = _lay(s, st, maxW, maxLines, align);
      }
    }
    final boxW = maxW * u;
    final dx = switch (align) {
      TextAlign.center => (boxW - tp.width) / 2,
      TextAlign.right || TextAlign.end => boxW - tp.width,
      _ => 0.0,
    };
    tp.paint(c, Offset(x * u + dx, y * u));
    return tp.height / u;
  }

  void rrect(Rect pt, double radius, Paint paint) => c.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(pt.left * u, pt.top * u, pt.width * u, pt.height * u),
      Radius.circular(radius * u),
    ),
    paint,
  );

  /// A pill with caps text.
  void chip(
    String s,
    double x,
    double y,
    Color bg,
    Color fg, {
    bool small = false,
  }) {
    final style = label(fg, pt: small ? RecapType.min : RecapType.label);
    final tp = _lay(s, style, 300, 1, TextAlign.left);
    final padX = small ? 6.0 : 12.0, hgt = small ? 18.0 : 28.0;
    rrect(
      Rect.fromLTWH(x, y, tp.width / u + padX * 2, hgt),
      hgt / 2,
      Paint()..color = bg,
    );
    tp.paint(c, Offset((x + padX) * u, (y + (hgt - tp.height / u) / 2) * u));
  }

  /// A wrapping row of chips from [y] to [bottom].
  void chips(List<String> items, double y, double bottom) {
    var x = m;
    for (final s in items) {
      final style = body(
        RecapType.body,
        RecapColors.navy,
        weight: FontWeight.w700,
      );
      final tp = _lay(s, style, w - 28, 1, TextAlign.left);
      final cw = tp.width / u + 28;
      if (x + cw > m + w + 0.5) {
        x = m;
        y += 40;
      }
      if (y + 32 > bottom) return;
      rrect(Rect.fromLTWH(x, y, cw, 32), 16, Paint()..color = RecapColors.gold);
      tp.paint(c, Offset((x + 14) * u, (y + (32 - tp.height / u) / 2) * u));
      x += cw + 8;
    }
  }

  /// Stat tiles across the content width.
  void tiles(
    List<(String, String)> items,
    double y,
    double height, {
    double numberPt = 32,
    Color labelColor = RecapColors.soft,
  }) {
    const gap = 10.0;
    final tw = (w - gap * (items.length - 1)) / items.length;
    for (var i = 0; i < items.length; i++) {
      final x = m + i * (tw + gap);
      rrect(
        Rect.fromLTWH(x, y, tw, height),
        16,
        Paint()..color = RecapColors.tile,
      );
      final nh = text(
        items[i].$1,
        x + 12,
        y + 14,
        display(numberPt, RecapColors.white),
        maxW: tw - 24,
        minPt: 18,
      );
      text(
        items[i].$2,
        x + 12,
        y + 14 + nh + 6,
        label(labelColor, pt: RecapType.min),
        maxW: tw - 24,
        maxLines: 2,
      );
    }
  }

  /// A latitude extreme tile.
  void extremeTile(
    String title,
    LatitudeExtreme e,
    double x,
    double y,
    double tw,
  ) {
    rrect(Rect.fromLTWH(x, y, tw, 72), 14, Paint()..color = RecapColors.tile);
    text(
      title,
      x + 12,
      y + 10,
      label(RecapColors.soft, pt: RecapType.min),
      maxW: tw - 24,
    );
    text(
      YearInTravelCopy.country(e.countryCode),
      x + 12,
      y + 28,
      body(RecapType.body, RecapColors.white),
      maxW: tw - 24,
    );
    final lat = e.latitude;
    text(
      '${lat.abs().toStringAsFixed(1)}°${lat >= 0 ? 'N' : 'S'}',
      x + 12,
      y + 50,
      body(RecapType.min, RecapColors.soft),
      maxW: tw - 24,
    );
  }

  /// A flag in a circle at [centre] (pt), stamped in at progress [s]
  /// (scale 1.3 → 1.0); [rim] adds the gold first-visit rim.
  void flag(
    YearInTravelSlideStyle style,
    String code,
    Offset centre,
    double s, {
    bool rim = false,
    double radius = RecapType.flagCircle / 2,
  }) {
    if (s <= 0) return;
    final scale = 1.3 - 0.3 * Curves.easeOut.transform(s.clamp(0.0, 1.0));
    final alpha = (s * 2.5).clamp(0.0, 1.0);
    final cpx = centre * u;
    final r = radius * u;
    flagHits?.add((code, Rect.fromCircle(center: cpx, radius: r)));
    c.saveLayer(
      Rect.fromCircle(center: cpx, radius: (r + 6 * u) * 1.3),
      Paint()..color = Color.fromRGBO(0, 0, 0, alpha),
    );
    c.translate(cpx.dx, cpx.dy);
    c.scale(scale);
    final circle = Rect.fromCircle(center: Offset.zero, radius: r);
    c.save();
    c.clipPath(Path()..addOval(circle));
    c.drawRect(circle, Paint()..color = RecapColors.tile);
    final img = style.assets.flags[code];
    if (img != null) {
      cover(img, circle);
    } else {
      final tp = TextPainter(
        text: TextSpan(
          text: flagEmoji(code),
          style: TextStyle(fontSize: r * 1.6),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(c, Offset(-tp.width / 2, -tp.height / 2));
    }
    c.restore();
    c.drawCircle(
      Offset.zero,
      rim ? r + RecapType.flagRim * u / 2 : r,
      Paint()
        ..color = rim ? RecapColors.gold : const Color(0x40FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = rim ? RecapType.flagRim * u : u,
    );
    c.restore();
  }

  /// The "+N" circle.
  void more(String s, Offset centre, double progress) {
    if (progress <= 0) return;
    final r = RecapType.flagCircle / 2;
    c.drawCircle(
      centre * u,
      r * u,
      Paint()
        ..color = RecapColors.white.withValues(
          alpha: 0.18 * progress.clamp(0, 1),
        ),
    );
    final st = body(15, RecapColors.white, weight: FontWeight.w800);
    final hgt = measure(s, st, maxW: r * 2);
    text(
      s,
      centre.dx - r,
      centre.dy - hgt / 2,
      st,
      maxW: r * 2,
      align: TextAlign.center,
    );
  }

  /// A records hexagon with a star, at [centre] (pt).
  void hexagon(Offset centre, double r, double scale, double alpha) {
    if (alpha <= 0) return;
    final cpx = centre * u;
    c.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, alpha));
    c.translate(cpx.dx, cpx.dy);
    c.scale(scale);
    final rr = r * u;
    final hex = Path();
    for (var i = 0; i < 6; i++) {
      final a = math.pi / 6 + i * math.pi / 3;
      final pt = Offset(math.cos(a) * rr, math.sin(a) * rr);
      i == 0 ? hex.moveTo(pt.dx, pt.dy) : hex.lineTo(pt.dx, pt.dy);
    }
    hex.close();
    c.drawPath(hex, Paint()..color = RecapColors.recordsFill);
    c.drawPath(
      hex,
      Paint()
        ..color = RecapColors.recordsTeal
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 * u,
    );
    final star = Path();
    for (var i = 0; i < 10; i++) {
      final a = -math.pi / 2 + i * math.pi / 5;
      final rad = (i.isEven ? 0.45 : 0.2) * rr;
      final pt = Offset(math.cos(a) * rad, math.sin(a) * rad);
      i == 0 ? star.moveTo(pt.dx, pt.dy) : star.lineTo(pt.dx, pt.dy);
    }
    star.close();
    c.drawPath(star, Paint()..color = RecapColors.gold);
    c.restore();
  }

  /// Draws [img] covering [dst] (canvas pixels), centre-cropped.
  void cover(ui.Image img, Rect dst) {
    final iw = img.width.toDouble(), ih = img.height.toDouble();
    if (iw <= 0 || ih <= 0) return;
    final s = math.max(dst.width / iw, dst.height / ih);
    final sw = dst.width / s, sh = dst.height / s;
    c.drawImageRect(
      img,
      Rect.fromLTWH((iw - sw) / 2, (ih - sh) / 2, sw, sh),
      dst,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }
}
