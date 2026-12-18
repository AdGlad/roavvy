import 'package:flutter/material.dart';
import 'package:shared_models/shared_models.dart';

import '../challenge/daily_challenge_stats.dart';
import '../commerce_entry/commerce_entry.dart';
import '../journey/recap/recap_archive.dart';
import '../journey/year_in_travel_screen.dart';
import '../journey/year_recap_launcher.dart';
import 'widgets/achievement_gallery.dart';
import 'widgets/daily_challenge_card.dart';
import 'widgets/deepest_region_card.dart';
import 'widgets/merch_moments_section.dart';
import 'widgets/rarest_visits_card.dart';
import 'widgets/stats_grid.dart';
import 'widgets/stats_records_row.dart';
import 'widgets/travel_heatmap_card.dart';
import 'widgets/travel_progress_hero.dart';
import 'widgets/year_in_review_card.dart';

/// Sections of the Stats story, top to bottom (M364, R13).
enum StatsStorySection { header, records, badges, thisYear, details }

/// Key of a story section's column, for tests and scroll targets.
Key statsStorySectionKey(StatsStorySection s) => Key('stats_story_${s.name}');

/// The data the Stats story reads; gathered by [StatsScreen].
class StatsStoryData {
  const StatsStoryData({
    required this.countryCount,
    required this.continentCount,
    required this.tripCount,
    required this.heritageCount,
    required this.visits,
    required this.unlockedById,
    required this.thisYearCount,
    required this.yearCardCount,
    required this.xpLevel,
    required this.oneRecap,
    this.recapYear,
    this.challengeAggregate,
    this.seasonGoal,
  });

  final int countryCount;
  final int continentCount;
  final int tripCount;
  final int heritageCount;
  final List<EffectiveVisitedCountry>? visits;
  final Map<String, DateTime> unlockedById;
  final int thisYearCount;

  /// Countries on the year card (the recap's own number with one recap).
  final int yearCardCount;
  final int xpLevel;
  final bool oneRecap;

  /// The year the card is about (one recap); null = this calendar year.
  final int? recapYear;
  final ChallengeAggregate? challengeAggregate;
  final SeasonGoalProgress? seasonGoal;
}

/// Stats as a story (M364, `ux_v3_progress`): header (level + next goal) →
/// records → badges → this year → details. Each metric shows once: the
/// country count only in the header, the Daily Challenge only in records,
/// the next goal only in the header.
///
/// [stagger] wraps section `i` (0-based) in the screen's entry animation.
/// [showHeader] false leaves out the app bar and the level header (the You
/// tab has its own, M365). [anchors] puts a key on a section for scrolling.
List<Widget> buildStatsStorySlivers(
  BuildContext context,
  StatsStoryData d, {
  required Widget Function(int index, Widget child) stagger,
  bool showHeader = true,
  Map<StatsStorySection, GlobalKey> anchors = const {},
}) {
  Widget section(
    int i,
    StatsStorySection s,
    List<Widget> children, {
    EdgeInsets padding = const EdgeInsets.only(bottom: 24),
  }) => SliverToBoxAdapter(
    child: stagger(
      i,
      Padding(
        key: anchors[s],
        padding: padding,
        child: Column(
          key: statsStorySectionKey(s),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );

  final visits = d.visits;
  final showYearCard = d.yearCardCount > 0 || d.seasonGoal != null;

  return [
    if (showHeader) ...[
      const SliverAppBar(title: Text('Stats'), floating: true, snap: true),

      // ── Header: level chip + next goal (and the one country count) ───
      section(0, StatsStorySection.header, [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: TravelProgressHero(
            countryCount: d.countryCount,
            unlockedIds: d.unlockedById.keys.toSet(),
            continentCount: d.continentCount,
            tripCount: d.tripCount,
            heritageCount: d.heritageCount,
            visits: visits,
            xpLevel: d.xpLevel,
          ),
        ),
      ]),
    ],

    // ── Records ────────────────────────────────────────────────────────
    section(1, StatsStorySection.records, [
      const StatsSectionTitle('Records'),
      const StatsRecordsRow(),
      const SizedBox(height: 12),
      StatsGrid(
        countryCount: d.countryCount,
        continentCount: d.continentCount,
        tripCount: d.tripCount,
        heritageCount: d.heritageCount,
        visits: visits,
        showCountries: false,
      ),
      if (d.challengeAggregate != null) ...[
        const SizedBox(height: 20),
        DailyChallengeCard(aggregate: d.challengeAggregate!),
      ],
    ]),

    // ── Badges preview ─────────────────────────────────────────────────
    // Its "See all" opens the Badges screen (M363 openBadges).
    section(2, StatsStorySection.badges, [
      AchievementGallery(
        unlockedById: d.unlockedById,
        countryCount: d.countryCount,
        continentCount: d.continentCount,
        tripCount: d.tripCount,
        thisYearCount: d.thisYearCount,
        heritageCount: d.heritageCount,
        showChallengeStats: false,
      ),
    ]),

    // ── This year ──────────────────────────────────────────────────────
    section(3, StatsStorySection.thisYear, [
      const StatsSectionTitle('This year'),
      if (showYearCard)
        YearInReviewCard(
          thisYearCount: d.yearCardCount,
          year: d.recapYear,
          oneRecap: d.oneRecap,
          useSeasonGoal: true,
          seasonGoal: d.seasonGoal,
          onTap:
              d.oneRecap
                  ? (year) =>
                      openYearRecap(context, year, YearRecapSource.statsCard)
                  : null,
        ),
      const SizedBox(height: 12),
      const RecapEarlierYearsRow(),
      if (!d.oneRecap)
        const YearInTravelEntryCard(
          margin: EdgeInsets.fromLTRB(16, 0, 16, 0),
          source: YearRecapSource.statsCard,
        ),
    ]),

    // ── Details ────────────────────────────────────────────────────────
    section(4, StatsStorySection.details, [
      const StatsSectionTitle('Details'),
      if (visits != null && visits.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: TravelHeatmapCard(visits: visits),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: RarestVisitsCard(visits: visits),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: DeepestRegionCard(visits: visits),
      ),
    ]),

    // ── Commerce (ADR-180): collapses when off ─────────────────────────
    SliverToBoxAdapter(
      child: LegacyMerchGate(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: MerchMomentsSection(unlockedById: d.unlockedById),
        ),
      ),
    ),
    SliverToBoxAdapter(child: CommerceEntry.myTeesCard()),
  ];
}
