import 'package:flutter/material.dart';

import 'package:shared_models/shared_models.dart';

import '../../xp/level_style.dart';
import '../../xp/xp_event.dart';
import '../model/journey_model.dart';
import 'journey_tokens.dart';

/// Scroll offsets for the collapsing header (M328). Two thresholds give
/// hysteresis so the header does not flicker at the boundary.
const kJourneyCollapseAt = 48.0;
const kJourneyExpandAt = 8.0;

/// "120 XP to Pathfinder", or "Top level reached".
String journeyXpCaption(JourneyXp xp) {
  final next = LevelTable.next(xp.level);
  if (xp.xpToNextLevel <= 0 || next == null) return 'Top level reached';
  return '${xp.xpToNextLevel} XP to ${next.name}';
}

/// [XpState] for the shared levels sheet, from the Journey snapshot.
XpState journeyXpState(JourneyXp xp) => XpState(
  totalXp: xp.totalXp,
  level: xp.level,
  levelLabel:
      xp.levelLabel.isEmpty ? LevelTable.levels.first.name : xp.levelLabel,
  progressFraction: xp.progressFraction,
  xpToNextLevel: xp.xpToNextLevel,
);

/// The 56 pt bar the Journey header collapses to on scroll (M328): level
/// badge, slim XP bar with caption (tap → levels sheet) and a share icon.
class JourneyCollapsedBar extends StatelessWidget {
  const JourneyCollapsedBar({
    super.key,
    required this.xp,
    required this.onLevelsTap,
    required this.onShare,
    this.ladder = false,
  });

  static const height = 56.0;

  /// M362 (`ux_v3_progress`): the level pill takes its colour from
  /// [LevelTable] (white text) instead of gold.
  final bool ladder;

  final JourneyXp xp;
  final VoidCallback onLevelsTap;
  final VoidCallback? onShare;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final label =
        xp.levelLabel.isEmpty ? LevelTable.levels.first.name : xp.levelLabel;
    // Dynamic Type: the bar is a fixed 56 pt, so cap the scale inside it.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: SizedBox(
        key: const Key('journey_collapsed_bar'),
        height: height,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  button: true,
                  label:
                      'Level ${xp.level} $label. ${journeyXpCaption(xp)}. '
                      'Show levels',
                  child: GestureDetector(
                    key: const Key('journey_xp_bar'),
                    behavior: HitTestBehavior.opaque,
                    onTap: onLevelsTap,
                    child: ExcludeSemantics(
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            key: const Key('journey_level_pill'),
                            decoration: BoxDecoration(
                              color:
                                  ladder
                                      ? levelColour(xp.level)
                                      : JourneyTokens.gold,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              'Lv${xp.level}',
                              style: TextStyle(
                                color: ladder ? Colors.white : Colors.black,
                                fontWeight: FontWeight.w800,
                                fontSize: JourneyTokens.minLabel,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Row(
                                  children: [
                                    SizedBox(
                                      width: 72,
                                      child: LinearProgressIndicator(
                                        value: xp.progressFraction.clamp(
                                          0.0,
                                          1.0,
                                        ),
                                        minHeight: 4,
                                        borderRadius: BorderRadius.circular(2),
                                        color: cs.primary,
                                        backgroundColor: cs.primary.withValues(
                                          alpha: 0.15,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        journeyXpCaption(xp),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: JourneyTokens.minLabel,
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Share your journey',
                onPressed: onShare,
                icon: const Icon(Icons.ios_share),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Floating "↑ Now" pill (M328): fades in once the user scrolls past the first
/// year section; tap scrolls back to the top.
class JourneyBackToNowPill extends StatelessWidget {
  const JourneyBackToNowPill({
    super.key,
    required this.visible,
    required this.onTap,
  });

  final bool visible;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reduce = MediaQuery.of(context).disableAnimations;
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: reduce ? Duration.zero : const Duration(milliseconds: 200),
        child: Semantics(
          button: true,
          label: 'Back to now',
          excludeSemantics: true,
          child: Material(
            color: cs.primary,
            elevation: 4,
            shape: const StadiumBorder(),
            child: InkWell(
              key: const Key('journey_back_to_now'),
              customBorder: const StadiumBorder(),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.arrow_upward, size: 16, color: cs.onPrimary),
                    const SizedBox(width: 4),
                    Text(
                      'Now',
                      style: TextStyle(
                        color: cs.onPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Scroll offset after which the back-to-now pill shows: the start of the
/// second year section, i.e. once the first section has scrolled past. With a
/// single section, after the first two screen-heights' worth of nodes.
double journeyBackToNowThreshold({
  required List<JourneyItem> items,
  required List<Offset> positions,
  required double topPadding,
  required double fallback,
}) {
  var headers = 0;
  for (var i = 0; i < items.length; i++) {
    if (items[i] is JourneySectionHeader) {
      headers++;
      if (headers == 2) return positions[i].dy - topPadding;
    }
  }
  return fallback;
}
