import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../../../core/country_names.dart';
import '../../../core/providers.dart';
import '../../../core/ux_v3_flags.dart';
import '../../../core/theme/roavvy_colours.dart';
import '../../badges/badges_providers.dart' show openBadges;
import '../../../core/heritage_flags.dart';
import '../../challenge/daily_challenge_stats.dart';
import '../../challenge/heritage_naming.dart';
import '../../commerce_entry/commerce_entry.dart';

/// Tabbed achievement gallery for the Stats screen (M97, ADR-148).
///
/// Tabs: Countries | Continents | Trips | UNESCO | All.
/// Unlocked rows: gold accent, trophy icon, unlock date, optional merch CTA.
/// Locked rows: dimmed, lock icon, LinearProgressIndicator.
class AchievementGallery extends ConsumerWidget {
  const AchievementGallery({
    super.key,
    required this.unlockedById,
    required this.countryCount,
    required this.continentCount,
    required this.tripCount,
    required this.thisYearCount,
    required this.heritageCount,
    this.showChallengeStats = true,
  });

  /// M364: false on the Stats story, which shows the Daily Challenge once
  /// (its own card); the UNESCO tab then lists heritage badges only.
  final bool showChallengeStats;

  final Map<String, DateTime> unlockedById;
  final int countryCount;
  final int continentCount;
  final int tripCount;
  final int thisYearCount;
  final int heritageCount;

  int _currentProgress(Achievement a) => switch (a.category) {
    AchievementCategory.countries => countryCount,
    AchievementCategory.continents => continentCount,
    AchievementCategory.trips => tripCount,
    AchievementCategory.thisYear => thisYearCount,
    AchievementCategory.heritageSites => heritageCount,
  };

  List<Achievement> _forCategory(AchievementCategory cat) =>
      kAchievements.where((a) => a.category == cat).toList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final challengeAggregate =
        ref.watch(challengeAggregateProvider).valueOrNull;

