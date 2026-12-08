import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../map/country_centroids.dart';
import '../map/globe_projection.dart';
import 'travel_replay_engine.dart';

/// Renders the arc, moving marker, completed trail, and arrival pulse ring
/// on top of [GlobePainter] during a cinematic travel replay (M108).
///
/// All drawing uses back-face culling via [GlobeProjection.project()] —
/// arc points that return null (z < 0) are invisible and skipped.
class GlobeReplayPainter extends CustomPainter {
  GlobeReplayPainter({
    required this.projection,
    required this.script,
    required this.currentLegIndex,
    required this.arcProgress,
    required this.pulseValue,
    this.trailOpacity = 1.0,
  });

  final GlobeProjection projection;
  final TravelReplayScript script;
  final int currentLegIndex;

  /// 0.0–1.0 fraction of the current leg's arc that has been drawn.
  final double arcProgress;

  /// 0.0–1.0 expansion of the arrival pulse ring.
  final double pulseValue;

  /// M254: 1.0 normally; fades to 0 in the finale so the flight paths melt
  /// away and the highlighted countries are left on the globe.
  final double trailOpacity;

  /// M254: past legs drawn as the trail. A long history keeps its most
  /// recent legs only, so the per-frame trail cost stays bounded.
  static const kMaxTrailLegs = 80;

  /// M254: each leg's great-circle arc as unit vectors, computed once per leg
  /// (legs are immutable and reused frame to frame), so a frame only rotates
  /// and projects points instead of re-running slerp trigonometry.
  static final Expando<List<(double, double, double)>> _arcCache = Expando();

  // ── Colour constants ──────────────────────────────────────────────────────

  static const _kTrailColor = Color(0x40FFFFFF);
  static const _kArcColor = Color(0xFFFFD700); // gold, matches visited border
  static const _kMarkerColor = Colors.white;
  static const _kPulseColor = Color(0xFFFFD700);

  static const _kArcStrokeWidth = 2.0;
  static const _kTrailStrokeWidth = 1.2;
  static const _kMarkerRadius = 5.0;
  static const _kDepartureRadius = 3.5;
  static const _kArcPoints = 64; // segments per great-circle arc
  static const _kMaxElevationFraction =
      0.06; // arc lift as fraction of globe radius

  // Per-paint camera rotation terms (M254: computed once, not per point).
  late final double _sinLng = math.sin(projection.rotLng);
  late final double _cosLng = math.cos(projection.rotLng);
  late final double _sinLat = math.sin(projection.rotLat);
  late final double _cosLat = math.cos(projection.rotLat);

  @override
  void paint(ui.Canvas canvas, ui.Size size) {
    if (trailOpacity <= 0) return;
    // 1. Completed trail (previous legs, faded dashes) — the most recent
    // [kMaxTrailLegs] of them.
    final trailEnd = math.min(currentLegIndex, script.legs.length);
    final trailColor = _kTrailColor.withValues(
      alpha: _kTrailColor.a * trailOpacity,
    );
    for (var i = math.max(0, trailEnd - kMaxTrailLegs); i < trailEnd; i++) {
      _drawArc(
        canvas,
        size,
        script.legs[i],
        1.0,
        _kTrailStrokeWidth,
        trailColor,
        elevation: false,
      );
    }

    if (currentLegIndex >= script.legs.length) return;
    final leg = script.legs[currentLegIndex];

    // 2. Active arc (drawn to arcProgress).
    _drawArc(
      canvas,
      size,
      leg,
      arcProgress,
      _kArcStrokeWidth,
      _kArcColor,
      elevation: true,
    );

    // 3. Departure dot.
    final depPt = _resolveProject(leg.fromLat, leg.fromLng, leg.fromCode, size);
    if (depPt != null) {
      canvas.drawCircle(depPt, _kDepartureRadius, Paint()..color = _kArcColor);
    }

    // 4. Moving marker at arcProgress along the arc.
    if (arcProgress > 0) {
      final markerPt = _arcPoint(leg, arcProgress, size);
      if (markerPt != null) {
        // Drop shadow.
        canvas.drawCircle(
          markerPt + const Offset(1, 1),
          _kMarkerRadius,
          Paint()..color = Colors.black38,
        );
        canvas.drawCircle(
          markerPt,
          _kMarkerRadius,
          Paint()..color = _kMarkerColor,
        );
      }
    }

    // 5. Arrival pulse ring.
    if (pulseValue > 0) {
      final arrPt = _resolveProject(leg.toLat, leg.toLng, leg.toCode, size);
      if (arrPt != null) {
        final r = projection.radius(size);
        final ringRadius = r * 0.05 + r * 0.12 * pulseValue;
        canvas.drawCircle(
          arrPt,
          ringRadius,
          Paint()
            ..color = _kPulseColor.withValues(alpha: (1.0 - pulseValue) * 0.8)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.0,
        );
      }
    }
  }

