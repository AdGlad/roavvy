import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/country_names.dart';
import '../model/journey_model.dart';
import '../model/trip_unit_title.dart';
import '../../travel_timeline/country_scene_icons.dart';
import 'journey_milestone_nodes.dart';
import 'journey_tokens.dart';

/// What a year-band chip points at (M334); tapping scrolls the path to it.
enum JourneyChipKind { badges, records, season }

// ── Year section band ─────────────────────────────────────────────────────────

/// Phase 2 year section header (M334): a full-width band, "2026 · 6
/// countries · 2 continents", over a small chip row of that year's records,
/// badges and (on the newest year) the travel-seasons line.
///
/// Drawn in a full-canvas Stack, like every path node, centred on [center].
class JourneyYearBand extends StatelessWidget {
  const JourneyYearBand({
    super.key,
    required this.header,
    required this.center,
    this.seasonChip,
    this.seasonMarker,
    this.seasonMarkerSemantics,
    this.onChipTap,
  });

  final JourneySectionHeader header;
  final Offset center;

  /// This year's season, e.g. "● 3 new places" or "○" (M340); null hides it.
  final String? seasonMarker;
  final String? seasonMarkerSemantics;

  /// e.g. "4 of the last 5 years"; null hides it (seasons hidden).
  final String? seasonChip;
  final void Function(int year, JourneyChipKind kind)? onChipTap;

  static const height = 84.0;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final h = header;
    final title = [
      '${h.year}',
      '${h.countryCount} ${h.countryCount == 1 ? 'country' : 'countries'}',
      '${h.continentCount} ${h.continentCount == 1 ? 'continent' : 'continents'}',
    ].join(' · ');
    final chips = <Widget>[
      if (h.recordCount > 0)
        _BandChip(
          key: ValueKey('journey_band_records_${h.year}'),
          icon: Icons.emoji_events,
          colour: JourneyTokens.teal,
          label:
              '${h.recordCount} ${h.recordCount == 1 ? 'record' : 'records'}',
          onTap: () => onChipTap?.call(h.year, JourneyChipKind.records),
        ),
      if (h.badgeCount > 0)
        _BandChip(
          key: ValueKey('journey_band_badges_${h.year}'),
          icon: Icons.workspace_premium,
          colour: JourneyTokens.gold,
          label: '${h.badgeCount} ${h.badgeCount == 1 ? 'badge' : 'badges'}',
          onTap: () => onChipTap?.call(h.year, JourneyChipKind.badges),
        ),
      if (seasonMarker != null)
        Semantics(
          label: seasonMarkerSemantics,
          excludeSemantics: seasonMarkerSemantics != null,
          child: _BandChip(
            key: ValueKey('journey_band_marker_${h.year}'),
            icon: Icons.wb_sunny_outlined,
            colour: cs.tertiary,
            label: seasonMarker!,
            onTap: () => onChipTap?.call(h.year, JourneyChipKind.season),
          ),
        ),
      if (seasonChip != null)
        _BandChip(
          key: ValueKey('journey_band_season_${h.year}'),
          icon: Icons.calendar_today_outlined,
          colour: cs.primary,
          label: seasonChip!,
          onTap: () => onChipTap?.call(h.year, JourneyChipKind.season),
        ),
    ];
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: center.dy - height / 2,
          height: height,
          child: Semantics(
            header: true,
            child: Container(
              key: ValueKey('journey_year_band_${h.year}'),
              margin: const EdgeInsets.symmetric(horizontal: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: cs.secondaryContainer,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: cs.secondary.withValues(alpha: 0.3)),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: cs.onSecondaryContainer,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (chips.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final c in chips) ...[
                            c,
                            if (c != chips.last) const SizedBox(width: 6),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BandChip extends StatelessWidget {
  const _BandChip({
    super.key,
    required this.icon,
    required this.colour,
    required this.label,
    this.onTap,
  });

  final IconData icon;
  final Color colour;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surface,
      shape: StadiumBorder(
        side: BorderSide(color: colour.withValues(alpha: 0.5)),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: colour),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: JourneyTokens.minLabel,
                  fontWeight: FontWeight.w600,
                  color: cs.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Trip unit card ────────────────────────────────────────────────────────────

/// A multi-country trip unit (M334): a rounded card with a plain-language
/// title and the unit's countries as small nodes joined by a short line.
/// Up to five nodes show; the rest read "+N".
class JourneyTripUnitNode extends StatelessWidget {
  const JourneyTripUnitNode({
    super.key,
    required this.unit,
    required this.center,
    required this.canvasWidth,
    required this.onTripTap,
  });

  final JourneyTripUnit unit;
  final Offset center;
  final double canvasWidth;
  final ValueChanged<JourneyTrip> onTripTap;

  static const height = 112.0;
  static const _maxNodes = 5;
  static const _r = 18.0;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final width = math.min(canvasWidth - 32, 340.0);
    // One node per country (its first trip in the unit).
    final byCountry = <String, JourneyTrip>{};
    for (final t in unit.trips) {
      byCountry.putIfAbsent(t.trip.countryCode.toUpperCase(), () => t);
    }
    final nodes = byCountry.entries.toList();
    final shown = nodes.take(_maxNodes).toList();
    final more = nodes.length - shown.length;
    final names = [for (final e in nodes) kCountryNames[e.key] ?? e.key];

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: center.dx - width / 2,
          top: center.dy - height / 2,
          width: width,
          height: height,
          child: Semantics(
            container: true,
            label: '${unit.title}. ${names.join(', ')}',
            child: Container(
              key: ValueKey('journey_trip_unit_${unit.trips.first.trip.id}'),
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: unit.isNew ? JourneyTokens.gold : cs.outlineVariant,
                  width: unit.isNew ? 3 : 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: cs.shadow.withValues(alpha: 0.08),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          unit.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      if (unit.isNew) const JourneyNewChip(),
                    ],
                  ),
                  Text(
                    tripUnitSubtitle(unit),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: JourneyTokens.minLabel,
                      color: cs.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                  const Spacer(),
                  Row(
                    children: [
                      for (var i = 0; i < shown.length; i++) ...[
                        if (i > 0)
                          Container(
                            width: 14,
                            height: 3,
                            color: cs.primary.withValues(alpha: 0.6),
                          ),
                        _UnitFlag(
                          code: shown[i].key,
                          radius: _r,
                          onTap: () => onTripTap(shown[i].value),
                        ),
                      ],
                      if (more > 0) ...[
                        const SizedBox(width: 8),
                        Text(
                          '+$more',
                          style: TextStyle(
                            fontSize: JourneyTokens.minLabel,
                            fontWeight: FontWeight.w700,
                            color: cs.primary,
                          ),
                        ),
                      ],
                    ],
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

class _UnitFlag extends StatelessWidget {
  const _UnitFlag({
    required this.code,
    required this.radius,
    required this.onTap,
  });

  final String code;
  final double radius;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: kCountryNames[code] ?? code,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: radius * 2,
          height: radius * 2,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: cs.primaryContainer,
            border: Border.all(color: cs.primary, width: 2),
          ),
          clipBehavior: Clip.antiAlias,
          alignment: Alignment.center,
          child: SvgPicture.asset(
            'assets/flags/svg/${code.toLowerCase()}.svg',
            width: radius * 1.5,
            height: radius,
            fit: BoxFit.cover,
            placeholderBuilder: (_) => Text(flagEmoji(code)),
          ),
        ),
      ),
    );
  }
}
