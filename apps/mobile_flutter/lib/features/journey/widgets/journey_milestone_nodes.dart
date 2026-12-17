import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_models/shared_models.dart';

import '../model/journey_model.dart';
import 'journey_tokens.dart';

// ── Category styling ──────────────────────────────────────────────────────────

/// Tier colour for an achievement node: the category colour used by the Stats
/// badge cards, so a badge looks the same on both screens (M327).
Color journeyTierColour(Achievement a) {
  if (a.id.startsWith('passport_')) return const Color(0xFF6D4C41);
  return switch (a.category) {
    AchievementCategory.countries => const Color(0xFF2F80ED),
    AchievementCategory.continents => const Color(0xFF27AE60),
    AchievementCategory.trips => const Color(0xFF9B51E0),
    AchievementCategory.thisYear => const Color(0xFF00ACC1),
    AchievementCategory.heritageSites => JourneyTokens.gold,
  };
}

/// Category glyph: globe, plane, passport, columns (UNESCO), calendar.
IconData journeyGlyph(Achievement a) {
  if (a.id.startsWith('passport_')) return Icons.menu_book_rounded;
  return switch (a.category) {
    AchievementCategory.countries => Icons.public,
    AchievementCategory.continents => Icons.travel_explore,
    AchievementCategory.trips => Icons.flight_takeoff,
    AchievementCategory.thisYear => Icons.calendar_month,
    AchievementCategory.heritageSites => Icons.account_balance,
  };
}

/// Short subtitle under a milestone label, e.g. "25 countries".
String journeyMilestoneSubtitle(Achievement a) {
  final n = a.progressTarget;
  if (a.id.startsWith('passport_')) return 'Passport stamps';
  return switch (a.category) {
    AchievementCategory.countries => '$n ${n == 1 ? 'country' : 'countries'}',
    AchievementCategory.continents =>
      a.continentScope != null
          ? '$n in ${a.continentScope}'
          : a.regionScope != null
          ? '$n in the region'
          : '$n continents',
    AchievementCategory.trips => '$n ${n == 1 ? 'trip' : 'trips'}',
    AchievementCategory.thisYear => '$n new in a year',
    AchievementCategory.heritageSites => 'UNESCO',
  };
}

// ── Shapes ────────────────────────────────────────────────────────────────────

/// r30 diamond in the tier colour with a soft glow and the category glyph.
class JourneyDiamond extends StatelessWidget {
  const JourneyDiamond({
    super.key,
    required this.colour,
    required this.icon,
    this.isNew = false,
  });

  final Color colour;
  final IconData icon;
  final bool isNew;

  @override
  Widget build(BuildContext context) {
    const r = JourneyTokens.milestoneRadius;
    // A square of side r·√2 rotated 45° fits inside the r-circle.
    final side = r * math.sqrt2;
    return SizedBox(
      width: r * 2,
      height: r * 2,
      child: Center(
        child: Transform.rotate(
          angle: math.pi / 4,
          child: Container(
            width: side,
            height: side,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color.lerp(colour, Colors.white, 0.25)!, colour],
              ),
              border:
                  isNew
                      ? Border.all(color: JourneyTokens.gold, width: 3)
                      : Border.all(
                        color: Colors.white.withValues(alpha: 0.7),
                        width: 1.5,
                      ),
              boxShadow: [
                BoxShadow(
                  color: colour.withValues(alpha: 0.45),
                  blurRadius: 14,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Transform.rotate(
              angle: -math.pi / 4,
              child: Icon(icon, color: Colors.white, size: 24),
            ),
          ),
        ),
      ),
    );
  }
}

/// r30 cluster disc with a "+N" badge.
class JourneyClusterDisc extends StatelessWidget {
  const JourneyClusterDisc({
    super.key,
    required this.colour,
    required this.count,
    this.isNew = false,
  });

  final Color colour;
  final int count;
  final bool isNew;

