// The Year in Travel graphic system (M348, ADR-198): chapter grounds,
// accents, the type scale and shape sizes, in one place.
//
// Sizes are in device points on a 390 pt wide slide. The slide painter
// multiplies them by `width / 390`, so the same numbers draw the slide on
// screen and the 1080×1920 share card.

import 'dart:math' as math;
import 'dart:ui';

import 'package:shared_models/shared_models.dart';

/// Recap colours (plan M345–M354, graphic design system).
abstract final class RecapColors {
  /// Opening: intro and guess.
  static const navy = Color(0xFF0D1B2A);
  static const navyLift = Color(0xFF16304A);

  /// The recap's accent: the year, first-visit rims, the persona ring.
  static const gold = Color(0xFFF5B301);

  /// Where you went.
  static const teal = Color(0xFF123B36);
  static const tealLift = Color(0xFF1A4F48);

  /// Route map.
  static const ocean = Color(0xFF0B2D4A);
  static const oceanLift = Color(0xFF123F66);
  static const land = Color(0xFF1F4E73);
  static const landVisited = Color(0xFF2E6F8F);

  /// Your numbers and progress.
  static const numbersTeal = Color(0xFF17504A);
  static const numbersLift = Color(0xFF18534D);
  static const mint = Color(0xFF9ED9CF);

  /// Records hexagons.
  static const recordsTeal = Color(0xFF0F9D8A);
  static const recordsFill = Color(0xFF0B3833);

  /// Next: sunrise gradient with navy text.
  static const sunriseA = Color(0xFFFF9E6D);
  static const sunriseB = Color(0xFFFFD45C);

  static const white = Color(0xFFFFFFFF);

  /// Secondary text: white at 80% (still at least 4.5:1 on every ground).
  static const soft = Color(0xCCFFFFFF);

  /// Tiles and empty bars on dark grounds.
  static const tile = Color(0x1AFFFFFF);

  /// The scrim over a full-bleed photo: black at 60%.
  static const scrim = Color(0x99000000);

  /// Dark ground used behind a photo before it loads.
  static const photoGround = Color(0xFF101418);

  /// One ground per persona, each dark enough for white text.
  static Color persona(TravellerPersona p) => switch (p) {
    TravellerPersona.collector => const Color(0xFF5B2A86),
    TravellerPersona.trailblazer => const Color(0xFF7A3414),
    TravellerPersona.deepDiver => const Color(0xFF0C446E),
    TravellerPersona.returner => const Color(0xFF7E2048),
    TravellerPersona.weekender => const Color(0xFF214717),
    TravellerPersona.homeYear => const Color(0xFF2B2F6B),
  };
}

/// The story's chapters; each has its own ground so the story feels like it
/// moves.
enum RecapChapter { opening, where, route, trips, numbers, records, you, next }

/// A chapter's ground (top to bottom gradient) and its text colours.
class RecapGround {
  const RecapGround(this.top, this.bottom, {this.text = RecapColors.white});

  final Color top;
  final Color bottom;

  /// Main text colour on this ground.
  final Color text;

  /// The ground's solid colour, for the player chrome around the slide.
  Color get base => Color.lerp(top, bottom, 0.5)!;
}

/// The type scale and shape sizes, in points on a 390 pt wide slide.
abstract final class RecapType {
  /// Reference slide width: 1 pt = width / [refWidth].
  static const double refWidth = 390;

  /// Hero numbers (Archivo Black): 64–96 pt.
  static const double heroMax = 96;
  static const double heroMin = 64;

  /// Persona names (Archivo Black).
  static const double personaName = 32;

  /// Headings and statements (Archivo Black).
  static const double heading = 26;

  /// Body text (system font): 16–20 pt.
  static const double bodyLarge = 20;
  static const double body = 16;

  /// Caps labels: 13 pt with 0.14 em tracking.
  static const double label = 13;
  static const double labelTracking = 0.14;

  /// Nothing is smaller than this.
  static const double min = 12;

  /// Flags sit in 44 pt circles; a first visit wears a 3 pt gold rim.
  static const double flagCircle = 44;
  static const double flagRim = 3;

  /// Side margins.
  static const double margin = 24;

  /// Share card bands: the top line, and the bottom band that holds the
  /// actions on screen and "made with Roavvy" on the share card.
  static const double shareTop = 64;
  static const double shareBand = 96;

  /// Display face (bundled, M303).
  static const String display = 'ArchivoBlack';
}

