import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../../core/continent_emoji.dart';
import '../../core/country_names.dart';
import '../../core/flag_colours.dart';
import '../../core/notification_service.dart';
import '../../core/ux_v3_flags.dart';
import '../../core/providers.dart';
import '../celebration/celebration_event.dart';
import '../celebration/celebration_moment_view.dart';
import '../celebration/celebration_queue.dart';
import '../celebration/rewards_seen_store.dart';
import '../celebration/scan_celebration_events.dart';
import '../journey/journey_flags.dart';
import '../journey/journey_reveal.dart';
import '../memory/memory_pulse_card.dart';
import '../map/country_visual_state.dart';
import '../map/country_celebration_carousel.dart';
import '../map/discovery_overlay.dart';
import '../map/rovy_bubble.dart';
import '../commerce_entry/commerce_entry.dart';
import '../merch/travel_story_data.dart';
import '../merch/travel_story_screen.dart';
import '../share_card/share_card_sheet.dart';
import '../shared/hero_image_view.dart';
import '../xp/xp_event.dart';
import 'achievement_notification.dart';
import 'achievement_unlock_sheet.dart';
import 'hero_providers.dart';
import 'level_up_sheet.dart';
import 'milestone_card_sheet.dart';
import 'scan_reveal_mini_map.dart';

/// Returns the Unicode flag emoji for a 2-letter ISO country code.
String _flagEmoji(String code) {
  const base = 0x1F1E6 - 0x41; // regional indicator A offset
  return String.fromCharCode(base + code.codeUnitAt(0)) +
      String.fromCharCode(base + code.codeUnitAt(1));
}