    return DefaultTabController(
      length: 5,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Achievements',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                // M363: the Badges screen, with ux_v3_progress on.
                if (ref.watch(uxV3FlagsProvider).progress)
                  TextButton(
                    key: const Key('gallery-see-all-badges'),
                    onPressed: () => openBadges(context),
                    child: const Text('See all'),
                  ),
              ],
            ),
          ),
          const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: '🌍 Countries'),
              Tab(text: '🗺️ Continents'),
              Tab(text: '✈️ Trips'),
              Tab(text: '🏛️ UNESCO'),
              Tab(text: '📋 All'),
            ],
          ),
          SizedBox(
            height: 380,
            child: TabBarView(
              children: [
                _AchievementList(
                  achievements: _forCategory(AchievementCategory.countries),
                  unlockedById: unlockedById,
                  currentProgress: _currentProgress,
                ),
                _AchievementList(
                  achievements: _forCategory(AchievementCategory.continents),
                  unlockedById: unlockedById,
                  currentProgress: _currentProgress,
                ),
                _AchievementList(
                  achievements: _forCategory(AchievementCategory.trips),
                  unlockedById: unlockedById,
                  currentProgress: _currentProgress,
                ),
                _UnescoTab(
                  heritageCount: heritageCount,
                  unlockedById: unlockedById,
                  currentProgress: _currentProgress,
                  challengeAggregate:
                      showChallengeStats ? challengeAggregate : null,
                ),
                _AchievementList(
                  achievements: kAchievements,
                  unlockedById: unlockedById,
                  currentProgress: _currentProgress,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── UNESCO tab ────────────────────────────────────────────────────────────────

class _UnescoTab extends ConsumerWidget {
  const _UnescoTab({
    required this.heritageCount,
    required this.unlockedById,
    required this.currentProgress,
    required this.challengeAggregate,
  });

  final int heritageCount;
  final Map<String, DateTime> unlockedById;
  final int Function(Achievement) currentProgress;
  final ChallengeAggregate? challengeAggregate;

  void _showContributingSites(
    BuildContext context,
    Achievement a,
    List<VisitedHeritageSite> allVisited,
  ) {
    // Sort by firstSeen so the user sees the chronological journey.
    final sorted = [...allVisited]..sort((x, y) {
      return x.firstSeen.compareTo(y.firstSeen);
    });
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _HeritageContributorsSheet(achievement: a, sites: sorted),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final visitedSites =
        ref.watch(visitedHeritageProvider).valueOrNull ?? const [];
    final whsAchievements =
        kAchievements
            .where((a) => a.category == AchievementCategory.heritageSites)
            .toList();
    final agg = challengeAggregate;

    return ListView(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      children: [
        // ── Challenge stats card ──────────────────────────────────────────
        if (agg != null) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            // M374/M377: one name, "Heritage Daily" (heritage_v2).
            child: Text(
              heritageGameName(v2: ref.watch(heritageV2Provider)),
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _ChallengeStatCell(
                    label: 'Streak',
                    value:
                        agg.currentStreak == 0 ? '—' : '${agg.currentStreak}',
                    icon: Icons.local_fire_department,
                    iconColor:
                        agg.currentStreak >= 2
                            ? Colors.orange
                            : theme.colorScheme.onSurfaceVariant,
                  ),
                  _ChallengeStatCell(
                    label: 'Best',
                    value: agg.bestStreak == 0 ? '—' : '${agg.bestStreak}',
                    icon: Icons.emoji_events_outlined,
                    iconColor: RoavvyColours.roavvyGold,
                  ),
                  _ChallengeStatCell(
                    label: 'Solved',
                    value:
                        agg.totalPlayed == 0
                            ? '—'
                            : '${(agg.totalSolved / agg.totalPlayed * 100).round()}%',
                    icon: Icons.check_circle_outline,
                    iconColor: Colors.green,
                  ),
                  _ChallengeStatCell(
                    label: 'Avg clues',
                    value:
                        agg.totalSolved == 0
                            ? '—'
                            : agg.avgClues.toStringAsFixed(1),
                    icon: Icons.lightbulb_outline,
                    iconColor: Colors.amber,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],

        // ── Heritage site achievements ────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Text(
            'Heritage Sites  ·  $heritageCount visited',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        for (final a in whsAchievements)
          _AchievementRow(
            achievement: a,
            unlockDate: unlockedById[a.id],
            current: currentProgress(a),
            onTap:
                unlockedById.containsKey(a.id) && visitedSites.isNotEmpty
                    ? () => _showContributingSites(context, a, visitedSites)
                    : null,
          ),
      ],
    );
  }
}

class _ChallengeStatCell extends StatelessWidget {
  const _ChallengeStatCell({
    required this.label,
    required this.value,
    required this.icon,
    required this.iconColor,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: iconColor),
        const SizedBox(height: 4),
        Text(
          value,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _AchievementList extends StatelessWidget {
  const _AchievementList({
    required this.achievements,
    required this.unlockedById,
    required this.currentProgress,
  });

  final List<Achievement> achievements;
  final Map<String, DateTime> unlockedById;
  final int Function(Achievement) currentProgress;

  @override
  Widget build(BuildContext context) {
    final unlocked =
        achievements.where((a) => unlockedById.containsKey(a.id)).toList()
          ..sort((a, b) => unlockedById[b.id]!.compareTo(unlockedById[a.id]!));
    final locked =
        achievements.where((a) => !unlockedById.containsKey(a.id)).toList();
    final items = [...unlocked, ...locked];

    return ListView.builder(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final a = items[index];
        final unlockDate = unlockedById[a.id];
        return _AchievementRow(
          achievement: a,
          unlockDate: unlockDate,
          current: currentProgress(a),
        );
      },
    );
  }
}

// ── Rarity ────────────────────────────────────────────────────────────────────

enum _Rarity { common, rare, epic, legendary }

_Rarity _rarityFor(Achievement a) {
  if (a.progressTarget >= 150) return _Rarity.legendary;
  if (a.progressTarget >= 50) return _Rarity.epic;
  if (a.progressTarget >= 15) return _Rarity.rare;
  return _Rarity.common;
}

Color _rarityColor(_Rarity r) => switch (r) {
  _Rarity.legendary => const Color(0xFFF2C94C),
  _Rarity.epic => const Color(0xFF9B51E0),
  _Rarity.rare => const Color(0xFF2F80ED),
  _Rarity.common => const Color(0xFF6B7280),
};

String _rarityLabel(_Rarity r) => switch (r) {
  _Rarity.legendary => '👑 Legendary',
  _Rarity.epic => '💜 Epic',
  _Rarity.rare => '💙 Rare',
  _Rarity.common => 'Common',
};

// ── Category helpers ──────────────────────────────────────────────────────────

Color achievementCategoryColor(AchievementCategory cat) => switch (cat) {
  AchievementCategory.countries => const Color(0xFF2F80ED),
  AchievementCategory.continents => const Color(0xFF27AE60),
  AchievementCategory.trips => const Color(0xFF9B51E0),
  AchievementCategory.thisYear => const Color(0xFF00ACC1),
  AchievementCategory.heritageSites => RoavvyColours.roavvyGold,
};

String achievementCategoryEmoji(AchievementCategory cat) => switch (cat) {
  AchievementCategory.countries => '🌍',
  AchievementCategory.continents => '🗺️',
  AchievementCategory.trips => '✈️',
  AchievementCategory.thisYear => '📅',
  AchievementCategory.heritageSites => '🏛️',
};

/// Returns a unique emoji that reflects the spirit of each achievement.
/// Falls back to the category emoji if the id is unrecognised.
String achievementEmoji(String id) => switch (id) {
  // ── Country milestones ──────────────────────────────────────────────────
  'countries_1' => '🎫', // First Stamp
  'countries_3' => '📌', // Triple Stamp
  'countries_5' => '🛫', // Frequent Flyer
  'countries_10' => '🧳', // Seasoned Traveller
  'countries_15' => '🌍', // Well Travelled
  'countries_20' => '📗', // Passport Regular
  'countries_25' => '🌐', // Globetrotter
  'countries_30' => '🚀', // Borderless
  'countries_40' => '🌅', // Horizon Chaser
  'countries_50' => '🌎', // World Explorer
  'countries_75' => '🧭', // Pathfinder
  'countries_100' => '💯', // Century Club
  'countries_125' => '🎩', // Grand Tourist
  'countries_150' => '🏃', // Marathon Traveller
  'countries_195' => '🌟', // World Complete
  // ── Continent milestones ────────────────────────────────────────────────
  'continents_2' => '⚖️', // Two Worlds
  'continents_3' => '🪨', // Continental Drift
  'continents_4' => '🔷', // Four Corners
  'continents_5' => '🖐️', // Five Continent Traveller
  'continents_all' => '🌍', // All Six
  // ── Continent deep-dives ────────────────────────────────────────────────
  'continent_europe_3' => '🏰', // Europe Initiate
  'continent_europe_5' => '⛪', // Europe Explorer
  'continent_europe_10' => '🎭', // European Adventurer
  'continent_asia_3' => '🏯', // Asia Initiate
  'continent_asia_5' => '🐉', // Asia Explorer
  'continent_africa_3' => '🦁', // Africa Explorer
  'continent_north_america_3' => '🦅', // North America Explorer
  'continent_south_america_3' => '🦜', // South America Explorer
  'continent_oceania_3' => '🦘', // Oceania Explorer
  // ── Regions ─────────────────────────────────────────────────────────────
  'region_mediterranean' => '⛵', // Mediterranean Explorer
  'region_southeast_asia' => '🛕', // Southeast Asia Explorer
  // ── Trip milestones ─────────────────────────────────────────────────────
  'trips_1' => '✈️', // First Trip
  'trips_3' => '🎒', // Regular Traveller
  'trips_5' => '🛩️', // Jet Setter
  'trips_10' => '🛫', // Miles Ahead
  'trips_25' => '🌀', // Frequent Departure
  'trips_50' => '💫', // Always Moving
  // ── Passport stamps ─────────────────────────────────────────────────────
  'passport_10' => '📮', // 10 Stamps
  'passport_25' => '📬', // 25 Stamps
  'passport_50' => '🗃️', // Stamp Collector
  // ── UNESCO / Heritage ────────────────────────────────────────────────────
  'whs_1' => '🏛️', // First Heritage Site
  'whs_5' => '🔍', // Heritage Explorer
  'whs_10' => '🎯', // Heritage Hunter
  'whs_25' => '📚', // Heritage Enthusiast
  'whs_50' => '🎓', // Heritage Scholar
  'whs_100' => '👑', // World Heritage Legend
  'whs_natural_1' => '🌿', // Natural Wonder
  'whs_cultural_1' => '🎨', // Cultural Explorer
  'whs_mixed_1' => '⚗️', // Mixed Heritage
  // ── This year ───────────────────────────────────────────────────────────
  'year_countries_3' => '🗓️', // Year Tripper
  'year_countries_5' => '📅', // Year Explorer
  'year_countries_10' => '🎆', // Big Year
  _ => '🌍',
};

// ── Achievement row ───────────────────────────────────────────────────────────

class _AchievementRow extends ConsumerWidget {
  const _AchievementRow({
    required this.achievement,
    required this.unlockDate,
    required this.current,
    this.onTap,
  });

  final Achievement achievement;
  final DateTime? unlockDate;
  final int current;
  final VoidCallback? onTap;

  bool get isUnlocked => unlockDate != null;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    // M362: target-based "rarity" is a second ladder; with ux_v3_progress it
    // is gone (every row is plain, no badge, no legendary glow).
    final rarity =
        ref.watch(uxV3FlagsProvider).progress
            ? _Rarity.common
            : _rarityFor(achievement);
    final catColor = achievementCategoryColor(achievement.category);
    final catEmoji = achievementCategoryEmoji(achievement.category);
    final remaining = achievement.progressTarget - current;
    final progress = (current / achievement.progressTarget).clamp(0.0, 1.0);
    final isSoClose = !isUnlocked && remaining <= 3;

    return Opacity(
      opacity: isUnlocked ? 1.0 : 0.78,
      child: InkWell(
        onTap:
            onTap == null
                ? null
                : () {
                  HapticFeedback.lightImpact();
                  onTap!();
                },
        borderRadius: BorderRadius.circular(12),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
          decoration: BoxDecoration(
            color:
                isUnlocked
                    ? catColor.withValues(alpha: 0.10)
                    : catColor.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(12),
            border: Border(
              left: BorderSide(
                color: isUnlocked ? catColor : catColor.withValues(alpha: 0.35),
                width: 4,
              ),
            ),
            boxShadow:
                isUnlocked && rarity == _Rarity.legendary
                    ? [
                      BoxShadow(
                        color: catColor.withValues(alpha: 0.22),
                        blurRadius: 14,
                        spreadRadius: 0,
                      ),
                    ]
                    : null,
          ),
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Achievement badge circle ───────────────────────────────
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color:
                          isUnlocked
                              ? catColor.withValues(alpha: 0.18)
                              : catColor.withValues(alpha: 0.07),
                      shape: BoxShape.circle,
                      border:
                          isUnlocked
                              ? Border.all(color: catColor, width: 2)
                              : Border.all(
                                color: catColor.withValues(alpha: 0.25),
                                width: 1.5,
                              ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      isUnlocked ? achievementEmoji(achievement.id) : catEmoji,
                      style: TextStyle(fontSize: isUnlocked ? 24 : 20),
                    ),
                  ),
                  // Checkmark badge for unlocked achievements
                  if (isUnlocked)
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: catColor,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.5),
                        ),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.check,
                          size: 11,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              // ── Content ───────────────────────────────────────────────
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Title + rarity + merch
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            achievement.title,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              color:
                                  isUnlocked
                                      ? null
                                      : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        _RarityBadge(rarity: rarity),
                        if (isUnlocked && achievement.merch != null)
                          LegacyMerchGate(
                            child: Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: _MerchChip(achievement: achievement),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      achievement.description,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 7),
                    // ── Unlocked state ─────────────────────────────────
                    if (isUnlocked) ...[
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: catColor,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.check,
                                  size: 11,
                                  color: Colors.white,
                                ),
                                SizedBox(width: 3),
                                Text(
                                  'UNLOCKED',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _fmtDate(unlockDate!),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          if (onTap != null) ...[
                            const Spacer(),
                            Text(
                              'See sites →',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: catColor,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ] else ...[
                      // ── Locked progress ──────────────────────────────
                      LinearProgressIndicator(
                        value: progress,
                        minHeight: 6,
                        borderRadius: BorderRadius.circular(3),
                        backgroundColor: catColor.withValues(alpha: 0.12),
                        valueColor: AlwaysStoppedAnimation<Color>(catColor),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Text(
                            '$current / ${achievement.progressTarget}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const Spacer(),
                          if (isSoClose)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: catColor,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '🔥 $remaining to go!',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            )
                          else
                            Text(
                              '$remaining more to go',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: catColor,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _fmtDate(DateTime dt) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }
}

// ── Rarity badge ──────────────────────────────────────────────────────────────

class _RarityBadge extends StatelessWidget {
  const _RarityBadge({required this.rarity});

  final _Rarity rarity;

  @override
  Widget build(BuildContext context) {
    if (rarity == _Rarity.common) return const SizedBox.shrink();
    final color = _rarityColor(rarity);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        _rarityLabel(rarity),
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: color,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

// ── Heritage contributors sheet ───────────────────────────────────────────────

/// Bottom sheet listing the visited heritage sites that earned a [Achievement].
class _HeritageContributorsSheet extends StatelessWidget {
  const _HeritageContributorsSheet({
    required this.achievement,
    required this.sites,
  });

  final Achievement achievement;
  final List<VisitedHeritageSite> sites;

  static String _flag(String iso) {
    if (iso.length != 2) return '';
    const base = 0x1F1E6;
    return String.fromCharCode(base + iso.codeUnitAt(0) - 65) +
        String.fromCharCode(base + iso.codeUnitAt(1) - 65);
  }

  static String _fmtDate(DateTime dt) {
    const m = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${m[dt.month - 1]} ${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Only the sites that contributed to this specific achievement tier count.
    // All visited sites count — cap list at achievement target for display.
    final display = sites.take(achievement.progressTarget).toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.55,
      minChildSize: 0.4,
      maxChildSize: 0.85,
      builder:
          (ctx, scrollCtrl) => Container(
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
            ),
            child: ListView(
              controller: scrollCtrl,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                // Drag handle
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                // Header
                Row(
                  children: [
                    const Icon(
                      Icons.emoji_events_outlined,
                      color: RoavvyColours.roavvyGold,
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        achievement.title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${sites.length} heritage site${sites.length == 1 ? '' : 's'} visited',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                const Divider(height: 1),
                const SizedBox(height: 8),
                // Site list
                for (final site in display)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _flag(site.countryCode),
                          style: const TextStyle(fontSize: 20),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                site.name,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                '${kCountryNames[site.countryCode] ?? site.countryCode} · '
                                'First visited ${_fmtDate(site.firstSeen)}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                if (sites.length > achievement.progressTarget) ...[
                  const Divider(height: 24),
                  Text(
                    '+ ${sites.length - achievement.progressTarget} more visited site'
                    '${(sites.length - achievement.progressTarget) == 1 ? '' : 's'}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
          ),
    );
  }
}

class _MerchChip extends StatelessWidget {
  const _MerchChip({required this.achievement});

  final Achievement achievement;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: () => CommerceEntry.openAchievementMerch(context, achievement),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: Theme.of(context).textTheme.labelSmall,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        side: const BorderSide(color: RoavvyColours.roavvyCoral),
      ),
      child: const Text('Make tee'),
    );
  }
}