/// The ground for each chapter. [persona] picks the persona ground.
RecapGround recapGround(RecapChapter c, {TravellerPersona? persona}) =>
    switch (c) {
      RecapChapter.opening => const RecapGround(
        RecapColors.navyLift,
        RecapColors.navy,
      ),
      RecapChapter.where => const RecapGround(
        RecapColors.tealLift,
        RecapColors.teal,
      ),
      RecapChapter.route => const RecapGround(
        RecapColors.oceanLift,
        RecapColors.ocean,
      ),
      RecapChapter.trips => const RecapGround(
        RecapColors.photoGround,
        RecapColors.photoGround,
      ),
      RecapChapter.numbers => const RecapGround(
        RecapColors.numbersLift,
        RecapColors.numbersTeal,
      ),
      RecapChapter.records => const RecapGround(
        RecapColors.tealLift,
        RecapColors.teal,
      ),
      RecapChapter.you => RecapGround(
        Color.lerp(
          RecapColors.persona(persona ?? TravellerPersona.homeYear),
          RecapColors.white,
          0.06,
        )!,
        RecapColors.persona(persona ?? TravellerPersona.homeYear),
      ),
      RecapChapter.next => const RecapGround(
        RecapColors.sunriseA,
        RecapColors.sunriseB,
        text: RecapColors.navy,
      ),
    };

// ── Contrast ──────────────────────────────────────────────────────────────

double _channel(double c) =>
    c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

/// WCAG relative luminance of an opaque colour.
double relativeLuminance(Color c) =>
    0.2126 * _channel(c.r) + 0.7152 * _channel(c.g) + 0.0722 * _channel(c.b);

/// WCAG contrast ratio of [fg] on [bg]. A translucent [fg] is blended onto
/// [bg] first; a translucent [bg] is blended onto black (photo scrims).
double contrastRatio(Color fg, Color bg) {
  final b = bg.a < 1 ? Color.alphaBlend(bg, const Color(0xFF000000)) : bg;
  final f = fg.a < 1 ? Color.alphaBlend(fg, b) : fg;
  final l1 = relativeLuminance(f), l2 = relativeLuminance(b);
  final hi = math.max(l1, l2), lo = math.min(l1, l2);
  return (hi + 0.05) / (lo + 0.05);
}

/// The worst case for text on a 60% scrim: a pure white photo under it.
Color get recapScrimOnWhite =>
    Color.alphaBlend(RecapColors.scrim, const Color(0xFFFFFFFF));

/// Every text colour / ground pair the slides use, for the 4.5:1 check.
List<(String, Color, Color)> recapTextPairs() {
  final out = <(String, Color, Color)>[];
  for (final c in RecapChapter.values) {
    final personas =
        c == RecapChapter.you
            ? TravellerPersona.values
            : const <TravellerPersona?>[null];
    for (final p in personas) {
      final g = recapGround(c, persona: p);
      final name = p == null ? c.name : '${c.name}/${p.id}';
      for (final bg in [g.top, g.bottom]) {
        out.add(('$name text', g.text, bg));
        if (c != RecapChapter.next) {
          out.add(('$name soft', RecapColors.soft, bg));
          // Stat tiles, chips and the persona reason sit on a light lift.
          final tile = Color.alphaBlend(RecapColors.tile, bg);
          out.add(('$name soft on tile', RecapColors.soft, tile));
        }
      }
    }
  }
  out
    ..add(('gold on navy', RecapColors.gold, RecapColors.navy))
    ..add(('gold on navyLift', RecapColors.gold, RecapColors.navyLift))
    ..add(('gold on teal', RecapColors.gold, RecapColors.teal))
    ..add(('gold on tealLift', RecapColors.gold, RecapColors.tealLift))
    ..add(('gold on ocean', RecapColors.gold, RecapColors.ocean))
    ..add(('gold on numbers', RecapColors.gold, RecapColors.numbersTeal))
    ..add(('gold on numbersLift', RecapColors.gold, RecapColors.numbersLift))
    ..add(('mint on numbers', RecapColors.mint, RecapColors.numbersTeal))
    ..add(('mint on numbersLift', RecapColors.mint, RecapColors.numbersLift))
    ..add(('white on records hex', RecapColors.white, RecapColors.recordsFill))
    ..add(('gold on records hex', RecapColors.gold, RecapColors.recordsFill))
    ..add(('navy on gold chip', RecapColors.navy, RecapColors.gold))
    // The trips chapter's accent is white (plan): only white text sits on
    // a photo.
    ..add(('white on photo scrim', RecapColors.white, recapScrimOnWhite));
  return out;
}
