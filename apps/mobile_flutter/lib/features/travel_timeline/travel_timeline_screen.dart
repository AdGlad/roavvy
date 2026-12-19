import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart';
import 'package:shared_models/shared_models.dart';

import '../../core/ux_v3_flags.dart';
import '../../core/continent_emoji.dart';
import '../../core/country_names.dart';
import '../../core/analytics/app_analytics.dart';
import '../badges/badges_providers.dart' show openBadges;
import '../celebration/celebration_event.dart';
import '../celebration/celebration_moment_view.dart';
import '../celebration/celebration_queue.dart';
import '../commerce_entry/commerce_entry.dart';
import '../journey/journey_feedback.dart';
import '../journey/journey_reveal.dart';
import '../share_card/share_card_sheet.dart';
import '../journey/journey_flags.dart';
import '../journey/data/journey_seen_store.dart';
import '../journey/journey_providers.dart';
import '../journey/model/journey_model.dart';
import '../journey/widgets/journey_header.dart';
import '../journey/widgets/journey_milestone_nodes.dart';
import '../journey/widgets/journey_next_node.dart';
import '../journey/widgets/journey_reveal_drop.dart';
import '../journey/widgets/journey_record_node.dart';
import '../journey/quokka_guide.dart';
import '../journey/widgets/journey_quokka_guide.dart';
import '../journey/widgets/journey_sections.dart';
import '../journey/widgets/journey_seasons.dart';
import '../journey/widgets/journey_side_quests.dart';
import '../journey/seasons_providers.dart';
import '../journey/widgets/journey_sparkle.dart';
import '../journey/widgets/journey_tokens.dart';
import '../journey/year_in_travel_screen.dart';
import '../map/xp_level_bar.dart';
import '../celebration/celebration_mode.dart';
import 'country_scene_icons.dart';
import 'journey_share_exporter.dart';
import 'timeline_painter.dart';
import 'trip_detail_sheet.dart';

// ── Layout constants ──────────────────────────────────────────────────────────

const _kNodeRadiusFirst = 34.0; // first-visit trip node
const _kNodeRadiusRepeat = 28.0; // repeat-visit trip node
const _kAchievementRadius = 38.0;
const _kNodeSpacing = 130.0;
const _kTopPadding = 56.0;

/// Phase 2 leaves room above the next node for the Quokka guide's hint
/// bubble (M337).
double _topPadding(bool phase2) => phase2 ? 104.0 : _kTopPadding;
const _kBottomPadding = 96.0;

// Keep a single shared radius for the painter's path routing.
const _kNodeRadius = _kNodeRadiusFirst;

final _kMonthYear = DateFormat('MMM yyyy');

// ── Analytics ─────────────────────────────────────────────────────────────────

/// Fire-and-forget Journey analytics from widgets that are not Consumers.
/// A no-op until the user consents (ADR-197).
void _logJourney(
  BuildContext context,
  Future<void> Function(JourneyAnalytics a) log,
) {
  final container = ProviderScope.containerOf(context, listen: false);
  unawaited(log(container.read(journeyAnalyticsProvider)));
}

// ── Screen ────────────────────────────────────────────────────────────────────

class TravelTimelineScreen extends ConsumerStatefulWidget {
  const TravelTimelineScreen({
    super.key,
    this.onNavigateToScan,
    this.onNavigateToStats,
  });

  /// Opens the existing scan entry (phase 1 empty state, M326).
  final VoidCallback? onNavigateToScan;

  /// Switches to the Stats tab ("See all badges" in the goal sheet, M326).
  final VoidCallback? onNavigateToStats;

  @override
  ConsumerState<TravelTimelineScreen> createState() =>
      _TravelTimelineScreenState();
}

class _TravelTimelineScreenState extends ConsumerState<TravelTimelineScreen> {
  String? _activeContinent;
  bool _firstVisitOnly = false;
  late final ScrollController _scrollCtrl;

  // M328 (phase 1): collapsing header and back-to-now pill.
  bool _collapsed = false;
  bool _showNow = false;
  double _nowThreshold = double.infinity;

  // M329 (phase 1): new finds that have scrolled into view this visit. They
  // sparkle once, get one beat, and are marked seen when the tab is left.
  final Set<String> _inView = {};
  Set<String> _newIds = const {};
  List<JourneyItem> _layoutItems = const [];
  List<Offset> _layoutPositions = const [];
  double _viewportHeight = 0;
  bool _wasActive = true;
  late final JourneySeenStore _seenStore;

  // M332 (phase 2): the post-scan reveal. Ids in [_revealHidden] are not
  // drawn until their beat drops them in.
  bool _revealing = false;
  Set<String> _revealHidden = const {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active = TickerMode.valuesOf(context).enabled;
    if (_wasActive && !active) _markViewed();
    if (!_wasActive && active) _scheduleNewCheck();
    _wasActive = active;
  }

  /// Tab exit: everything new the user has seen stops being new (M329).
  void _markViewed() {
    if (_inView.isEmpty) return;
    final ids = {..._inView};
    _inView.clear();
    unawaited(
      _seenStore.markViewed(ids).then((_) {
        if (mounted) ref.invalidate(journeySeenIdsProvider);
      }),
    );
  }