  void _drawArc(
    ui.Canvas canvas,
    ui.Size size,
    TravelLeg leg,
    double fraction,
    double strokeWidth,
    Color color, {
    required bool elevation,
  }) {
    if (fraction <= 0) return;

    final points = _arcUnits(leg);
    if (points == null) return;

    final r = projection.radius(size);
    final maxElevPx = elevation ? r * _kMaxElevationFraction : 0.0;

    final totalPoints = (_kArcPoints * fraction).round().clamp(2, _kArcPoints);
    final path = Path();
    bool started = false;

    for (var i = 0; i <= totalPoints; i++) {
      final t = i / _kArcPoints.toDouble();
      if (t > fraction) break;

      final pt = _projectUnit(points[i], maxElevPx * _sinTable[i], size);
      if (pt == null) {
        started = false;
        continue;
      }
      if (!started) {
        path.moveTo(pt.dx, pt.dy);
        started = true;
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  /// sin(π·i/[_kArcPoints]) for each arc point: the elevation profile.
  static final List<double> _sinTable = List<double>.generate(
    _kArcPoints + 1,
    (i) => math.sin(math.pi * i / _kArcPoints),
  );

  /// [leg]'s arc as [_kArcPoints] + 1 unit vectors, cached per leg.
  static List<(double, double, double)>? _arcUnits(TravelLeg leg) {
    final hit = _arcCache[leg];
    if (hit != null) return hit;
    final from = _resolveUnit(leg.fromLat, leg.fromLng, leg.fromCode);
    final to = _resolveUnit(leg.toLat, leg.toLng, leg.toCode);
    if (from == null || to == null) return null;
    final pts = List<(double, double, double)>.generate(
      _kArcPoints + 1,
      (i) => _slerp(from, to, i / _kArcPoints),
      growable: false,
    );
    _arcCache[leg] = pts;
    return pts;
  }

  /// Projects unit vector [v], lifted [elev] px toward the viewer; null on
  /// the far side of the globe.
  Offset? _projectUnit((double, double, double) v, double elev, ui.Size size) {
    final rotated = _rotate(v);
    if (rotated.$3 < 0) return null;
    final r = projection.radius(size);
    final c = projection.centre(size);
    return Offset(
      c.dx + rotated.$1 * (r + elev),
      c.dy - rotated.$2 * (r + elev),
    );
  }

  /// Projects a point along the great-circle arc at parameter [t] (0–1),
  /// elevated by [maxElevPx * sin(π*t)] above the globe surface.
  Offset? _slerpProject(
    (double, double, double) a,
    (double, double, double) b,
    double t,
    double maxElevPx,
    ui.Size size,
  ) {
    final v = _slerp(a, b, t);
    final elev = maxElevPx * math.sin(math.pi * t);

    // Back-face cull: rotate the unit vector and check z.
    // We manually rotate using the same logic as GlobeProjection._rotate.
    final rotated = _rotate(v);
    if (rotated.$3 < 0) return null;

    final r = projection.radius(size);
    final c = projection.centre(size);
    // Project with elevation (move toward viewer by elev px).
    return Offset(
      c.dx + rotated.$1 * (r + elev),
      c.dy - rotated.$2 * (r + elev),
    );
  }

  /// Spherical linear interpolation between two unit 3D vectors.
  static (double, double, double) _slerp(
    (double, double, double) a,
    (double, double, double) b,
    double t,
  ) {
    final dot = (a.$1 * b.$1 + a.$2 * b.$2 + a.$3 * b.$3).clamp(-1.0, 1.0);
    if ((dot - 1.0).abs() < 1e-6) return a;
    if ((dot + 1.0).abs() < 1e-6) {
      // Antipodal — use perpendicular axis to avoid degenerate path.
      final perp = _perp(a);
      return _slerp(_slerp(a, perp, 2 * t), b, t);
    }
    final theta = math.acos(dot);
    final sinTheta = math.sin(theta);
    final wa = math.sin((1 - t) * theta) / sinTheta;
    final wb = math.sin(t * theta) / sinTheta;
    return (
      a.$1 * wa + b.$1 * wb,
      a.$2 * wa + b.$2 * wb,
      a.$3 * wa + b.$3 * wb,
    );
  }

  static (double, double, double) _perp((double, double, double) v) {
    // Returns any unit vector perpendicular to v.
    final abs = (v.$1.abs(), v.$2.abs(), v.$3.abs());
    if (abs.$1 <= abs.$2 && abs.$1 <= abs.$3) {
      return _normalize((0.0, -v.$3, v.$2));
    } else if (abs.$2 <= abs.$3) {
      return _normalize((-v.$3, 0.0, v.$1));
    } else {
      return _normalize((-v.$2, v.$1, 0.0));
    }
  }

  static (double, double, double) _normalize((double, double, double) v) {
    final len = math.sqrt(v.$1 * v.$1 + v.$2 * v.$2 + v.$3 * v.$3);
    if (len < 1e-10) return v;
    return (v.$1 / len, v.$2 / len, v.$3 / len);
  }

  /// Converts a lat/lng pair to a unit 3D vector on the globe sphere.
  static (double, double, double) _latLngToUnit(double lat, double lng) {
    final latR = lat * math.pi / 180.0;
    final lngR = lng * math.pi / 180.0;
    final cosLat = math.cos(latR);
    return (cosLat * math.sin(lngR), math.sin(latR), cosLat * math.cos(lngR));
  }

  /// Resolves a unit 3D vector from explicit GPS or centroid fallback.
  ///
  /// Prefers [lat]/[lng] when both are non-null; falls back to
  /// [kCountryCentroids[code]] otherwise.
  static (double, double, double)? _resolveUnit(
    double? lat,
    double? lng,
    String code,
  ) {
    if (lat != null && lng != null) return _latLngToUnit(lat, lng);
    final c = kCountryCentroids[code];
    if (c == null) return null;
    return _latLngToUnit(c.$1, c.$2);
  }

  /// Projects a screen position from explicit GPS or centroid fallback.
  Offset? _resolveProject(double? lat, double? lng, String code, ui.Size size) {
    if (lat != null && lng != null) {
      return projection.project(lat, lng, size);
    }
    final c = kCountryCentroids[code];
    if (c == null) return null;
    return projection.project(c.$1, c.$2, size);
  }

  /// Projects an arc point along [leg] at parameter [t] (0–1).
  Offset? _arcPoint(TravelLeg leg, double t, ui.Size size) {
    final from = _resolveUnit(leg.fromLat, leg.fromLng, leg.fromCode);
    final to = _resolveUnit(leg.toLat, leg.toLng, leg.toCode);
    if (from == null || to == null) return null;
    final r = projection.radius(size);
    // M254: _slerpProject applies the sin(πt) profile itself; passing an
    // already-profiled height applied it twice and sank the marker below
    // its arc.
    return _slerpProject(from, to, t, r * _kMaxElevationFraction, size);
  }

  /// Applies the same camera rotation as [GlobeProjection._rotate].
  (double, double, double) _rotate((double, double, double) v) {
    final sinLng = _sinLng;
    final cosLng = _cosLng;
    final x1 = v.$1 * cosLng + v.$3 * sinLng;
    final y1 = v.$2;
    final z1 = -v.$1 * sinLng + v.$3 * cosLng;

    final sinLat = _sinLat;
    final cosLat = _cosLat;
    final x2 = x1;
    final y2 = y1 * cosLat - z1 * sinLat;
    final z2 = y1 * sinLat + z1 * cosLat;
    return (x2, y2, z2);
  }

  @override
  bool shouldRepaint(GlobeReplayPainter old) =>
      !identical(projection, old.projection) ||
      currentLegIndex != old.currentLegIndex ||
      arcProgress != old.arcProgress ||
      pulseValue != old.pulseValue ||
      trailOpacity != old.trailOpacity ||
      !identical(script.legs, old.script.legs);
}
