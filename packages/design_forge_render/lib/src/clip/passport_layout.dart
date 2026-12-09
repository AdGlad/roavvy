import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:design_forge/design_forge.dart';

import '../asset_resolver.dart';

/// The passport-page layout (M261), shared by
/// `SvgFlagResolver.resolvePassportCollage` (real stamp artwork) and
/// `PassportStampFallback.build` (built-in stamps), so the Lab, the app and
/// the fallback all place and size stamps the same way.
///
/// It restores the original passport card logic
/// (`apps/mobile_flutter/lib/features/cards/passport_layout_engine.dart`):
///
/// * **One size for all:** every stamp's *ink height* is the same, from the
///   original radius `45·√(20/n)` clamped to 6–100 (in units of a 400-px
///   short side). There is no per-stamp variation.
/// * **Legible minimum:** when that radius drops below [minPrintRadius] the
///   page switches to entry stamps only ([PassportPlan.entryOnlyForced]); if
///   it is still too small, the latest stamps that fit are kept
///   ([PassportPlan.dropped]). Never a silent cap.
/// * **Distribution:** seeded shuffle, then one grid cell per stamp with
///   ±jitter (`scatter`), clamped inside the page margins.
class PassportLayout {
  const PassportLayout._();

  /// The short side the original radius is measured against.
  static const double refShortSide = 400;

  /// The smallest legible stamp radius on a print (reference units): below it
  /// the page drops exit stamps, then the oldest stamps.
  static const double minPrintRadius = 12;

  /// Page margin, as a fraction of each side.
  static const double margin = 0.05;

  /// The original radius for [n] stamps, in reference units.
  static double radiusFor(int n) =>
      n <= 0 ? 100.0 : (45.0 * math.sqrt(20.0 / n)).clamp(6.0, 100.0);

  /// The most stamps one page shows at [minPrintRadius] or more.
  static int get maxLegibleStamps =>
      (20.0 * math.pow(45.0 / minPrintRadius, 2)).floor();

  /// Parse a passport-page code into stamp refs, in code order. The format is
  /// `cc|ENTRY|EXIT` segments joined by `;` (a country repeats for each
  /// trip); a plain `cc,cc` list is accepted too.
  ///
  /// A dated segment gives an entry and an exit stamp. A segment with no
  /// dates (a country with no trip) gives one undated entry stamp, as the
  /// original passport did. [mode] (the recipe's `stampMode`) can still ask
  /// for `entryOnly` / `exitOnly` (older saved designs).
  static List<PassportStampRef> parseTrips(String code, [String? mode]) {
    final wantEntry = mode != 'exitOnly';
    final wantExit = mode != 'entryOnly';
    final out = <PassportStampRef>[];
    for (final seg in code.split(';')) {
      final s = seg.trim();
      if (s.isEmpty) continue;
      final parts = s.split('|');
      final entry = parts.length > 1 && parts[1].trim().isNotEmpty
          ? parts[1].trim()
          : null;
      final exit = parts.length > 2 && parts[2].trim().isNotEmpty
          ? parts[2].trim()
          : null;
      final undated = entry == null && exit == null;
      for (final cc in parts[0].split(',')) {
        final c = cc.trim().toLowerCase();
        if (c.isEmpty) continue;
        if (undated) {
          out.add(PassportStampRef('${c}_${wantEntry ? 'entry' : 'exit'}'));
          continue;
        }
        if (wantEntry) out.add(PassportStampRef('${c}_entry', entry));
        if (wantExit) out.add(PassportStampRef('${c}_exit', exit));
      }
    }
    return out;
  }

  /// Plan a [width]×[height] page of [stamps] (in code order, oldest first).
  /// [seed] fixes the shuffle and jitter, [scatter] (0…1) is the jitter as a
  /// share of the cell, and [stampScale] scales every stamp alike.
  static PassportPlan plan(
    List<PassportStampRef> stamps, {
    required int width,
    required int height,
    int seed = 0,
    double scatter = 0.5,
    double stampScale = 1.0,
  }) {
    var kept = List<PassportStampRef>.of(stamps);
    var forced = false;
    var dropped = 0;
    if (radiusFor(kept.length) < minPrintRadius &&
        kept.any((s) => _isExit(s.slug))) {
      forced = true;
      kept = [
        for (final s in kept)
          if (!_isExit(s.slug)) s,
      ];
    }
    final cap = maxLegibleStamps;
    if (kept.length > cap) {
      dropped = kept.length - cap;
      kept = kept.sublist(dropped);
    }
    final n = kept.length;
    if (n == 0) {
      return PassportPlan._(
        stamps: const [],
        slots: const [],
        inkHeight: 0,
        maxWidth: 0,
        width: width,
        height: height,
        entryOnlyForced: forced,
        dropped: dropped,
      );
    }

    final rng = DeterministicRng(seed != 0
            ? seed
            : _stableHash([for (final s in stamps) s.slug].join(',')))
        .stream('collage');

    // Deterministic Fisher–Yates shuffle, then one stamp per grid cell.
    final order = List<int>.generate(n, (i) => i);
    for (var i = n - 1; i > 0; i--) {
      final j = rng.nextInt(i + 1);
      final t = order[i];
      order[i] = order[j];
      order[j] = t;
    }

    final marginX = width * margin, marginY = height * margin;
    final usableW = width - marginX * 2, usableH = height - marginY * 2;
    final aspect = usableW / math.max(1.0, usableH);
    // Never more rows than stamps, and only as many rows as the stamps fill.
    final gridRows = math.max(1, math.min(n, math.sqrt(n / aspect).ceil()));
    final cols = math.max(1, (n / gridRows).ceil());
    final rows = math.max(1, (n / cols).ceil());
    final cellW = usableW / cols, cellH = usableH / rows;

    final short = math.min(width, height).toDouble();
    final scale = stampScale <= 0 ? 1.0 : stampScale;
    // The original diameter (2r), scaled to this page, kept inside its row.
    final inkHeight = math.min(
      math.min(2 * radiusFor(n) * short / refShortSide * scale, cellH * 1.1),
      short * 0.8,
    );
    // Very wide stamps are limited by the cell width; round and moderately
    // wide ones always keep the uniform height.
    final maxWidth = math.max(cellW * 1.2, inkHeight * 1.25);

    final slots = List<PassportSlot>.filled(
        n, const PassportSlot(0, 0, 0), growable: false);
    for (var k = 0; k < n; k++) {
      final col = k % cols, row = k ~/ cols;
      final jx = (rng.nextDouble() - 0.5) * cellW * scatter;
      final jy = (rng.nextDouble() - 0.5) * cellH * scatter;
      final deg = (rng.nextDouble() * 2 - 1) * 20;
      slots[order[k]] = PassportSlot(
        marginX + (col + 0.5) * cellW + jx,
        marginY + (row + 0.5) * cellH + jy,
        deg,
      );
    }
    return PassportPlan._(
      stamps: List.unmodifiable(kept),
      slots: List.unmodifiable(slots),
      inkHeight: inkHeight,
      maxWidth: maxWidth,
      width: width,
      height: height,
      entryOnlyForced: forced,
      dropped: dropped,
    );
  }