  void _scheduleNewCheck() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _checkNewInView();
    });
  }

  static Iterable<String> _idsOf(JourneyItem item) => journeyItemIds(item);

  /// Adds new finds now on screen to [_inView]; one beat per batch.
  void _checkNewInView() {
    if (!ref.read(journeyFlagsProvider).phase1) return;
    // The reveal plays its own beats.
    if (_revealing) return;
    if (_newIds.isEmpty || !TickerMode.valuesOf(context).enabled) return;
    final offset = _scrollCtrl.hasClients ? _scrollCtrl.offset : 0.0;
    final top = offset - _kNodeRadius;
    final bottom = offset + _viewportHeight + _kNodeRadius;
    final added = <String>{};
    for (
      var i = 0;
      i < _layoutItems.length && i < _layoutPositions.length;
      i++
    ) {
      final dy = _layoutPositions[i].dy;
      if (dy < top || dy > bottom) continue;
      for (final id in _idsOf(_layoutItems[i])) {
        if (_newIds.contains(id) && !_inView.contains(id)) added.add(id);
      }
    }
    if (added.isEmpty) return;
    ref.read(journeyFeedbackProvider).newFindBeat();
    setState(() => _inView.addAll(added));
  }

  @override
  void initState() {
    super.initState();
    _scrollCtrl = ScrollController()..addListener(_onScroll);
    // Read now: dispose() may need it after ref is gone.
    _seenStore = ref.read(journeySeenStoreProvider);
    unawaited(ref.read(journeyAnalyticsProvider).journeyOpen());
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    if (!ref.read(journeyFlagsProvider).phase1) return;
    _checkNewInView();
    final offset = _scrollCtrl.offset;
    var collapsed = _collapsed;
    if (!collapsed && offset > kJourneyCollapseAt) collapsed = true;
    if (collapsed && offset < kJourneyExpandAt) collapsed = false;
    final showNow = offset > _nowThreshold;
    if (collapsed != _collapsed || showNow != _showNow) {
      setState(() {
        _collapsed = collapsed;
        _showNow = showNow;
      });
    }
  }

  void _backToNow() {
    ref.read(journeyFeedbackProvider).nodeTap();
    if (!_scrollCtrl.hasClients) return;
    if (MediaQuery.of(context).disableAnimations) {
      _scrollCtrl.jumpTo(0);
    } else {
      _scrollCtrl.animateTo(
        0,
        duration: JourneyTokens.backToNow,
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    if (_inView.isNotEmpty) unawaited(_seenStore.markViewed({..._inView}));
    _scrollCtrl.dispose();
    super.dispose();
  }

  // ── M332 post-scan reveal ─────────────────────────────────────────────────

  void _maybeStartReveal(JourneyRevealRequest? request) {
    if (request == null || _revealing) return;
    final flags = ref.read(journeyFlagsProvider);
    if (!flags.phase1 || !flags.phase2) {
      // Not ours to play: clear it after this build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(journeyRevealProvider.notifier).state = null;
      });
      return;
    }
    if (!TickerMode.valuesOf(context).enabled) return;
    _revealing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_runReveal(request));
    });
  }

  /// Drops the scan's new nodes in one by one (a stamp beat each), then plays
  /// the queued moments over the path through [CelebrationQueue].
  Future<void> _runReveal(JourneyRevealRequest request) async {
    ref.read(journeyRevealProvider.notifier).state = null;
    final queue = ref.read(celebrationQueueProvider);
    final sequence = queue.drain(offerCommerce: request.offerCommerce);
    try {
      // The scan has just saved: wait briefly for the new trips to load.
      var model = ref.read(journeyModelProvider).valueOrNull;
      for (var i = 0; i < 20; i++) {
        final ready =
            model != null &&
            model.items.any(
              (it) => journeyItemIds(it).any(request.ids.contains),
            );
        if (ready) break;
        await Future<void>.delayed(const Duration(milliseconds: 100));
        if (!mounted) return;
        model = ref.read(journeyModelProvider).valueOrNull;
      }
      if (!mounted) return;
      setState(() {
        _activeContinent = null;
        _firstVisitOnly = false;
        _revealHidden = sequence.beats.isEmpty ? const {} : {...request.ids};
      });
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      await _scrollToNewest(request.ids);
      if (!mounted) return;
      await queue.play(sequence, _JourneyRevealPresenter(this, request));
    } finally {
      if (mounted) {
        setState(() {
          _revealHidden = const {};
          _revealing = false;
        });
        _scheduleNewCheck();
      } else {
        _revealing = false;
      }
    }
  }

  Future<void> _scrollToNewest(Set<String> ids) async {
    if (!_scrollCtrl.hasClients) return;
    var target = 0.0;
    for (
      var i = 0;
      i < _layoutItems.length && i < _layoutPositions.length;
      i++
    ) {
      if (_idsOf(_layoutItems[i]).any(ids.contains)) {
        target = _layoutPositions[i].dy - _viewportHeight * 0.35;
        break;
      }
    }
    target = target.clamp(0.0, _scrollCtrl.position.maxScrollExtent);
    if (MediaQuery.of(context).disableAnimations) {
      _scrollCtrl.jumpTo(target);
    } else {
      await _scrollCtrl.animateTo(
        target,
        duration: JourneyTokens.backToNow,
        curve: Curves.easeOutCubic,
      );
    }
  }

  /// One stamp beat per drop group (M329 beat, honouring Full / Calm / Off).
  Future<void> _dropIn(
    List<CelebrationBeat> beats,
    JourneyRevealRequest r,
  ) async {
    final groups = revealDropGroups(
      request: r,
      beats: beats,
      items: _layoutItems,
    );
    final reduce = MediaQuery.of(context).disableAnimations;
    final step =
        reduce
            ? const Duration(milliseconds: 300)
            : JourneyTokens.nodeDropIn + const Duration(milliseconds: 250);
    for (final g in groups) {
      if (!mounted) return;
      setState(() {
        _revealHidden = {..._revealHidden}..removeAll(g);
        _inView.addAll(g.where(_newIds.contains));
      });
      ref.read(journeyFeedbackProvider).newFindBeat();
      await Future<void>.delayed(step);
    }
    if (mounted) setState(() => _revealHidden = const {});
  }

  /// Year-band chip (M334): scrolls to that year's first badge or record.
  void _scrollToSection(int year, JourneyChipKind kind) {
    ref.read(journeyFeedbackProvider).nodeTap();
    if (kind == JourneyChipKind.season) {
      // M340: the season chips open the seasonal-goal sheet.
      unawaited(showSeasonGoalSheet(context));
      return;
    }
    if (!_scrollCtrl.hasClients) return;
    final headerIdx = _layoutItems.indexWhere(
      (it) => it is JourneySectionHeader && it.year == year,
    );
    if (headerIdx < 0) return;
    // Newest first: the section is the items above its header.
    for (var i = headerIdx - 1; i >= 0; i--) {
      final it = _layoutItems[i];
      if (it is JourneySectionHeader) break;
      final match = switch (kind) {
        JourneyChipKind.badges =>
          it is JourneyMilestone || it is JourneyCluster,
        JourneyChipKind.records => it is JourneyRecord,
        JourneyChipKind.season => false,
      };
      if (!match || i >= _layoutPositions.length) continue;
      final target = (_layoutPositions[i].dy - _viewportHeight * 0.4).clamp(
        0.0,
        _scrollCtrl.position.maxScrollExtent,
      );
      _scrollCtrl.animateTo(
        target,
        duration:
            MediaQuery.of(context).disableAnimations
                ? const Duration(milliseconds: 1)
                : JourneyTokens.backToNow,
        curve: Curves.easeOutCubic,
      );
      return;
    }
  }

  void _openGoal(JourneyNext next) {
    final goal = next.goal;
    if (goal == null) return;
    ref.read(journeyFeedbackProvider).nodeTap();
    unawaited(ref.read(journeyAnalyticsProvider).journeyNextTap(goal.id));
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      builder:
          (_) => JourneyGoalSheet(
            goal: goal,
            alternatives: next.alternatives,
            onSeeAllBadges: widget.onNavigateToStats,
          ),
    );
  }

  void _openAchievement(Achievement a) {
    ref.read(journeyFeedbackProvider).achievementTap();
    unawaited(ref.read(journeyAnalyticsProvider).journeyNodeTap('milestone'));
    // M363: with ux_v3_progress the Badges screen owns badge details.
    if (ref.read(uxV3FlagsProvider).progress) {
      unawaited(openBadges(context, focusId: a.id));
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AchievementDetailSheet(achievement: a),
    );
  }

  void _openCluster(JourneyCluster cluster) {
    ref.read(journeyFeedbackProvider).achievementTap();
    unawaited(ref.read(journeyAnalyticsProvider).journeyNodeTap('cluster'));
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder:
          (sheetContext) => JourneyClusterSheet(
            cluster: cluster,
            onOpen: (a) {
              Navigator.of(sheetContext).pop();
              _openAchievement(a);
            },
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final modelAsync = ref.watch(journeyModelProvider);
    final phase1 = ref.watch(journeyFlagsProvider).phase1;
    final phase2 = phase1 && ref.watch(journeyFlagsProvider).phase2;
    final mode = ref.watch(celebrationModeProvider);
    // M334 / M340: "4 of the last 5 years" on the newest year band, a ●/○
    // season chip on every band, the seasonal goal's arc and year-end card.
    // All hidden with Settings → Travel seasons off.
    String? seasonChip;
    var seasonsByYear = const <int, SeasonYear>{};
    SeasonGoalProgress? goalProgress;
    var showGoalArc = false;
    if (phase2 && !(ref.watch(seasonsHiddenProvider).valueOrNull ?? true)) {
      final seasons = ref.watch(travelSeasonsProvider).valueOrNull;
      if (seasons != null && !seasons.isEmpty) {
        seasonChip = SeasonsCopy.lastYears(seasons.lastYears);
        seasonsByYear = {for (final y in seasons.years) y.year: y};
      }
      goalProgress = ref.watch(seasonGoalProgressProvider).valueOrNull;
      showGoalArc = ref.watch(seasonGoalArcProvider).valueOrNull ?? true;
    }
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    _maybeStartReveal(ref.watch(journeyRevealProvider));

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: AppBar(
        title: const Text('Journey'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: modelAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not load trips: $e')),
        data: (model) {
          if (model.isEmpty) {
            if (phase1) {
              return JourneyEmptyNext(onScan: widget.onNavigateToScan);
            }
            return const _EmptyTimeline();
          }
          final stats = model.stats;
          final trips = model.trips;
          final filteredItems = filterJourneyItems(
            model.items,
            activeContinent: _activeContinent,
            firstVisitOnly: _firstVisitOnly,
          );
          return Column(
            children: [
              _TimelineStatsHeader(
                stats: stats,
                trips: trips,
                phase1: phase1,
                collapsed: phase1 && _collapsed,
                xp: model.xp,
                ladder: ref.watch(uxV3FlagsProvider).progress,
              ),
              const Divider(height: 1, thickness: 1),
              // M339: "Your 2026 in travel" from 1 Dec to 31 Jan (phase 3).
              const YearInTravelEntryCard(),
              if (goalProgress != null && goalProgress.isYearOver)
                JourneySeasonResultCard(progress: goalProgress),
              _FilterBar(
                activeContinent: _activeContinent,
                firstVisitOnly: _firstVisitOnly,
                onContinentChanged: (c) => setState(() => _activeContinent = c),
                onFirstVisitOnlyChanged:
                    (v) => setState(() => _firstVisitOnly = v),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth;
                    final headerIndices = {
                      for (int i = 0; i < filteredItems.length; i++)
                        if (filteredItems[i] is JourneySectionHeader) i,
                    };
                    final positions = computeTimelinePositions(
                      count: filteredItems.length,
                      width: width,
                      topPadding: _topPadding(phase2),
                      nodeSpacing: _kNodeSpacing,
                      headerIndices: headerIndices,
                    );
                    if (phase1) {
                      _newIds = model.newIds;
                      _layoutItems = filteredItems;
                      _layoutPositions = positions;
                      _viewportHeight = constraints.maxHeight;
                      if (_newIds.difference(_inView).isNotEmpty) {
                        _scheduleNewCheck();
                      }
                      _nowThreshold = journeyBackToNowThreshold(
                        items: filteredItems,
                        positions: positions,
                        topPadding: _topPadding(phase2),
                        fallback: constraints.maxHeight * 2,
                      );
                    }
                    final yearOffsets = <int, double>{};
                    for (int i = 0; i < filteredItems.length; i++) {
                      final item = filteredItems[i];
                      if (item is JourneySectionHeader) {
                        yearOffsets[item.year] =
                            positions[i].dy - _topPadding(phase2);
                      }
                    }
                    return Stack(
                      children: [
                        _TimelineBody(
                          items: filteredItems,
                          scrollController: _scrollCtrl,
                          onNextTap: _openGoal,
                          phase1: phase1,
                          onMilestoneTap: _openAchievement,
                          onClusterTap: _openCluster,
                          // M329: draw in only when something changed since
                          // the last view; never with Reduce Motion.
                          animateEntry:
                              model.newIds.isNotEmpty && !reduceMotion,
                          sparkleIds:
                              mode.sparkles && !reduceMotion
                                  ? _inView
                                  : const {},
                          hiddenIds: _revealHidden,
                          phase2: phase2,
                          seasonChip: seasonChip,
                          seasonsByYear: seasonsByYear,
                          seasonArc:
                              showGoalArc &&
                                      goalProgress != null &&
                                      !goalProgress.isYearOver
                                  ? goalProgress
                                  : null,
                          onChipTap: _scrollToSection,
                        ),
                        // M334 retires the year jump index for year bands.
                        if (!phase2 && yearOffsets.length >= 3)
                          Positioned(
                            right: 4,
                            top: 0,
                            bottom: 0,
                            child: _YearJumpIndex(
                              yearOffsets: yearOffsets,
                              scrollController: _scrollCtrl,
                              fontSize: phase1 ? 11 : 9,
                            ),
                          ),
                        if (phase1)
                          Positioned(
                            right: 16,
                            bottom: 16,
                            child: JourneyBackToNowPill(
                              visible: _showNow,
                              onTap: _backToNow,
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ── Stats header ──────────────────────────────────────────────────────────────

const _kAllContinents = [
  'Europe',
  'Asia',
  'North America',
  'South America',
  'Africa',
  'Oceania',
];

class _TimelineStatsHeader extends StatefulWidget {
  const _TimelineStatsHeader({
    required this.stats,
    required this.trips,
    this.phase1 = false,
    this.collapsed = false,
    this.xp = JourneyXp.zero,
    this.ladder = false,
  });

  /// M362: level pill colour from LevelTable (`ux_v3_progress`).
  final bool ladder;

  final JourneyStats stats;
  final List<TripRecord> trips;

  /// Phase 1: 12 pt chips, collapses to [JourneyCollapsedBar] (M328).
  final bool phase1;
  final bool collapsed;
  final JourneyXp xp;

  @override
  State<_TimelineStatsHeader> createState() => _TimelineStatsHeaderState();
}

class _TimelineStatsHeaderState extends State<_TimelineStatsHeader> {
  bool _isSharing = false;

  Future<void> _share() async {
    if (_isSharing) return;
    setState(() => _isSharing = true);
    _logJourney(context, (a) => a.journeyShare());
    try {
      await JourneyShareExporter.export(
        context: context,
        countryCount: widget.stats.countryCount,
        continentCount: widget.stats.visitedContinents.length,
        sinceYear: widget.stats.sinceYear,
        trips: widget.trips,
      );
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.phase1) return _buildExpanded(context);
    final reduce = MediaQuery.of(context).disableAnimations;
    return AnimatedSize(
      duration: reduce ? Duration.zero : const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child:
          widget.collapsed
              ? JourneyCollapsedBar(
                xp: widget.xp,
                ladder: widget.ladder,
                onLevelsTap: () {
                  ProviderScope.containerOf(
                    context,
                    listen: false,
                  ).read(journeyFeedbackProvider).nodeTap();
                  showXpProgressionSheet(context, journeyXpState(widget.xp));
                },
                onShare: _isSharing ? null : _share,
              )
              : _buildExpanded(context),
    );
  }

  Widget _buildExpanded(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    final chipFont = widget.phase1 ? JourneyTokens.minLabel : null;

    final chips = [
      _StatChip(
        label: '${widget.stats.countryCount} countries',
        icon: '🌍',
        fontSize: chipFont,
      ),
      _StatChip(
        label: '${widget.stats.visitedContinents.length} continents',
        icon: '🗺️',
        fontSize: chipFont,
      ),
      _StatChip(
        label: 'Since ${widget.stats.sinceYear}',
        icon: '📅',
        fontSize: chipFont,
      ),
    ];
    // Phase 1: a Wrap, so 12 pt chips and large Dynamic Type never clip
    // (M328). In landscape the row is wide enough to stay on one line.
    final Widget chipsRow =
        widget.phase1
            ? Wrap(
              alignment: WrapAlignment.spaceEvenly,
              spacing: 8,
              runSpacing: 6,
              children: chips,
            )
            : Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: chips,
            );

    final shareButton = OutlinedButton.icon(
      onPressed: _isSharing ? null : _share,
      icon:
          _isSharing
              ? SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: cs.primary,
                ),
              )
              : const Icon(Icons.share_outlined, size: 16),
      label: Text(_isSharing ? 'Sharing…' : 'Share your journey'),
      style: OutlinedButton.styleFrom(
        foregroundColor: cs.primary,
        side: BorderSide(color: cs.primary.withValues(alpha: 0.5)),
        padding: const EdgeInsets.symmetric(vertical: 10),
        textStyle: Theme.of(
          context,
        ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
    );

    if (isLandscape) {
      // Compact landscape layout: chips + share button side by side, no dot strip.
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Row(
          children: [
            Expanded(child: chipsRow),
            const SizedBox(width: 12),
            shareButton,
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          chipsRow,
          const SizedBox(height: 10),
          // Continent dot strip
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final continent in _kAllContinents) ...[
                _ContinentDot(
                  continent: continent,
                  visited: widget.stats.visitedContinents.contains(continent),
                ),
                if (continent != _kAllContinents.last) const SizedBox(width: 8),
              ],
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, child: shareButton),
        ],
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({required this.label, required this.icon, this.fontSize});

  final String label;
  final String icon;
  final double? fontSize;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(icon, style: const TextStyle(fontSize: 13)),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: cs.onSurface,
              fontWeight: FontWeight.w600,
              fontSize: fontSize,
            ),
          ),
        ],
      ),
    );
  }
}

class _ContinentDot extends StatelessWidget {
  const _ContinentDot({required this.continent, required this.visited});

  final String continent;
  final bool visited;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final emoji = kContinentEmoji[continent] ?? '🌐';
    return Tooltip(
      message: continent,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: visited ? 28 : 18,
        height: visited ? 28 : 18,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: visited ? cs.primaryContainer : cs.surfaceContainerHighest,
          border: Border.all(
            color: visited ? cs.primary : cs.outline.withValues(alpha: 0.3),
            width: visited ? 2 : 1,
          ),
        ),
        alignment: Alignment.center,
        child: Text(emoji, style: TextStyle(fontSize: visited ? 14 : 10)),
      ),
    );
  }
}

// ── Filter bar ────────────────────────────────────────────────────────────────

const _kContinentLabels = ['Europe', 'Asia', 'Americas', 'Africa', 'Oceania'];

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.activeContinent,
    required this.firstVisitOnly,
    required this.onContinentChanged,
    required this.onFirstVisitOnlyChanged,
  });

  final String? activeContinent;
  final bool firstVisitOnly;
  final ValueChanged<String?> onContinentChanged;
  final ValueChanged<bool> onFirstVisitOnlyChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        children: [
          _buildContinentChip(context, cs, null),
          for (final label in _kContinentLabels) ...[
            const SizedBox(width: 6),
            _buildContinentChip(context, cs, label),
          ],
          const SizedBox(width: 6),
          FilterChip(
            label: const Text('★ First visits'),
            selected: firstVisitOnly,
            onSelected: onFirstVisitOnlyChanged,
            selectedColor: cs.primaryContainer,
            labelStyle: TextStyle(
              color: firstVisitOnly ? cs.onPrimaryContainer : cs.onSurface,
              fontSize: 12,
            ),
            backgroundColor: cs.surfaceContainerHighest,
            side: BorderSide.none,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }

  Widget _buildContinentChip(
    BuildContext context,
    ColorScheme cs,
    String? label,
  ) {
    final isActive = activeContinent == label;
    return FilterChip(
      label: Text(label ?? 'All'),
      selected: isActive,
      onSelected: (_) => onContinentChanged(isActive ? null : label),
      selectedColor: cs.primaryContainer,
      labelStyle: TextStyle(
        color: isActive ? cs.onPrimaryContainer : cs.onSurface,
        fontSize: 12,
      ),
      backgroundColor: cs.surfaceContainerHighest,
      side: BorderSide.none,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      visualDensity: VisualDensity.compact,
    );
  }
}

// ── Year jump index ───────────────────────────────────────────────────────────

class _YearJumpIndex extends StatelessWidget {
  const _YearJumpIndex({
    required this.yearOffsets,
    required this.scrollController,
    this.fontSize = 9,
  });

  final Map<int, double> yearOffsets;
  final ScrollController scrollController;

  /// 11 pt in phase 1 until the year section headers replace the index
  /// (M334).
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final sortedYears = yearOffsets.keys.toList()..sort();
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final year in sortedYears)
          GestureDetector(
            onTap:
                () => scrollController.animateTo(
                  yearOffsets[year]!,
                  duration: const Duration(milliseconds: 400),
                  curve: Curves.easeInOut,
                ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                year.toString(),
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurface.withValues(alpha: 0.5),
                  fontSize: fontSize,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// ── Timeline body ─────────────────────────────────────────────────────────────

class _TimelineBody extends StatefulWidget {
  const _TimelineBody({
    required this.items,
    required this.scrollController,
    required this.onNextTap,
    required this.phase1,
    required this.onMilestoneTap,
    required this.onClusterTap,
    this.animateEntry = false,
    this.sparkleIds = const {},
    this.hiddenIds = const {},
    this.phase2 = false,
    this.seasonChip,
    this.seasonsByYear = const {},
    this.seasonArc,
    this.onChipTap,
  });

  final List<JourneyItem> items;

  /// Phase 2 (M334): year bands and trip units.
  final bool phase2;
  final String? seasonChip;

  /// M340: each band's season, and the goal arc on the next node.
  final Map<int, SeasonYear> seasonsByYear;
  final SeasonGoalProgress? seasonArc;
  final void Function(int year, JourneyChipKind kind)? onChipTap;
  final ScrollController scrollController;
  final ValueChanged<JourneyNext> onNextTap;
  final bool phase1;
  final ValueChanged<Achievement> onMilestoneTap;
  final ValueChanged<JourneyCluster> onClusterTap;

  /// Phase 1: play the draw-in (content changed since the last view).
  final bool animateEntry;

  /// Phase 1: new-find ids that should sparkle (once each).
  final Set<String> sparkleIds;

  /// Phase 2 reveal (M332): nodes not yet dropped in.
  final Set<String> hiddenIds;

  @override
  State<_TimelineBody> createState() => _TimelineBodyState();
}

class _TimelineBodyState extends State<_TimelineBody>
    with TickerProviderStateMixin {
  // Legacy (phase 1 off): only animate on the very first build per session.
  static bool _hasAnimated = false;

  // Phase 1 (M329): at most this many nodes stagger; the rest land together.
  static const _kMaxStaggered = 20;

  late final AnimationController _pathCtrl;
  late final AnimationController _staggerCtrl;
  late final Animation<double> _pathAnim;
  bool _played = false;

  int get _staggerSteps =>
      (widget.items.length - 1).clamp(0, _kMaxStaggered - 1);

  @override
  void initState() {
    super.initState();
    final phase1 = widget.phase1;
    final staggerMs =
        phase1
            ? JourneyTokens.nodeDropIn.inMilliseconds +
                JourneyTokens.nodeStagger.inMilliseconds * _staggerSteps
            : (widget.items.length * 40).clamp(1, 800);

    _pathCtrl = AnimationController(
      vsync: this,
      duration:
          phase1
              ? JourneyTokens.pathDrawIn
              : const Duration(milliseconds: 1200),
    );
    _staggerCtrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: staggerMs),
    );
    _pathAnim = CurvedAnimation(
      parent: _pathCtrl,
      curve: phase1 ? Curves.easeOut : Curves.easeInOut,
    );

    if (phase1) {
      _pathCtrl.value = 1.0;
      _staggerCtrl.value = 1.0;
      _maybePlay();
    } else if (!_hasAnimated) {
      _pathCtrl.forward();
      _staggerCtrl.forward();
      _hasAnimated = true;
    } else {
      _pathCtrl.value = 1.0;
      _staggerCtrl.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(_TimelineBody old) {
    super.didUpdateWidget(old);
    if (widget.phase1) _maybePlay();
  }

  /// Phase 1: play the draw-in once, only when content changed.
  void _maybePlay() {
    if (_played || !widget.animateEntry) return;
    _played = true;
    _pathCtrl.forward(from: 0);
    _staggerCtrl.forward(from: 0);
  }

  /// Phase 1 node entry progress for item [i] (350 ms each, 60 ms apart).
  double _phase1NodeProgress(int i) {
    final total = _staggerCtrl.duration!.inMilliseconds.toDouble();
    final start =
        (i.clamp(0, _staggerSteps) * JourneyTokens.nodeStagger.inMilliseconds) /
        total;
    final end = (start + JourneyTokens.nodeDropIn.inMilliseconds / total).clamp(
      0.0,
      1.0,
    );
    return Interval(start, end).transform(_staggerCtrl.value);
  }

  @override
  void dispose() {
    _pathCtrl.dispose();
    _staggerCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_pathAnim, _staggerCtrl]),
      builder: (context, _) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final headerIndices = {
              for (int i = 0; i < widget.items.length; i++)
                if (widget.items[i] is JourneySectionHeader) i,
            };
            final positions = computeTimelinePositions(
              count: widget.items.length,
              width: width,
              topPadding: _topPadding(widget.phase2),
              nodeSpacing: _kNodeSpacing,
              headerIndices: headerIndices,
            );
            final totalHeight = timelineHeight(
              count: widget.items.length,
              topPadding: _topPadding(widget.phase2),
              nodeSpacing: _kNodeSpacing,
              bottomPadding: _kBottomPadding,
            );

            final cs = Theme.of(context).colorScheme;
            final pathShadow = cs.primary.withValues(alpha: 0.12);
            final firstHeader = widget.items.indexWhere(
              (it) => it is JourneySectionHeader,
            );
            final staggerMs =
                (widget.items.length * 40).clamp(1, 800).toDouble();

            return SingleChildScrollView(
              controller: widget.scrollController,
              child: SizedBox(
                width: width,
                height: totalHeight,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Snake path (draws on via pathProgress)
                    Positioned.fill(
                      child: CustomPaint(
                        painter: TimelinePainter(
                          positions: positions,
                          nodeRadius: _kNodeRadius,
                          pathColor: cs.primary,
                          pathShadowColor: pathShadow,
                          pathProgress: _pathAnim.value,
                        ),
                      ),
                    ),
                    // Nodes with staggered entry
                    for (int i = 0; i < widget.items.length; i++) ...[
                      () {
                        if (widget.phase1) {
                          return _PositionedNode(
                            item: widget.items[i],
                            center: positions[i],
                            width: width,
                            nodeProgress: _phase1NodeProgress(i),
                            springy: true,
                            onNextTap: widget.onNextTap,
                            phase1: true,
                            onMilestoneTap: widget.onMilestoneTap,
                            onClusterTap: widget.onClusterTap,
                            sparkleIds: widget.sparkleIds,
                            hiddenIds: widget.hiddenIds,
                            phase2: widget.phase2,
                            seasonChip:
                                i == firstHeader ? widget.seasonChip : null,
                            seasonYear: switch (widget.items[i]) {
                              JourneySectionHeader(:final year) =>
                                widget.seasonsByYear[year],
                              _ => null,
                            },
                            onChipTap: widget.onChipTap,
                          );
                        }
                        final delayFraction = (i * 40.0 / staggerMs).clamp(
                          0.0,
                          1.0,
                        );
                        final endFraction = (delayFraction + 0.3).clamp(
                          0.0,
                          1.0,
                        );
                        final nodeProgress = Interval(
                          delayFraction,
                          endFraction,
                          curve: Curves.easeOut,
                        ).transform(_staggerCtrl.value);
                        return _PositionedNode(
                          item: widget.items[i],
                          center: positions[i],
                          width: width,
                          nodeProgress: nodeProgress,
                          onNextTap: widget.onNextTap,
                          phase1: widget.phase1,
                          onMilestoneTap: widget.onMilestoneTap,
                          onClusterTap: widget.onClusterTap,
                        );
                      }(),
                    ],
                    // M336: side quests beside the next node.
                    if (widget.phase2 &&
                        widget.items.isNotEmpty &&
                        widget.items.first is JourneyNext)
                      JourneySideQuests(
                        center: positions.first,
                        canvasWidth: width,
                      ),
                    // M340: the seasonal goal's arc around the next node.
                    if (widget.seasonArc != null &&
                        widget.items.isNotEmpty &&
                        widget.items.first is JourneyNext)
                      JourneySeasonArc(
                        center: positions.first,
                        progress: widget.seasonArc!,
                      ),
                    // M337: the Quokka guide beside the next node.
                    if (widget.phase2 &&
                        widget.items.isNotEmpty &&
                        widget.items.first is JourneyNext)
                      JourneyQuokkaGuide(
                        center: positions.first,
                        canvasWidth: width,
                        goal: (widget.items.first as JourneyNext).goal,
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

// ── Positioned node ───────────────────────────────────────────────────────────

class _PositionedNode extends StatelessWidget {
  const _PositionedNode({
    required this.item,
    required this.center,
    required this.width,
    required this.onNextTap,
    required this.phase1,
    required this.onMilestoneTap,
    required this.onClusterTap,
    this.nodeProgress = 1.0,
    this.springy = false,
    this.sparkleIds = const {},
    this.hiddenIds = const {},
    this.phase2 = false,
    this.seasonChip,
    this.seasonYear,
    this.onChipTap,
  });

  final JourneyItem item;

  /// Phase 2 (M334): year bands and trip units.
  final bool phase2;
  final String? seasonChip;

  /// M340: this band's season (●/○ chip).
  final SeasonYear? seasonYear;
  final void Function(int year, JourneyChipKind kind)? onChipTap;
  final Offset center;
  final double width;
  final double nodeProgress;

  /// Phase 1: spring-like drop-in (easeOutBack) instead of easeOut.
  final bool springy;

  /// Phase 1: new-find ids that sparkle once (M329).
  final Set<String> sparkleIds;

  /// Phase 2 reveal: ids not yet dropped in (M332).
  final Set<String> hiddenIds;
  final ValueChanged<JourneyNext> onNextTap;
  final bool phase1;
  final ValueChanged<Achievement> onMilestoneTap;
  final ValueChanged<JourneyCluster> onClusterTap;

  @override
  Widget build(BuildContext context) {
    final it = item;
    final child = switch (it) {
      JourneyMilestone() when phase1 => JourneyMilestoneNode(
        milestone: it,
        center: center,
        canvasWidth: width,
        onTap: () => onMilestoneTap(it.achievement),
      ),
      JourneySectionHeader() when phase2 => JourneyYearBand(
        header: it,
        center: center,
        seasonChip: seasonChip,
        seasonMarker: seasonMarkerLabel(seasonYear),
        seasonMarkerSemantics:
            seasonYear == null ? null : seasonMarkerSemantics(seasonYear!),
        onChipTap: onChipTap,
      ),
      JourneyTripUnit() => JourneyTripUnitNode(
        unit: it,
        center: center,
        canvasWidth: width,
        onTripTap: (t) => showJourneyTripSheet(context, t),
      ),
      JourneyCluster() => JourneyClusterNode(
        cluster: it,
        center: center,
        canvasWidth: width,
        onTap: () => onClusterTap(it),
      ),
      JourneyTrip(:final trip, :final isFirstVisit, :final isNew) => _TripNode(
        trip: trip,
        isFirstVisit: isFirstVisit,
        center: center,
        canvasWidth: width,
        minLabel: phase1 ? JourneyTokens.minLabel : null,
        isNew: phase1 && isNew,
        phase1: phase1,
      ),
      JourneyMilestone(:final achievement) => _AchievementNode(
        achievement: achievement,
        center: center,
        canvasWidth: width,
      ),
      JourneySectionHeader(
        :final year,
        :final countryCount,
        :final continentCount,
      ) =>
        _YearHeaderNode(
          year: year,
          countryCount: countryCount,
          continentCount: continentCount,
          center: center,
        ),
      JourneyNext(:final goal?) => JourneyNextNode(
        goal: goal,
        center: center,
        canvasWidth: width,
        onTap: () => onNextTap(it),
      ),
      JourneyRecord(:final record?, :final isNew) => JourneyRecordNode(
        record: record,
        center: center,
        canvasWidth: width,
        isNew: isNew,
        onTap: () => showJourneyRecordSheet(context, record),
      ),
      // Reserved forms: a next item without a goal, an id-only record.
      JourneyNext() || JourneyRecord() => const SizedBox.shrink(),
    };
    final ids = journeyItemIds(item);
    final withSparkle = JourneyRevealDrop(
      hidden: ids.isNotEmpty && ids.every(hiddenIds.contains),
      center: center,
      child: _withSparkle(child),
    );
    if (nodeProgress >= 1.0) return withSparkle;
    final scale =
        springy ? Curves.easeOutBack.transform(nodeProgress) : nodeProgress;
    return Opacity(
      opacity: nodeProgress.clamp(0.0, 1.0),
      child: Transform.scale(
        scale: 0.6 + 0.4 * scale,
        origin: center,
        child: withSparkle,
      ),
    );
  }

  Widget _withSparkle(Widget child) {
    final it = item;
    final ids = switch (it) {
      JourneyTrip(:final trip) => [trip.id],
      JourneyMilestone(:final achievement) => [achievement.id],
      JourneyCluster(:final milestones) => [
        for (final m in milestones) m.achievement.id,
      ],
      _ => const <String>[],
    };
    if (!ids.any(sparkleIds.contains)) return child;
    final r =
        it is JourneyTrip ? _kNodeRadiusFirst : JourneyTokens.milestoneRadius;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          left: center.dx - r * 2,
          top: center.dy - r * 2,
          child: JourneySparkle(radius: r, play: true),
        ),
      ],
    );
  }
}

// ── Trip node ─────────────────────────────────────────────────────────────────

/// Record details (M335), with the holder trips; a trip opens its sheet.
void showJourneyRecordSheet(BuildContext context, PersonalRecord record) {
  final container = ProviderScope.containerOf(context, listen: false);
  container.read(journeyFeedbackProvider).achievementTap();
  _logJourney(context, (a) => a.journeyNodeTap('record'));
  // M363: with ux_v3_progress the Badges screen owns record details.
  if (container.read(uxV3FlagsProvider).progress) {
    unawaited(openBadges(context, focusId: record.id));
    return;
  }
  final model = container.read(journeyModelProvider).valueOrNull;
  final byId = {for (final t in model?.trips ?? const <TripRecord>[]) t.id: t};
  final holders = [
    for (final id in record.tripIds)
      if (byId[id] != null) byId[id]!,
  ];
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder:
        (sheetContext) => JourneyRecordSheet(
          record: record,
          holderTrips: holders,
          onTripTap: (t) {
            Navigator.of(sheetContext).pop();
            showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              backgroundColor: Colors.transparent,
              builder: (_) => TripDetailSheet(trip: t, isFirstVisit: false),
            );
          },
        ),
  );
}

/// Opens a trip's sheet from a unit card (M334), like a trip node tap.
void showJourneyTripSheet(BuildContext context, JourneyTrip t) {
  ProviderScope.containerOf(
    context,
    listen: false,
  ).read(journeyFeedbackProvider).nodeTap();
  _logJourney(context, (a) => a.journeyNodeTap('trip_unit'));
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => TripDetailSheet(trip: t.trip, isFirstVisit: t.isFirstVisit),
  );
}

