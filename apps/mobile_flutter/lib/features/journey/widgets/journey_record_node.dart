import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_models/shared_models.dart';

import '../../../core/country_names.dart';
import '../../celebration/scan_celebration_events.dart';
import '../../travel_timeline/country_scene_icons.dart';
import 'journey_milestone_nodes.dart';
import 'journey_tokens.dart';

/// The record's value in a few words: "21 nights", "8 countries in 2024",
/// "64.1°N".
String recordValueLabel(PersonalRecord r) {
  final v = r.value;
  String deg(num x, String pos, String neg) =>
      '${x.abs().toStringAsFixed(1)}°${x >= 0 ? pos : neg}';
  final n = v.round();
  return switch (r.id) {
    PersonalRecordIds.longestTrip => '$n ${n == 1 ? 'night' : 'nights'}',
    PersonalRecordIds.mostCountriesInYear =>
      '$n countries${r.year != null ? ' in ${r.year}' : ''}',
    PersonalRecordIds.mostContinentsInYear =>
      '$n ${n == 1 ? 'continent' : 'continents'}'
          '${r.year != null ? ' in ${r.year}' : ''}',
    PersonalRecordIds.mostPhotosOnTrip => '$n photos',
    PersonalRecordIds.furthestNorth ||
    PersonalRecordIds.furthestSouth => deg(v, 'N', 'S'),
    PersonalRecordIds.furthestEast ||
    PersonalRecordIds.furthestWest => deg(v, 'E', 'W'),
    _ => '$v',
  };
}

// ── Hexagon ───────────────────────────────────────────────────────────────────

/// r30 deep-teal hexagon with a trophy glyph (plan: record node state).
class JourneyHexagon extends StatelessWidget {
  const JourneyHexagon({super.key, this.isNew = false});

  final bool isNew;

  @override
  Widget build(BuildContext context) {
    const r = JourneyTokens.milestoneRadius;
    return SizedBox(
      width: r * 2,
      height: r * 2,
      child: CustomPaint(
        painter: _HexPainter(isNew: isNew),
        child: const Center(
          child: Icon(Icons.emoji_events, color: Colors.white, size: 26),
        ),
      ),
    );
  }
}

class _HexPainter extends CustomPainter {
  _HexPainter({required this.isNew});

  final bool isNew;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    Path hex(double radius) {
      final p = Path();
      for (var i = 0; i < 6; i++) {
        final a = math.pi / 6 + i * math.pi / 3;
        final pt = c + Offset(math.cos(a), math.sin(a)) * radius;
        i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
      }
      return p..close();
    }

    canvas.drawPath(
      hex(r),
      Paint()
        ..color = JourneyTokens.teal.withValues(alpha: 0.45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawPath(
      hex(r),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(JourneyTokens.teal, Colors.white, 0.25)!,
            JourneyTokens.teal,
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      hex(r - 1.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = isNew ? 3 : 1.5
        ..color =
            isNew ? JourneyTokens.gold : Colors.white.withValues(alpha: 0.7),
    );
  }

  @override
  bool shouldRepaint(_HexPainter old) => old.isNew != isNew;
}

// ── Node ──────────────────────────────────────────────────────────────────────

/// A record on the path (M335): teal hexagon, record name and value. Drawn
/// in a full-canvas Stack like the other nodes.
class JourneyRecordNode extends StatelessWidget {
  const JourneyRecordNode({
    super.key,
    required this.record,
    required this.center,
    required this.canvasWidth,
    required this.onTap,
    this.isNew = false,
  });

  final PersonalRecord record;
  final Offset center;
  final double canvasWidth;
  final VoidCallback onTap;
  final bool isNew;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const r = JourneyTokens.milestoneRadius;
    final isLeft = center.dx < canvasWidth * 0.5;
    final labelWidth = (canvasWidth * 0.34).clamp(90.0, 150.0);
    final title = recordTitle(record.id);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: center.dx - r,
          top: center.dy - r,
          child: Semantics(
            button: true,
            label: 'Record: $title, ${recordValueLabel(record)}',
            child: GestureDetector(
              key: ValueKey('journey_record_${record.id}'),
              onTap: onTap,
              child: JourneyHexagon(isNew: isNew),
            ),
          ),
        ),
        Positioned(
          left: isLeft ? center.dx + r + 10 : null,
          right: isLeft ? null : canvasWidth - center.dx + r + 10,
          top: center.dy - 20,
          width: labelWidth,
          child: ExcludeSemantics(
            child: GestureDetector(
              onTap: onTap,
              child: Column(
                crossAxisAlignment:
                    isLeft ? CrossAxisAlignment.start : CrossAxisAlignment.end,
                children: [
                  if (isNew) ...[
                    const JourneyNewChip(),
                    const SizedBox(height: 4),
                  ],
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: JourneyTokens.teal,
                    ),
                  ),
                  Text(
                    recordValueLabel(record),
                    style: TextStyle(
                      fontSize: JourneyTokens.minLabel,
                      color: cs.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ── Sheet ─────────────────────────────────────────────────────────────────────

final _kDay = DateFormat('d MMM yyyy');

/// Record details (M335): name, value, what it means, when it was set and
/// the holder trip(s). Tapping a trip opens it.
class JourneyRecordSheet extends StatelessWidget {
  const JourneyRecordSheet({
    super.key,
    required this.record,
    required this.holderTrips,
    this.onTripTap,
  });

  final PersonalRecord record;

  /// The record's trips that are still known, oldest first.
  final List<TripRecord> holderTrips;
  final ValueChanged<TripRecord>? onTripTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final detail = recordDetail(record);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          key: const Key('journey_record_sheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const JourneyHexagon(),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Personal record',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: JourneyTokens.teal,
                        ),
                      ),
                      Text(
                        recordTitle(record.id),
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              recordValueLabel(record),
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: JourneyTokens.teal,
              ),
            ),
            if (detail != null) ...[
              const SizedBox(height: 4),
              Text(detail, style: theme.textTheme.bodyMedium),
            ],
            const SizedBox(height: 4),
            Text(
              'Set ${_kDay.format(record.setAt)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
            if (holderTrips.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                holderTrips.length == 1 ? 'The trip' : 'The trips',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              for (final t in holderTrips)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Text(
                    flagEmoji(t.countryCode.toUpperCase()),
                    style: const TextStyle(fontSize: 24),
                  ),
                  title: Text(
                    kCountryNames[t.countryCode.toUpperCase()] ?? t.countryCode,
                  ),
                  subtitle: Text(_kDay.format(t.startedOn)),
                  trailing:
                      onTripTap == null
                          ? null
                          : const Icon(Icons.chevron_right),
                  onTap: onTripTap == null ? null : () => onTripTap!(t),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