const _months = [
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

String _fmtDate(DateTime dt) => '${dt.day} ${_months[dt.month - 1]} ${dt.year}';

/// Shown after [ReviewScreen] save completes (ADR-054).
///
/// **State A** — new countries found: hero count, country list, achievements,
/// confetti animation, and staggered row fade-in (ADR-055).
/// **State B** — nothing new: "All up to date" with last scan date.
///
/// On the primary CTA, [_handleDone] registers all [newCodes] with
/// [recentDiscoveriesProvider] then pushes [DiscoveryOverlay] for the first
/// country (ADR-068). When [newCodes] is empty, [onDone] is called directly.
class ScanSummaryScreen extends ConsumerStatefulWidget {
  const ScanSummaryScreen({
    super.key,
    required this.newCountries,
    required this.newAchievementIds,
    required this.newCodes,
    required this.onDone,
    this.lastScanAt,
    this.newTripIds = const [],
    this.newHeritageSiteNames = const [],
    this.totalTripCount,
    this.isFirstImport = false,
    this.xpPerCountry,
  });

  /// Countries that are new since the pre-save snapshot.
  final List<EffectiveVisitedCountry> newCountries;

  /// Achievement IDs unlocked in this save operation.
  final List<String> newAchievementIds;

  /// ISO codes of newly discovered countries (sorted alphabetically).
  /// Used to populate [recentDiscoveriesProvider] and push [DiscoveryOverlay].
  final List<String> newCodes;

  /// Called when the user taps the primary CTA and [newCodes] is empty.
  final VoidCallback onDone;

  /// Last scan timestamp — shown in State B only.
  final DateTime? lastScanAt;

  /// Trip IDs newly inferred in this scan. When non-empty, the best-shot
  /// section queries [bestHeroFromScanProvider] (M90, ADR-135).
  final List<String> newTripIds;

  /// Names of UNESCO World Heritage Sites discovered during this scan (M127).
  final List<String> newHeritageSiteNames;

  /// Total inferred trip count after this scan — shown as subtitle (M127).
  final int? totalTripCount;

  /// Whether this is the first-ever import (no countries before the scan).
  /// The "Wear it" tee sheet (M222) is not offered on it.
  final bool isFirstImport;

  /// XP the scan actually awarded for each new country (M355 B6). Null uses
  /// the award table's [XpReason.newCountry] amount, which the scan awards.
  final int? xpPerCountry;

  @override
  ConsumerState<ScanSummaryScreen> createState() => _ScanSummaryScreenState();
}

class _ScanSummaryScreenState extends ConsumerState<ScanSummaryScreen> {
  @override
  void initState() {
    super.initState();
    // Request notification permission after every scan (not just when new
    // countries are found) so users who have already scanned all their
    // countries still get the iOS permission dialog.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // M357: with ux_v3_first_run the ask lives on the scan result instead.
      if (!mounted || ref.read(uxV3FlagsProvider).firstRun) return;
      final service = NotificationService.instance;
      final alreadyRequested = await service.hasRequestedPermission();
      if (!alreadyRequested && mounted) await service.requestPermission();
    });
  }

  /// Posts a [RovyMessage] via [rovyMessageProvider] if the ref is still live.
  void _postRovyMessage(RovyMessage msg) {
    if (!mounted) return;
    ref.read(rovyMessageProvider.notifier).state = msg;
  }

  /// Shows the milestone card if a new threshold has been crossed, then
  /// proceeds with [next]. Returns without calling [next] if unmounted.
  Future<void> _checkAndShowLevelUp(VoidCallback next) async {
    final currentLevel = ref.read(xpNotifierProvider).level;
    final levelUpRepo = ref.read(levelUpRepositoryProvider);
    final lastShown = await levelUpRepo.getLastShownLevel();

    if (currentLevel > lastShown) {
      await levelUpRepo.markShown(currentLevel);
      if (!mounted) return;
      final levelLabel = ref.read(xpNotifierProvider).levelLabel;
      await LevelUpSheet.show(context, levelLabel: levelLabel);
    }

    if (!mounted) return;
    next();
  }

  Future<void> _checkAndShowMilestone(VoidCallback next) async {
    final allVisits = ref.read(effectiveVisitsProvider).valueOrNull ?? const [];
    final milestoneRepo = ref.read(milestoneRepositoryProvider);
    final shown = await milestoneRepo.getShownThresholds();
    final threshold = pendingMilestoneThreshold(allVisits.length, shown);

    if (threshold != null) {
      await milestoneRepo.markShown(threshold);
      if (!mounted) return;
      // A celebration only: the flow goes on to the country celebration
      // and the tee offer, not to a travel card.
      await showMilestoneCardSheet(context, threshold);
    }

    if (!mounted) return;
    next();
  }

  Future<void> _handleDone() async {
    // Register all new codes so CountryPolygonLayer shows gold pulse.
    if (widget.newCodes.isNotEmpty) {
      await ref
          .read(recentDiscoveriesProvider.notifier)
          .addAll(widget.newCodes);
    }

    if (!mounted) return;

    if (widget.newCodes.isNotEmpty) {
      // Fire newCountry Rovy trigger.
      final firstName =
          widget.newCountries.isNotEmpty
              ? (kCountryNames[widget.newCountries.first.countryCode] ??
                  widget.newCountries.first.countryCode)
              : null;
      _postRovyMessage(
        RovyMessage(
          text:
              firstName != null
                  ? 'Nice! You added $firstName to your map!'
                  : 'New country added to your map!',
          trigger: RovyTrigger.newCountry,
          emoji: '🗺️',
        ),
      );

      // Check 10th-country milestone for Rovy.
      final allVisits =
          ref.read(effectiveVisitsProvider).valueOrNull ?? const [];
      if (allVisits.length == 10) {
        _postRovyMessage(
          const RovyMessage(
            text: '10 countries explored — you\'re a real traveller!',
            trigger: RovyTrigger.milestone,
            emoji: '🏆',
          ),
        );
      }

      // M332: behind journey_v2_phase2 the celebration queue decides what
      // plays; with the flag off the legacy sheets below run unchanged.
      if (ref.read(journeyFlagsProvider).phase2) {
        await _playCelebrationQueue();
        return;
      }

      // Show milestone card then push discovery overlays
      // sequentially — up to 5, one per new country. (ADR-084)
      await _checkAndShowMilestone(() async {
        if (!mounted) return;
        await _checkAndShowLevelUp(() async {
          if (!mounted) return;
          await _pushDiscoveryOverlays();
        });
      });
    } else if (ref.read(journeyFlagsProvider).phase2) {
      // New trips can still set a record or earn a surprise badge.
      await _playCelebrationQueue();
    } else {
      widget.onDone();
    }
  }

  /// The M332 / ADR-197 path: builds this scan's events from local data,
  /// lets [CelebrationQueue] merge them (beats, at most 3 moments, a summary,
  /// commerce last) and plays them through [_ScanCelebrationPresenter].
  Future<void> _playCelebrationQueue() async {
    final events = await _buildCelebrationEvents();
    if (events == null) return;
    final queue = ref.read(celebrationQueueProvider)..add(events);
    final sequence = queue.drain(offerCommerce: widget.newCodes.isNotEmpty);
    await queue.play(sequence, _ScanCelebrationPresenter(this));

    if (!mounted) return;
    if (widget.newCodes.isNotEmpty) {
      await _maybeShowMemoryPulseTray();
      if (!mounted) return;
    }
    widget.onDone();
  }

  /// M332 reveal: queues this scan's events (one beat per new country) on
  /// the app-wide [CelebrationQueue], leaves the scan flow and asks the shell
  /// to open Journey, which drops the new nodes in and plays the moments
  /// over the path.
  Future<void> _seeOnJourney() async {
    if (widget.newCodes.isNotEmpty) {
      await ref
          .read(recentDiscoveriesProvider.notifier)
          .addAll(widget.newCodes);
    }
    final events = await _buildCelebrationEvents(perCountryBeats: true);
    if (events == null || !mounted) return;
    final container = ProviderScope.containerOf(context, listen: false);
    container.read(celebrationQueueProvider).add(events);
    widget.onDone();
    container.read(journeyRevealProvider.notifier).state = JourneyRevealRequest(
      tripIds: widget.newTripIds,
      achievementIds: widget.newAchievementIds,
      newCodes: widget.newCodes,
      offerCommerce: widget.newCodes.isNotEmpty,
      isFirstImport: widget.isFirstImport,
    );
  }

  /// This scan's celebration events from local data, or null when the screen
  /// went away while loading.
  Future<List<CelebrationEvent>?> _buildCelebrationEvents({
    bool perCountryBeats = false,
  }) async {
    final allVisits = ref.read(effectiveVisitsProvider).valueOrNull ?? const [];
    final allCodes = [for (final v in allVisits) v.countryCode];

    // Level-up: the same "shown once" store as the legacy sheet.
    ({int level, String label})? levelUp;
    final xp = ref.read(xpNotifierProvider);
    final levelUpRepo = ref.read(levelUpRepositoryProvider);
    if (xp.level > await levelUpRepo.getLastShownLevel()) {
      await levelUpRepo.markShown(xp.level);
      levelUp = (level: xp.level, label: xp.levelLabel);
    }

    // The queue now owns count milestones; record the legacy card's
    // thresholds as shown so turning the flag off never replays them.
    final milestoneRepo = ref.read(milestoneRepositoryProvider);
    final shown = {...await milestoneRepo.getShownThresholds()};
    for (
      var t = pendingMilestoneThreshold(allCodes.length, shown);
      t != null;
      t = pendingMilestoneThreshold(allCodes.length, shown)
    ) {
      await milestoneRepo.markShown(t);
      shown.add(t);
    }

    var rewards = const JourneyRewardsDiff();
    try {
      rewards = await ref.read(rewardsCollectorProvider).collect();
    } catch (e) {
      debugPrint('[celebration] rewards unavailable: $e');
    }
    if (!mounted) return null;

    return buildScanCelebrationEvents(
      previousCodes: allCodes,
      newCodes: widget.newCodes,
      newTripIds: widget.newTripIds,
      newAchievementIds: widget.newAchievementIds,
      levelUp: levelUp,
      rewards: rewards,
      perCountryBeats: perCountryBeats,
    );
  }

  /// Pushes the country celebration for [widget.newCodes]: [DiscoveryOverlay]
  /// for one country, [CountryCelebrationCarousel] for several.
  Future<void> _pushCountryCelebration() async {
    final codes = widget.newCodes;
    if (codes.isEmpty) return;
    final xpPerCountry =
        widget.xpPerCountry ?? xpAmountFor(XpReason.newCountry);
    final firstVisitedByCode = {
      for (final c in widget.newCountries) c.countryCode: c.firstSeen,
    };
    if (codes.length == 1) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: DiscoveryOverlay.routeName),
          builder:
              (_) => DiscoveryOverlay(
                isoCode: codes.first,
                xpEarned: xpPerCountry,
                firstVisited: firstVisitedByCode[codes.first],
                onDone: () => Navigator.of(context).pop(),
              ),
        ),
      );
    } else {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          settings: const RouteSettings(
            name: CountryCelebrationCarousel.routeName,
          ),
          builder:
              (_) => CountryCelebrationCarousel(
                codes: codes,
                firstVisitedByCode: firstVisitedByCode,
                xpPerCountry: xpPerCountry,
                onDone: () => Navigator.of(context).pop(),
              ),
        ),
      );
    }
  }

  /// Launches the country celebration flow for all new countries (ADR-126).
  ///
  /// For a single discovery, [DiscoveryOverlay] is used (single-country path).
  /// For multiple discoveries, [CountryCelebrationCarousel] is pushed as a
  /// single route — eliminating the repeated push/pop stack and the flicker
  /// back to this screen between countries (ADR-084, ADR-108 superseded by
  /// ADR-126 for the multi-country path).
  Future<void> _pushDiscoveryOverlays() async {
    await _pushCountryCelebration();

    if (!mounted) return;
    // M222: once the celebration is over, offer the new country's tee.
    // Asked once per scan; it decides for itself whether to show anything.
    await CommerceEntry.maybeShowWearIt(
      context,
      widget.newCodes,
      isFirstImport: widget.isFirstImport,
    );
    if (!mounted) return;
    await _maybeShowMemoryPulseTray();
    if (!mounted) return;
    widget.onDone();
  }

  /// Shows up to 3 memory pulse cards in a bottom sheet after the discovery
  /// overlay sequence, at most once per day (M95, ADR-141).
  Future<void> _maybeShowMemoryPulseTray() async {
    final service = ref.read(memoryPulseServiceProvider);
    final today = DateTime.now();
    if (await service.wasShownToday(today)) return;

    final memories = ref.read(todaysMemoriesProvider).valueOrNull;
    if (memories == null || memories.isEmpty) return;

    await service.markShownToday(today);

    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder:
          (_) => Padding(
            padding: const EdgeInsets.fromLTRB(0, 16, 0, 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: 0.24),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                MemoryPulseCard(
                  memories: memories.take(3).toList(),
                  onViewTrip: (_) => Navigator.of(context).pop(),
                  service: service,
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
    );
  }

  Future<void> _handleCaughtUp() async {
    _postRovyMessage(
      const RovyMessage(
        text: 'All caught up — your map is up to date.',
        trigger: RovyTrigger.caughtUp,
        emoji: '✅',
      ),
    );
    await _checkAndShowMilestone(() => _checkAndShowLevelUp(widget.onDone));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child:
            widget.newCountries.isEmpty
                ? _NothingNewState(
                  onDone: () => _handleCaughtUp(),
                  lastScanAt: widget.lastScanAt,
                )
                : _NewDiscoveriesState(
                  newCountries: widget.newCountries,
                  newAchievementIds: widget.newAchievementIds,
                  newCodes: widget.newCodes,
                  newTripIds: widget.newTripIds,
                  newHeritageSiteNames: widget.newHeritageSiteNames,
                  totalTripCount: widget.totalTripCount,
                  onDone: _handleDone,
                  onSeeJourney:
                      ref.watch(journeyFlagsProvider).phase2
                          ? _seeOnJourney
                          : null,
                ),
      ),
    );
  }
}