class _TripNode extends StatefulWidget {
  const _TripNode({
    required this.trip,
    required this.isFirstVisit,
    required this.center,
    required this.canvasWidth,
    this.minLabel,
    this.isNew = false,
    this.phase1 = false,
  });

  final TripRecord trip;
  final bool isFirstVisit;
  final Offset center;
  final double canvasWidth;

  /// Phase 1 new find: 3 px gold rim and a NEW chip (M329).
  final bool isNew;

  /// Phase 1: selection haptic on tap (Celebrations setting honoured).
  final bool phase1;

  /// Phase 1 minimum label size (12 pt); null keeps the old sizes.
  final double? minLabel;

  @override
  State<_TripNode> createState() => _TripNodeState();
}

class _TripNodeState extends State<_TripNode> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cc = widget.trip.countryCode.toUpperCase();
    final countryName = kCountryNames[cc] ?? cc;
    final scene = countrySceneIcon(cc);
    final date = _kMonthYear.format(widget.trip.startedOn);
    final isFirstVisit = widget.isFirstVisit;
    final center = widget.center;
    final canvasWidth = widget.canvasWidth;

    final radius = isFirstVisit ? _kNodeRadiusFirst : _kNodeRadiusRepeat;
    final flagW = isFirstVisit ? 40.0 : 30.0;
    final flagH = isFirstVisit ? 26.0 : 20.0;

    final isLeft = center.dx < canvasWidth * 0.5;
    final labelLeft = isLeft ? center.dx + radius + 10 : null;
    final labelRight = !isLeft ? canvasWidth - center.dx + radius + 10 : null;
    final labelWidth = (canvasWidth * 0.30).clamp(80.0, 130.0);

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: () {
        if (widget.phase1) {
          ProviderScope.containerOf(
            context,
            listen: false,
          ).read(journeyFeedbackProvider).nodeTap();
        }
        _logJourney(context, (a) => a.journeyNodeTap('trip'));
        showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder:
              (_) => TripDetailSheet(
                trip: widget.trip,
                isFirstVisit: isFirstVisit,
              ),
        );
      },
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // M329: 3 px gold rim for a new find.
          if (widget.isNew)
            Positioned(
              key: const ValueKey('journey_new_rim'),
              left: center.dx - radius - 4,
              top: center.dy - radius - 4,
              child: IgnorePointer(
                child: Container(
                  width: radius * 2 + 8,
                  height: radius * 2 + 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: JourneyTokens.gold, width: 3),
                    boxShadow: [
                      BoxShadow(
                        color: JourneyTokens.gold.withValues(alpha: 0.45),
                        blurRadius: 12,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          // 3-D node circle
          Positioned(
            left: center.dx - radius,
            top: center.dy - radius,
            child: _PremiumNodeCircle(
              radius: radius,
              isFirstVisit: isFirstVisit,
              isPressed: _pressed,
              child: SvgPicture.asset(
                'assets/flags/svg/${cc.toLowerCase()}.svg',
                width: flagW,
                height: flagH,
                fit: BoxFit.cover,
                placeholderBuilder:
                    (_) => Text(
                      flagEmoji(cc),
                      style: TextStyle(fontSize: isFirstVisit ? 22 : 16),
                    ),
              ),
            ),
          ),
          // Scene badge — bottom-left
          Positioned(
            left: center.dx - radius + 2,
            top: center.dy + radius - 18,
            child: _SceneBadge(scene: scene),
          ),
          // First-visit gold star — top-right
          if (isFirstVisit)
            Positioned(
              left: center.dx + radius - 14,
              top: center.dy - radius - 2,
              child: const _FirstVisitBadge(),
            ),
          // Label
          Positioned(
            left: labelLeft,
            right: labelRight,
            top: center.dy - (widget.isNew ? 44 : 24),
            width: labelWidth,
            child: Column(
              crossAxisAlignment:
                  isLeft ? CrossAxisAlignment.start : CrossAxisAlignment.end,
              children: [
                if (widget.isNew) ...[
                  const JourneyNewChip(),
                  const SizedBox(height: 4),
                ],
                Text(
                  countryName,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: cs.onSurface,
                    fontWeight:
                        isFirstVisit ? FontWeight.w700 : FontWeight.normal,
                    fontSize: widget.minLabel != null ? 13 : null,
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  date,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: cs.onSurface.withValues(alpha: 0.55),
                    fontSize: widget.minLabel ?? 10,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Achievement node ──────────────────────────────────────────────────────────

class _AchievementNode extends StatefulWidget {
  const _AchievementNode({
    required this.achievement,
    required this.center,
    required this.canvasWidth,
  });

  final Achievement achievement;
  final Offset center;
  final double canvasWidth;

  @override
  State<_AchievementNode> createState() => _AchievementNodeState();
}

class _AchievementNodeState extends State<_AchievementNode> {
  bool _pressed = false;

  static const _kEmojis = {
    1: '🌱',
    3: '⭐',
    5: '🎯',
    10: '🥈',
    15: '🥇',
    20: '🏆',
    25: '🌍',
    30: '🌎',
    40: '🌏',
    50: '💎',
    75: '👑',
    100: '🏅',
  };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final achievement = widget.achievement;
    final center = widget.center;
    final canvasWidth = widget.canvasWidth;
    final emoji = _kEmojis[achievement.progressTarget] ?? '🏆';
    final isLeft = center.dx < canvasWidth * 0.5;
    final labelLeft = isLeft ? center.dx + _kAchievementRadius + 10 : null;
    final labelRight =
        !isLeft ? canvasWidth - center.dx + _kAchievementRadius + 10 : null;
    final labelWidth = (canvasWidth * 0.30).clamp(80.0, 130.0);

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: () {
        _logJourney(context, (a) => a.journeyNodeTap('milestone'));
        showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (_) => AchievementDetailSheet(achievement: achievement),
        );
      },
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // 3-D achievement circle
          Positioned(
            left: center.dx - _kAchievementRadius,
            top: center.dy - _kAchievementRadius,
            child: _AchievementCircle(
              radius: _kAchievementRadius,
              isPressed: _pressed,
              child: Text(emoji, style: const TextStyle(fontSize: 28)),
            ),
          ),
          // Label
          Positioned(
            left: labelLeft,
            right: labelRight,
            top: center.dy - 24,
            width: labelWidth,
            child: Column(
              crossAxisAlignment:
                  isLeft ? CrossAxisAlignment.start : CrossAxisAlignment.end,
              children: [
                Text(
                  achievement.title,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: cs.secondary,
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '${achievement.progressTarget} countries',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: cs.onSurface.withValues(alpha: 0.55),
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── 3-D colour helper ─────────────────────────────────────────────────────────

// Darkens [c] by reducing HSL lightness. Used for the raised-button base layer.
Color _darken(Color c, [double amount = 0.22]) {
  final hsl = HSLColor.fromColor(c);
  return hsl.withLightness((hsl.lightness - amount).clamp(0.0, 1.0)).toColor();
}

// ── Premium node circle (trip) ────────────────────────────────────────────────

/// Duolingo-style raised 3-D button.
///
/// Layers (bottom to top):
///   1. Base circle — same hue, darkened, offset [_kDepth] px down → creates depth
///   2. Face circle — top-light gradient on top of the base → "raised surface"
///   3. Gloss arc   — white-to-transparent at top → simulates sphere highlight
///
/// When [isPressed], the face translates down into the base, mimicking a real
/// button press.
class _PremiumNodeCircle extends StatelessWidget {
  const _PremiumNodeCircle({
    required this.radius,
    required this.isFirstVisit,
    required this.isPressed,
    required this.child,
  });

  final double radius;
  final bool isFirstVisit;
  final bool isPressed;
  final Widget child;

  static const _kDepth = 5.0;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final d = radius * 2;

    // Face colours: top is lighter, bottom is the brand colour.
    final faceTop =
        isFirstVisit ? cs.primaryContainer : cs.surfaceContainerHighest;
    final faceBot = isFirstVisit ? cs.primary : cs.surfaceContainer;
    final base =
        isFirstVisit ? _darken(cs.primary) : _darken(cs.outlineVariant);

    // Pressed: face drops down flush with the base (no depth visible).
    final faceOffset = isPressed ? _kDepth : 0.0;

    return SizedBox(
      width: d,
      height: d + _kDepth,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // ── 1. Base ──────────────────────────────────────
          Positioned(
            left: 0,
            top: _kDepth,
            child: Container(
              width: d,
              height: d,
              decoration: BoxDecoration(shape: BoxShape.circle, color: base),
            ),
          ),
          // ── 2. Face ──────────────────────────────────────
          AnimatedPositioned(
            duration: const Duration(milliseconds: 80),
            curve: Curves.easeOut,
            left: 0,
            top: faceOffset,
            child: Container(
              width: d,
              height: d,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [faceTop, faceBot],
                ),
                border: Border.all(
                  color: base,
                  width: isFirstVisit ? 2.5 : 1.5,
                ),
              ),
              alignment: Alignment.center,
              child: child,
            ),
          ),
          // ── 3. Gloss arc ──────────────────────────────────
          AnimatedPositioned(
            duration: const Duration(milliseconds: 80),
            curve: Curves.easeOut,
            left: d * 0.18,
            top: d * 0.10 + faceOffset,
            child: IgnorePointer(
              child: Container(
                width: d * 0.64,
                height: d * 0.30,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(d),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x60FFFFFF), Color(0x00FFFFFF)],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Achievement circle ────────────────────────────────────────────────────────

class _AchievementCircle extends StatelessWidget {
  const _AchievementCircle({
    required this.radius,
    required this.isPressed,
    required this.child,
  });

  final double radius;
  final bool isPressed;
  final Widget child;

  static const _kDepth = 6.0;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final d = radius * 2;
    final base = _darken(cs.secondary, 0.30);
    final faceOffset = isPressed ? _kDepth : 0.0;

    return SizedBox(
      width: d,
      height: d + _kDepth,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // ── 1. Base + outer glow ─────────────────────────
          Positioned(
            left: 0,
            top: _kDepth,
            child: Container(
              width: d,
              height: d,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: base,
                boxShadow: [
                  BoxShadow(
                    color: cs.secondary.withValues(alpha: 0.45),
                    blurRadius: 18,
                    spreadRadius: 3,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
            ),
          ),
          // ── 2. Face ──────────────────────────────────────
          AnimatedPositioned(
            duration: const Duration(milliseconds: 80),
            curve: Curves.easeOut,
            left: 0,
            top: faceOffset,
            child: Container(
              width: d,
              height: d,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [cs.secondaryContainer, cs.secondary],
                ),
                border: Border.all(color: base, width: 3.0),
              ),
              alignment: Alignment.center,
              child: child,
            ),
          ),
          // ── 3. Gloss arc ──────────────────────────────────
          AnimatedPositioned(
            duration: const Duration(milliseconds: 80),
            curve: Curves.easeOut,
            left: d * 0.18,
            top: d * 0.10 + faceOffset,
            child: IgnorePointer(
              child: Container(
                width: d * 0.64,
                height: d * 0.30,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(d),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x55FFFFFF), Color(0x00FFFFFF)],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Scene badge ───────────────────────────────────────────────────────────────

class _SceneBadge extends StatelessWidget {
  const _SceneBadge({required this.scene});
  final String scene;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: cs.surface,
        border: Border.all(color: cs.outline.withValues(alpha: 0.4), width: 1),
      ),
      alignment: Alignment.center,
      child: Text(scene, style: const TextStyle(fontSize: 10)),
    );
  }
}

// ── First-visit badge ─────────────────────────────────────────────────────────

class _FirstVisitBadge extends StatelessWidget {
  const _FirstVisitBadge();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: cs.secondary,
        boxShadow: [
          BoxShadow(
            color: cs.secondary.withValues(alpha: 0.5),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: const Text('⭐', style: TextStyle(fontSize: 9)),
    );
  }
}

// ── Year header node ──────────────────────────────────────────────────────────

class _YearHeaderNode extends StatelessWidget {
  const _YearHeaderNode({
    required this.year,
    required this.countryCount,
    required this.continentCount,
    required this.center,
  });

  final int year;
  final int countryCount;
  final int continentCount;
  final Offset center;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final parts = <String>[
      '$year',
      '$countryCount ${countryCount == 1 ? 'country' : 'countries'}',
      if (continentCount > 1) '$continentCount continents',
    ];
    // A full-canvas Stack, like the trip and achievement nodes: _PositionedNode
    // wraps nodes in Opacity/Transform while they animate in, and a bare
    // Positioned there is a ParentDataWidget error.
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: center.dy - 22,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: cs.secondaryContainer.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: cs.secondary.withValues(alpha: 0.3),
                  width: 1,
                ),
              ),
              child: Text(
                parts.join('  ·  '),
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: cs.onSecondaryContainer,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ── Empty state ───────────────────────────────────────────────────────────────

class _EmptyTimeline extends StatelessWidget {
  const _EmptyTimeline();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('✈️', style: const TextStyle(fontSize: 56)),
          const SizedBox(height: 16),
          Text(
            'Your journey map starts here',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(color: cs.onSurface),
          ),
          const SizedBox(height: 8),
          Text(
            'Scan your photos to trace every\ncountry you\'ve visited.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: cs.onSurface.withValues(alpha: 0.6),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Reveal presenter ──────────────────────────────────────────────────────────

/// Plays a [CelebrationSequence] on Journey (M332): beats drop the new nodes
/// in, moments and the summary play full-screen over the path, and the tee
/// offer comes last behind its own gates.
class _JourneyRevealPresenter implements CelebrationPresenter {
  _JourneyRevealPresenter(this._state, this._request);

  final _TravelTimelineScreenState _state;
  final JourneyRevealRequest _request;

  BuildContext get _context => _state.context;

  @override
  Future<void> showBeats(List<CelebrationBeat> beats) async {
    if (!_state.mounted) return;
    await _state._dropIn(beats, _request);
  }

  @override
  Future<MomentOutcome> showMoment(
    CelebrationMoment moment, {
    bool still = false,
  }) async {
    if (!_state.mounted) return MomentOutcome.skipAll;
    // M337: the guide celebrates while the moment plays.
    final celebrating = _state.ref.read(quokkaCelebratingProvider.notifier);
    celebrating.state = true;
    try {
      return await showCelebrationMoment(
        _context,
        moment,
        still: still,
        onShare:
            () => showShareCardSheet(
              _context,
              newCodes: moment.codes.isEmpty ? _request.newCodes : moment.codes,
            ),
      );
    } finally {
      celebrating.state = false;
    }
  }

  @override
  Future<MomentOutcome> showSummary(List<CelebrationMoment> moments) async {
    if (!_state.mounted) return MomentOutcome.skipAll;
    return showCelebrationSummary(_context, moments);
  }

  @override
  Future<void> showCommerce() async {
    if (!_state.mounted) return;
    await CommerceEntry.maybeShowWearIt(
      _context,
      _request.newCodes,
      isFirstImport: _request.isFirstImport,
    );
  }
}