  @override
  Widget build(BuildContext context) {
    const r = JourneyTokens.milestoneRadius;
    return SizedBox(
      width: r * 2,
      height: r * 2,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: r * 2,
            height: r * 2,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color.lerp(colour, Colors.white, 0.25)!, colour],
              ),
              border:
                  isNew
                      ? Border.all(color: JourneyTokens.gold, width: 3)
                      : Border.all(
                        color: Colors.white.withValues(alpha: 0.7),
                        width: 1.5,
                      ),
              boxShadow: [
                BoxShadow(
                  color: colour.withValues(alpha: 0.45),
                  blurRadius: 14,
                  spreadRadius: 2,
                ),
              ],
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.emoji_events,
              color: Colors.white,
              size: 26,
            ),
          ),
          Positioned(
            right: -6,
            top: -4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colour, width: 1.5),
              ),
              child: Text(
                '+$count',
                style: TextStyle(
                  color: colour,
                  fontWeight: FontWeight.w800,
                  fontSize: JourneyTokens.minLabel,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Cluster list sheet ────────────────────────────────────────────────────────

/// Lists a cluster's badges; tapping one hands it to [onOpen].
class JourneyClusterSheet extends StatelessWidget {
  const JourneyClusterSheet({
    super.key,
    required this.cluster,
    required this.onOpen,
  });

  final JourneyCluster cluster;
  final ValueChanged<Achievement> onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: Text(
              '${cluster.milestones.length} badges',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final m in cluster.milestones)
                  ListTile(
                    leading: Icon(
                      journeyGlyph(m.achievement),
                      color: journeyTierColour(m.achievement),
                    ),
                    title: Text(m.achievement.title),
                    subtitle: Text(m.achievement.description),
                    trailing:
                        m.isNew
                            ? const _NewTag()
                            : const Icon(Icons.chevron_right),
                    onTap: () => onOpen(m.achievement),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _NewTag extends StatelessWidget {
  const _NewTag();

  @override
  Widget build(BuildContext context) => const JourneyNewChip();
}

/// The gold "NEW" chip for finds not seen on Journey before (M329).
class JourneyNewChip extends StatelessWidget {
  const JourneyNewChip({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: JourneyTokens.gold,
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Text(
        'NEW',
        style: TextStyle(
          color: Colors.black,
          fontSize: JourneyTokens.minLabel,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

// ── Path nodes ────────────────────────────────────────────────────────────────

/// Side label shared by milestone and cluster nodes: on the right of nodes in
/// the left half, on the left of nodes in the right half. Min 12 pt.
class _SideLabel extends StatelessWidget {
  const _SideLabel({
    required this.center,
    required this.canvasWidth,
    required this.title,
    required this.subtitle,
    this.isNew = false,
  });

  final Offset center;
  final double canvasWidth;
  final String title;
  final String subtitle;
  final bool isNew;

  @override
  Widget build(BuildContext context) {
    const r = JourneyTokens.milestoneRadius;
    final cs = Theme.of(context).colorScheme;
    final isLeft = center.dx < canvasWidth * 0.5;
    final labelWidth = (canvasWidth * 0.34).clamp(90.0, 150.0);
    return Positioned(
      left: isLeft ? center.dx + r + 10 : null,
      right: isLeft ? null : canvasWidth - center.dx + r + 10,
      top: center.dy - 22,
      width: labelWidth,
      child: Column(
        crossAxisAlignment:
            isLeft ? CrossAxisAlignment.start : CrossAxisAlignment.end,
        children: [
          if (isNew) ...[const JourneyNewChip(), const SizedBox(height: 2)],
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: isLeft ? TextAlign.start : TextAlign.end,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: cs.onSurface,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: cs.onSurface.withValues(alpha: 0.6),
              fontSize: JourneyTokens.minLabel,
            ),
          ),
        ],
      ),
    );
  }
}

/// Phase 1 milestone node: diamond + label (M327).
class JourneyMilestoneNode extends StatelessWidget {
  const JourneyMilestoneNode({
    super.key,
    required this.milestone,
    required this.center,
    required this.canvasWidth,
    required this.onTap,
  });

  final JourneyMilestone milestone;
  final Offset center;
  final double canvasWidth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const r = JourneyTokens.milestoneRadius;
    final a = milestone.achievement;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: center.dx - r,
          top: center.dy - r,
          child: Semantics(
            button: true,
            label: 'Badge: ${a.title}',
            child: GestureDetector(
              key: ValueKey('journey_milestone_${a.id}'),
              onTap: onTap,
              child: JourneyDiamond(
                colour: journeyTierColour(a),
                icon: journeyGlyph(a),
                isNew: milestone.isNew,
              ),
            ),
          ),
        ),
        _SideLabel(
          center: center,
          canvasWidth: canvasWidth,
          title: a.title,
          subtitle: journeyMilestoneSubtitle(a),
          isNew: milestone.isNew,
        ),
      ],
    );
  }
}

/// Phase 1 cluster node: "+N" disc + "N badges" label (M327).
class JourneyClusterNode extends StatelessWidget {
  const JourneyClusterNode({
    super.key,
    required this.cluster,
    required this.center,
    required this.canvasWidth,
    required this.onTap,
  });

  final JourneyCluster cluster;
  final Offset center;
  final double canvasWidth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const r = JourneyTokens.milestoneRadius;
    final n = cluster.milestones.length;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: center.dx - r,
          top: center.dy - r,
          child: Semantics(
            button: true,
            label: '$n badges',
            child: GestureDetector(
              key: const ValueKey('journey_cluster'),
              onTap: onTap,
              child: JourneyClusterDisc(
                colour: JourneyTokens.gold,
                count: n,
                isNew: cluster.isNew,
              ),
            ),
          ),
        ),
        _SideLabel(
          center: center,
          canvasWidth: canvasWidth,
          title: '$n badges',
          subtitle: cluster.milestones.first.achievement.title,
          isNew: cluster.isNew,
        ),
      ],
    );
  }
}