// ── State A — new discoveries ─────────────────────────────────────────────────

class _NewDiscoveriesState extends ConsumerStatefulWidget {
  const _NewDiscoveriesState({
    required this.newCountries,
    required this.newAchievementIds,
    required this.newCodes,
    required this.onDone,
    this.newTripIds = const [],
    this.newHeritageSiteNames = const [],
    this.totalTripCount,
    this.onSeeJourney,
  });

  final List<EffectiveVisitedCountry> newCountries;
  final List<String> newAchievementIds;
  final List<String> newCodes;
  final List<String> newTripIds;
  final List<String> newHeritageSiteNames;
  final int? totalTripCount;
  final Future<void> Function() onDone;

  /// "See it on your Journey" (M332, journey_v2_phase2); null hides it.
  final Future<void> Function()? onSeeJourney;

  @override
  ConsumerState<_NewDiscoveriesState> createState() =>
      _NewDiscoveriesStateState();
}

class _NewDiscoveriesStateState extends ConsumerState<_NewDiscoveriesState>
    with TickerProviderStateMixin {
  ConfettiController? _confettiController;
  AnimationController? _staggerController;
  List<Animation<double>>? _rowOpacities;
  List<Color>? _confettiColors;

  @override
  void initState() {
    super.initState();
    // Defer animation setup until after the first frame so that
    // MediaQuery is available (ADR-055).
    WidgetsBinding.instance.addPostFrameCallback((_) => _initAnimations());
    _scheduleNotifications();
    _loadConfettiColors();
  }

  /// Loads flag colours for up to the first 3 discovered countries (ADR-108).
  Future<void> _loadConfettiColors() async {
    final colors = <Color>[];
    for (final code in widget.newCodes.take(3)) {
      final flagColors = await flagColours(code);
      if (flagColors != null) colors.addAll(flagColors);
    }
    if (mounted && colors.isNotEmpty) {
      setState(() => _confettiColors = colors);
    }
  }

  Future<void> _openTravelStory() async {
    final allVisits = ref.read(effectiveVisitsProvider).valueOrNull ?? const [];
    final allTrips = ref.read(tripListProvider).valueOrNull ?? const [];
    final rows = await ref.read(achievementRepositoryProvider).loadAllRows();
    final unlocked = {for (final r in rows) r.achievementId: r.unlockedAt};
    if (!mounted) return;
    final storyData = TravelStoryData.build(
      year: DateTime.now().year,
      allVisits: allVisits,
      allTrips: allTrips,
      unlockedAchievements: unlocked,
      yearFilter: false, // all-time scope for scan-summary entry
    );
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => TravelStoryScreen(data: storyData),
      ),
    );
  }

  Future<void> _scheduleNotifications() async {
    final service = NotificationService.instance;

    // M355 B5: no notification while the user is looking at this screen;
    // one grouped notification if the app is in the background.
    await notifyUnlockedAchievements(widget.newAchievementIds);

    // Schedule the 30-day scan nudge (cancels any previous one).
    await service.scheduleNudge();
  }

  void _initAnimations() {
    if (!mounted) return;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) return; // rows render at full opacity; no controllers

    // Confetti — one-shot burst from top-center (ADR-055).
    _confettiController = ConfettiController(
      duration: const Duration(milliseconds: 2500),
    );
    _confettiController!.play();

    // Row stagger — single controller covers the full stagger window.
    final n = widget.newCountries.length;
    final lastStart = Duration(milliseconds: (n - 1).clamp(0, 7) * 80);
    final totalMs = lastStart.inMilliseconds + 250;
    _staggerController = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: totalMs),
    );

    _rowOpacities = List.generate(n, (i) {
      final startMs = i.clamp(0, 7) * 80;
      final endMs = startMs + 250;
      return CurvedAnimation(
        parent: _staggerController!,
        curve: Interval(
          startMs / totalMs,
          endMs / totalMs,
          curve: Curves.easeOut,
        ),
      );
    });

    _staggerController!.forward();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _confettiController?.dispose();
    _staggerController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final n = widget.newCountries.length;
    final heroLabel = '$n new ${n == 1 ? 'country' : 'countries'} discovered';
    final colorScheme = theme.colorScheme;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Main content
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Hero block
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
              child: Semantics(
                label: heroLabel,
                child: Column(
                  children: [
                    Text(
                      '$n',
                      style: theme.textTheme.displayLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: colorScheme.primary,
                      ),
                    ),
                    Text(
                      'new ${n == 1 ? 'country' : 'countries'} discovered',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (widget.totalTripCount != null &&
                        widget.totalTripCount! > 0) ...[
                      const SizedBox(height: 4),
                      Text(
                        'across ${widget.totalTripCount} ${widget.totalTripCount == 1 ? 'trip' : 'trips'}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant.withValues(
                            alpha: 0.7,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            // Country list
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  if (widget.newCodes.length >= 2)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: ScanRevealMiniMap(
                        newCodes: widget.newCodes,
                        onDoubleTap: widget.onDone,
                      ),
                    ),
                  _FlagTimelineList(
                    newCountries: widget.newCountries,
                    rowOpacities: _rowOpacities,
                  ),
                  if (widget.newAchievementIds.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    _AchievementsSection(
                      achievementIds: widget.newAchievementIds,
                    ),
                  ],
                  if (widget.newHeritageSiteNames.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    _HeritageSitesSection(
                      siteNames: widget.newHeritageSiteNames,
                    ),
                  ],
                  // Best shot — only shown when hero analysis has completed
                  // and returned a result for the new trips (M90, ADR-135).
                  if (widget.newTripIds.isNotEmpty)
                    _BestShotSection(tripIds: widget.newTripIds),
                  const SizedBox(height: 80),
                ],
              ),
            ),
            // Travel story entry — shown at milestone totals (M146)
            Builder(
              builder: (ctx) {
                final allCount =
                    ref.watch(effectiveVisitsProvider).valueOrNull?.length ?? 0;
                const milestones = [10, 25, 50];
                final atMilestone = milestones.contains(allCount);
                if (!atMilestone || widget.newCodes.isEmpty) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                  child: TextButton.icon(
                    onPressed: _openTravelStory,
                    icon: const Icon(Icons.auto_stories_outlined, size: 18),
                    label: Text('See your $allCount-country travel story →'),
                  ),
                );
              },
            ),
            // Secondary CTA — commerce entry point (ADR-085, ADR-180)
            LegacyMerchGate(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                child: TextButton(
                  onPressed:
                      () => CommerceEntry.openCountryMerch(
                        context,
                        preSelectedCodes: widget.newCodes,
                      ),
                  child: const Text('Get a poster with your new discoveries →'),
                ),
              ),
            ),
            // Primary CTA: the celebration, then the new countries' tee
            // ("Wear it", M222), then the map. Replaces the travel-card
            // nudge (M40) — a new country is celebrated and worn, not
            // turned into a card.
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: FilledButton.icon(
                key: const Key('scan-celebrate'),
                onPressed: widget.onDone,
                icon: const Icon(Icons.celebration_outlined),
                label: const Text('Celebrate'),
              ),
            ),
            if (widget.onSeeJourney != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: OutlinedButton.icon(
                  key: const Key('scan-see-journey'),
                  onPressed: widget.onSeeJourney,
                  icon: const Icon(Icons.route_outlined),
                  label: const Text('See it on your Journey'),
                ),
              ),
          ],
        ),
        // Confetti overlay — fills full stack area so particles can fall down
        // the entire screen (ADR-108). IgnorePointer prevents gesture conflicts.
        if (_confettiController != null)
          Positioned.fill(
            child: IgnorePointer(
              child: ConfettiWidget(
                confettiController: _confettiController!,
                blastDirectionality: BlastDirectionality.explosive,
                emissionFrequency: 0.04,
                gravity: 0.2,
                shouldLoop: false,
                colors:
                    _confettiColors ??
                    [
                      colorScheme.primary,
                      colorScheme.secondary,
                      Colors.amber[400]!,
                      Colors.amber[700]!,
                    ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Flag timeline — Task 149 (M43). Larger flag cards with staggered reveal.
class _FlagTimelineList extends StatelessWidget {
  const _FlagTimelineList({required this.newCountries, this.rowOpacities});

  final List<EffectiveVisitedCountry> newCountries;

  /// Per-row opacity animations. When null, rows render at full opacity
  /// (reduceMotion path or before initState completes).
  final List<Animation<double>>? rowOpacities;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final seenContinents = <String>{};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: List.generate(newCountries.length, (i) {
        final v = newCountries[i];
        final name = kCountryNames[v.countryCode] ?? v.countryCode;
        final continent = kCountryContinent[v.countryCode];
        final isFirstOnContinent =
            continent != null && seenContinents.add(continent);

        final semanticLabel =
            isFirstOnContinent ? '$name. First country in $continent.' : name;

        final card = Semantics(
          label: semanticLabel,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.5,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Text(
                    _flagEmoji(v.countryCode),
                    style: const TextStyle(fontSize: 40),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (isFirstOnContinent)
                          Text(
                            '${kContinentEmoji[continent] ?? ''} First country in $continent',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.tertiary,
                            ),
                          )
                        else if (continent != null)
                          Text(
                            continent,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

        final opacity =
            rowOpacities != null && i < rowOpacities!.length
                ? rowOpacities![i]
                : null;
        if (opacity == null) return card;

        return FadeTransition(opacity: opacity, child: card);
      }),
    );
  }
}

/// Best shot section — shown in State A when [bestHeroFromScanProvider]
/// returns a non-null hero for the new trips (M90, ADR-135).
///
/// Hidden when hero analysis has not yet completed or found no candidates.
/// No shimmer — intentionally absent to avoid false promise of an image.
class _BestShotSection extends ConsumerWidget {
  const _BestShotSection({required this.tripIds});

  final List<String> tripIds;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final heroAsync = ref.watch(bestHeroFromScanProvider(tripIds));

    // Only render when analysis has completed AND returned a result.
    final hero = heroAsync.valueOrNull;
    if (hero == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final countryName = kCountryNames[hero.countryCode] ?? hero.countryCode;
    final fallbackColor = _continentFallback(hero.countryCode);
    final labels =
        [
          if (hero.primaryScene != null) hero.primaryScene!,
          if (hero.mood.isNotEmpty) hero.mood.first,
        ].take(2).toList();

    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Best shot from this scan',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Stack(
              children: [
                HeroImageView(
                  assetId: hero.assetId,
                  fallbackColor: fallbackColor,
                  height: 180,
                  useFullResolution: true,
                ),
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.65),
                        ],
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '$countryName · ${hero.capturedAt.month}/${hero.capturedAt.year}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (labels.isNotEmpty)
                          Wrap(
                            spacing: 4,
                            children:
                                labels
                                    .map(
                                      (l) => Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(
                                            alpha: 0.2,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                        child: Text(
                                          l,
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(color: Colors.white),
                                        ),
                                      ),
                                    )
                                    .toList(),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Color _continentFallback(String countryCode) {
    switch (kCountryContinent[countryCode]) {
      case 'Europe':
        return const Color(0xFF2563EB);
      case 'Asia':
        return const Color(0xFF7C3AED);
      case 'North America':
        return const Color(0xFF059669);
      case 'South America':
        return const Color(0xFFD97706);
      case 'Africa':
        return const Color(0xFFDC2626);
      case 'Oceania':
        return const Color(0xFF0891B2);
      default:
        return const Color(0xFF374151);
    }
  }
}

class _AchievementsSection extends StatelessWidget {
  const _AchievementsSection({required this.achievementIds});

  final List<String> achievementIds;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final n = achievementIds.length;
    final achievementById = {for (final a in kAchievements) a.id: a};
    final now = DateTime.now();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          n == 1 ? 'Achievement unlocked' : 'Achievements unlocked',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children:
              achievementIds.map((id) {
                final achievement = achievementById[id];
                final title = achievement?.title ?? id;
                return Semantics(
                  label: '$title achievement unlocked. Tap to view.',
                  child: ActionChip(
                    avatar: const Icon(Icons.emoji_events_outlined, size: 16),
                    label: Text(title),
                    onPressed:
                        achievement == null
                            ? null
                            : () => AchievementUnlockSheet.show(
                              context,
                              achievement: achievement,
                              unlockedAt: now,
                            ),
                  ),
                );
              }).toList(),
        ),
      ],
    );
  }
}

// ── Heritage sites section (M127) ─────────────────────────────────────────────

class _HeritageSitesSection extends StatelessWidget {
  const _HeritageSitesSection({required this.siteNames});

  final List<String> siteNames;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final n = siteNames.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          n == 1 ? 'World Heritage Site found' : 'World Heritage Sites found',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children:
              siteNames
                  .map(
                    (name) => Chip(
                      avatar: const Icon(
                        Icons.account_balance_outlined,
                        size: 16,
                        color: Colors.amber,
                      ),
                      label: Text(name, overflow: TextOverflow.ellipsis),
                      backgroundColor: Colors.amber.withValues(alpha: 0.12),
                    ),
                  )
                  .toList(),
        ),
      ],
    );
  }
}