  /// The size a stamp whose visible ink is [ink] is drawn at: its height is
  /// [inkHeight], unless that makes it wider than [maxWidth].
  static ui.Size fit(ui.Size ink, double inkHeight, double maxWidth) {
    if (ink.width <= 0 || ink.height <= 0) return ui.Size.zero;
    var s = inkHeight / ink.height;
    if (ink.width * s > maxWidth) s = maxWidth / ink.width;
    return ui.Size(ink.width * s, ink.height * s);
  }

  /// The bounds of [image]'s visible pixels (alpha above a small threshold),
  /// or null when it has none.
  static Future<ui.Rect?> alphaBounds(ui.Image image) async {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return null;
    final w = image.width, h = image.height;
    var minX = w, minY = h, maxX = -1, maxY = -1;
    for (var y = 0; y < h; y++) {
      final row = y * w * 4;
      for (var x = 0; x < w; x++) {
        if (data.getUint8(row + x * 4 + 3) > 16) {
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }
    }
    if (maxX < 0) return null;
    return ui.Rect.fromLTRB(minX.toDouble(), minY.toDouble(),
        (maxX + 1).toDouble(), (maxY + 1).toDouble());
  }

  static bool _isExit(String slug) => slug.toLowerCase().endsWith('_exit');

  /// FNV-1a, so the layout is reproducible across sessions.
  static int _stableHash(String s) {
    var h = 0x811c9dc5;
    for (final c in s.codeUnits) {
      h = (h ^ c) * 0x01000193;
      h &= 0x7fffffff;
    }
    return h;
  }
}

/// Where one stamp goes: its unclamped centre and rotation.
class PassportSlot {
  const PassportSlot(this.cx, this.cy, this.rotationDeg);
  final double cx;
  final double cy;
  final double rotationDeg;
}

/// A planned passport page: which stamps are shown and where.
class PassportPlan {
  const PassportPlan._({
    required this.stamps,
    required this.slots,
    required this.inkHeight,
    required this.maxWidth,
    required this.width,
    required this.height,
    required this.entryOnlyForced,
    required this.dropped,
  });

  /// The stamps shown, in code order (oldest first).
  final List<PassportStampRef> stamps;

  /// One slot per entry of [stamps].
  final List<PassportSlot> slots;

  /// Every stamp's ink height in pixels.
  final double inkHeight;

  /// The widest a stamp may be drawn, in pixels.
  final double maxWidth;

  final int width;
  final int height;

  /// Too many stamps for a legible page: the exit stamps were left off.
  final bool entryOnlyForced;

  /// Stamps (the oldest) left off because even entry-only was too small.
  final int dropped;

  /// Whether the page shows fewer stamps than it was given.
  bool get reduced => entryOnlyForced || dropped > 0;

  /// The centre for a stamp of [size] in [slot], clamped so the rotated
  /// stamp stays inside the page margins.
  ui.Offset centreFor(PassportSlot slot, ui.Size size) {
    final a = slot.rotationDeg.abs() * math.pi / 180;
    final hx = (size.width * math.cos(a) + size.height * math.sin(a)) / 2;
    final hy = (size.width * math.sin(a) + size.height * math.cos(a)) / 2;
    final mx = width * PassportLayout.margin;
    final my = height * PassportLayout.margin;
    double clampAxis(double v, double lo, double hi, double mid) =>
        lo <= hi ? v.clamp(lo, hi) : mid;
    return ui.Offset(
      clampAxis(slot.cx, mx + hx, width - mx - hx, width / 2),
      clampAxis(slot.cy, my + hy, height - my - hy, height / 2),
    );
  }
}