// ── State B — nothing new ─────────────────────────────────────────────────────

class _NothingNewState extends StatefulWidget {
  const _NothingNewState({required this.onDone, this.lastScanAt});

  final VoidCallback onDone;
  final DateTime? lastScanAt;

  @override
  State<_NothingNewState> createState() => _NothingNewStateState();
}

class _NothingNewStateState extends State<_NothingNewState> {
  @override
  void initState() {
    super.initState();
    // Schedule nudge even when nothing new found — scan still completed.
    NotificationService.instance.scheduleNudge();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(
            Icons.check_circle_outline,
            size: 48,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 16),
          Text(
            'All up to date',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'No new countries found this time.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          if (widget.lastScanAt != null) ...[
            const SizedBox(height: 4),
            Text(
              'Last scanned ${_fmtDate(widget.lastScanAt!)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
          const Spacer(),
          FilledButton(
            onPressed: widget.onDone,
            child: const Text('Back to map'),
          ),
        ],
      ),
    );
  }
}

/// Plays a [CelebrationSequence] in the scan flow (M332).
///
/// - Beats: the new-country celebration ([DiscoveryOverlay] or the carousel),
///   now a consumer of the queue. Trip and badge beats are shown by the
///   summary screen itself and, later, by the Journey reveal.
/// - Moments and the summary: [CelebrationMomentView] /
///   [CelebrationSummaryView]; Share opens the share-card sheet (M303).
/// - Commerce: the "Wear it" tee (M222), behind its own ADR-180 gates.
class _ScanCelebrationPresenter implements CelebrationPresenter {
  _ScanCelebrationPresenter(this._state);

  final _ScanSummaryScreenState _state;

  BuildContext get _context => _state.context;

  @override
  Future<void> showBeats(List<CelebrationBeat> beats) async {
    if (!_state.mounted) return;
    final hasCountries = beats.any(
      (b) => b.event.type == CelebrationEventType.newCountries,
    );
    if (hasCountries) await _state._pushCountryCelebration();
  }

  @override
  Future<MomentOutcome> showMoment(
    CelebrationMoment moment, {
    bool still = false,
  }) async {
    if (!_state.mounted) return MomentOutcome.skipAll;
    final shareCodes = _state.widget.newCodes;
    return showCelebrationMoment(
      _context,
      moment,
      still: still,
      onShare:
          () => showShareCardSheet(
            _context,
            newCodes: moment.codes.isEmpty ? shareCodes : moment.codes,
          ),
    );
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
      _state.widget.newCodes,
      isFirstImport: _state.widget.isFirstImport,
    );
  }
}
