import 'dart:math' as math;
import 'dart:ui';

import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:intl/intl.dart';
import 'package:shared_models/shared_models.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/country_names.dart';
import '../../core/heritage_flags.dart';
import '../../core/providers.dart';
import '../../core/ux_v3_flags.dart';
import '../celebration/celebration_mode.dart';
import '../celebration/celebration_queue.dart';
import '../play/game_next_step.dart';
import '../play/game_share_card.dart';
import '../play/game_share_sheet.dart';
import 'challenge_audio_service.dart';
import 'challenge_stats_screen.dart';
import 'daily_challenge_notifier.dart';
import 'daily_challenge_service.dart';
import 'gentle_feedback.dart';
import 'guess_normalizer.dart';
import 'habit_streak_strip.dart';
import '../heritage_passport/passport_result_section.dart';
import 'heritage_coach_marks.dart';
import 'heritage_fair_guessing.dart';
import 'heritage_learning_card.dart';
import 'heritage_naming.dart';
import 'heritage_result.dart';
import 'heritage_result_widgets.dart';
import 'hot_cold_feedback.dart';
import 'practice/practice_providers.dart';
import 'practice/practice_widgets.dart';

/// Full-screen modal for the Daily Heritage Challenge.
///
/// Pushed via [Navigator.of(context).push(MaterialPageRoute(...))] from the
/// map screen. Popped automatically when the user closes or taps "Go to site".
class DailyChallengeScreen extends ConsumerWidget {
  const DailyChallengeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stateAsync = ref.watch(dailyChallengeNotifierProvider);
    // M377 (heritage_v2): a past day played from the practice archive.
    final practiceDate = ref.watch(challengePracticeDateProvider);

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // M374: one name, "Heritage Daily" (heritage_v2).
            Text(
              practiceDate != null
                  ? kPracticeTitle
                  : heritageGameName(v2: ref.watch(heritageV2Provider)),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
            Text(
              DateFormat('d MMMM yyyy').format(
                practiceDate != null
                    ? DateTime.parse(practiceDate)
                    : DateTime.now(),
              ),
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () {
            // If the game is over, fly to the site when the screen closes.
            final state = ref.read(dailyChallengeNotifierProvider).valueOrNull;
            if (state != null &&
                (state.progress.solved || state.progress.failed)) {
              ref.read(globeTargetProvider.notifier).state = (
                state.site.latitude,
                state.site.longitude,
              );
              ref.read(challengeSiteHighlightProvider.notifier).state = (
                state.site.latitude,
                state.site.longitude,
              );
            }
            Navigator.of(context).pop();
          },
        ),
        actions: [
          // M372 (heritage_v2): replay the first-run tips.
          if (ref.watch(heritageV2Provider) &&
              stateAsync.valueOrNull != null &&
              !stateAsync.valueOrNull!.progress.solved &&
              !stateAsync.valueOrNull!.progress.failed)
            IconButton(
              icon: const Icon(Icons.help_outline_rounded),
              tooltip: 'How to play',
              onPressed:
                  () =>
                      ref
                          .read(heritageCoachMarksVisibleProvider.notifier)
                          .state = true,
            ),
          if (practiceDate == null)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Refresh challenge',
              onPressed: () => _forceRefresh(context, ref),
            ),
        ],
      ),
      body: stateAsync.when(
        loading:
            () => const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text(
                    'Loading today\'s challenge…',
                    style: TextStyle(color: Colors.grey),
                  ),
                ],
              ),
            ),
        error:
            (e, _) => _ErrorState(
              onRetry: () {
                if (practiceDate != null) {
                  ref.invalidate(practiceInitProvider(practiceDate));
                  return;
                }
                // Kick off background generation then re-fetch.
                const DailyChallengeService().prefetch();
                ref.invalidate(dailyChallengeProvider);
              },
            ),
        data: (state) => _ChallengeBody(state: state),
      ),
    );
  }

  /// Calls the Cloud Function to generate (or re-fetch) today's challenge,
  /// then invalidates the provider so the screen reloads with fresh data.
  Future<void> _forceRefresh(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await const DailyChallengeService().forceRefresh();
      ref.invalidate(dailyChallengeProvider);
      ref.invalidate(dailyChallengeProgressProvider);
    } catch (_) {
      if (context.mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Could not refresh — check your connection.'),
          ),
        );
      }
    }
  }
}

// ── Error state ───────────────────────────────────────────────────────────────

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.hourglass_top_outlined,
              size: 48,
              color: Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(height: 16),
            Text(
              "Today's challenge is being generated.",
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Tap Retry in a few seconds.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            OutlinedButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}

// ── Main body ─────────────────────────────────────────────────────────────────

class _ChallengeBody extends ConsumerStatefulWidget {
  const _ChallengeBody({required this.state});

  final DailyChallengeState state;

  @override
  ConsumerState<_ChallengeBody> createState() => _ChallengeBodyState();
}

class _ChallengeBodyState extends ConsumerState<_ChallengeBody>
    with SingleTickerProviderStateMixin {
  late AnimationController _shakeCtrl;
  late Animation<double> _shakeAnim;
  final _audio = ChallengeAudioService();
  int _lastCluesRevealed = 0;
  final _scrollCtrl = ScrollController();

  /// True when the game was already over (solved or failed) when this session
  /// started — i.e. the user is returning to view results, not just finishing.
  /// Used to suppress audio and confetti on the result overlay for return visits.
  late bool _gameWasAlreadyOver;

  @override
  void initState() {
    super.initState();
    _shakeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _shakeAnim = Tween<double>(
      begin: 0,
      end: 1,
    ).animate(CurvedAnimation(parent: _shakeCtrl, curve: Curves.elasticIn));
    _audio.preload().ignore();
    // Record initial clue count so we can detect new reveals.
    _lastCluesRevealed = widget.state.progress.cluesRevealed;
    // If already solved/failed when screen opened, this is a return visit.
    _gameWasAlreadyOver =
        widget.state.progress.solved || widget.state.progress.failed;
    // M372 (heritage_v2): first-run tips on the real puzzle, once.
    if (!_gameWasAlreadyOver && ref.read(heritageV2Provider)) {
      _maybeShowCoachMarks();
    }
  }

  // M372: coach-mark targets (newest clue, guess counter, guess field).
  final _clueKey = GlobalKey(debugLabel: 'heritage-coach-clue');
  final _counterKey = GlobalKey(debugLabel: 'heritage-coach-counter');
  final _searchKey = GlobalKey(debugLabel: 'heritage-coach-search');

  Future<void> _maybeShowCoachMarks() async {
    final seen = await ref.read(heritageCoachMarkStoreProvider).seen();
    if (seen || !mounted) return;
    ref.read(heritageCoachMarksVisibleProvider.notifier).state = true;
  }

  void _coachMarksDone() {
    ref.read(heritageCoachMarkStoreProvider).markSeen();
    ref.read(heritageCoachMarksVisibleProvider.notifier).state = false;
  }

  @override
  void dispose() {
    _shakeCtrl.dispose();
    _scrollCtrl.dispose();
    _audio.dispose();
    super.dispose();
  }

  Future<void> _submit(WorldHeritageSite site) async {
    if (site.name.isEmpty) return;
    final notifier = ref.read(dailyChallengeNotifierProvider.notifier);
    // M371 H1: the pick carries its id; only the answer's id is correct.
    final correct = await notifier.submitGuess(site.name, siteId: site.siteId);
    if (!correct && mounted && ref.read(uxV3FlagsProvider).habit) {
      // M361: gentle feedback. A soft tone and a light haptic (per the
      // celebration setting), no shake; the result overlay handles the end.
      final nowOver =
          ref
              .read(dailyChallengeNotifierProvider)
              .valueOrNull
              ?.progress
              .failed ??
          false;
      if (!nowOver) {
        ref
            .read(challengeFeedbackProvider)
            .wrongGuess(gentleWrongGuessCue(ref.read(celebrationModeProvider)));
        await ref
            .read(dailyChallengeNotifierProvider.notifier)
            .revealNextClue(costGuess: false);
      }
      return;
    }
    if (!correct && mounted) {
      // If the game just ended (5th wrong guess), play the full fail fanfare.
      final nowOver =
          ref
              .read(dailyChallengeNotifierProvider)
              .valueOrNull
              ?.progress
              .failed ??
          false;
      if (nowOver) {
        // M373 (heritage_v2): a miss has no failure sound.
        if (!ref.read(heritageV2Provider)) _audio.playFail();
      } else {
        _audio.playWrong();
        // M374 (heritage_v2): no shake under Reduce Motion.
        final still =
            ref.read(heritageV2Provider) &&
            MediaQuery.of(context).disableAnimations;
        if (!still) await _shakeCtrl.forward(from: 0);
        // Auto-reveal next clue after each wrong guess (does not cost a slot).
        if (mounted) {
          await ref
              .read(dailyChallengeNotifierProvider.notifier)
              .revealNextClue(costGuess: false);
        }
      }
    }
  }

  Future<void> _revealAnswer() async {
    // M361: with ux_v3_habit on the result overlay plays the (gentle) cue.
    // M373 (heritage_v2): a miss has no failure sound.
    if (!ref.read(uxV3FlagsProvider).habit && !ref.read(heritageV2Provider)) {
      _audio.playFail();
    }
    await ref.read(dailyChallengeNotifierProvider.notifier).revealAnswer();
  }

  @override
  Widget build(BuildContext context) {
    final stateAsync = ref.watch(dailyChallengeNotifierProvider);
    final state = stateAsync.valueOrNull ?? widget.state;
    final progress = state.progress;
    final clues = state.challenge.clues;
    final lastResult = state.lastGuessResult;
    final sites = ref.watch(allWhsSitesProvider).valueOrNull ?? const [];
    // M372: the notifier knows whether reveals use a guess (heritage_v2).
    final guessesLeft = ref
        .read(dailyChallengeNotifierProvider.notifier)
        .guessesLeft(progress);
    final gameOver = progress.solved || progress.failed;
    final habitOn = ref.watch(uxV3FlagsProvider).habit;
    final heritageV2 = ref.watch(heritageV2Provider);
    final searchIndex =
        heritageV2 ? ref.watch(heritageSearchIndexProvider) : null;
    final showCoachMarks =
        heritageV2 && !gameOver && ref.watch(heritageCoachMarksVisibleProvider);
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    // Watched so the (auto-dispose) cues stay alive while the screen is up.
    final feedback = ref.watch(challengeFeedbackProvider);

    // Play clue-reveal chime and scroll newest-clue-into-view whenever one
    // becomes visible. New clues render at the top of the list (below), so
    // "into view" means snapping back to the top rather than the bottom —
    // the player is looking at the newest clue first, most-to-least recent,
    // so it should never require a scroll to find.
    ref.listen<AsyncValue<DailyChallengeState>>(
      dailyChallengeNotifierProvider,
      (_, next) {
        final revealed = next.valueOrNull?.progress.cluesRevealed ?? 0;
        if (revealed > _lastCluesRevealed) {
          // M371 H8: the chime follows the Celebrations setting.
          feedback.newClue(
            gentleClueCue(ref.read(celebrationModeProvider)),
            revealed,
          );
          _lastCluesRevealed = revealed;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_scrollCtrl.hasClients) {
              if (reduceMotion) {
                _scrollCtrl.jumpTo(0);
              } else {
                _scrollCtrl.animateTo(
                  0,
                  duration: const Duration(milliseconds: 350),
                  curve: Curves.easeOut,
                );
              }
            }
          });
        }
      },
    );

    final revealedCount = progress.cluesRevealed.clamp(0, clues.length);

    return Stack(
      children: [
        Column(
          children: [
            Expanded(
              child: ListView(
                controller: _scrollCtrl,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                // Newest clue first (top of the list): each reveal should
                // appear right where the player is already looking, not
                // require scrolling down to find it.
                children: [
                  for (var i = revealedCount - 1; i >= 0; i--)
                    _AnimatedClueEntry(
                      key: ValueKey('clue-$i'),
                      animate: !reduceMotion,
                      child: KeyedSubtree(
                        key: i == revealedCount - 1 ? _clueKey : null,
                        child: _ClueCard(
                          number: i + 1,
                          total: clues.length,
                          clue: clues[i],
                          imageUrl: i == 4 ? state.site.imageUrl : null,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (progress.guesses.isNotEmpty)
              _GuessHistory(
                guesses: progress.guesses,
                gentle: habitOn,
                scalable: heritageV2,
              ),
            if (!gameOver) ...[
              // Hot/cold chip — animated in after first wrong guess.
              AnimatedSwitcher(
                duration:
                    reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 300),
                transitionBuilder:
                    (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, 0.3),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                child:
                    lastResult != null
                        ? _HotColdChip(
                          key: ValueKey(lastResult.guess),
                          result: lastResult,
                          gentle: habitOn,
                        )
                        : const SizedBox.shrink(),
              ),
              // M372: partial credit for a wrong site in the right country.
              if (heritageV2 && lastResult != null && lastResult.rightCountry)
                RightCountryChip(
                  key: ValueKey('right-country-${lastResult.guess}'),
                  distanceKm: lastResult.distanceKm,
                ),
              // Remaining guess counter.
              Padding(
                key: _counterKey,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 2,
                ),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    guessesLeft == 1
                        ? '1 guess left'
                        : '$guessesLeft guesses left',
                    semanticsLabel:
                        '$guessesLeft of ${DailyChallengeState.maxGuesses} '
                        'guess${guessesLeft == 1 ? '' : 'es'} left',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color:
                          guessesLeft <= 1
                              ? Theme.of(context).colorScheme.error
                              : Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              _HeritageSiteSearchInput(
                key: _searchKey,
                sites: sites,
                searchIndex: searchIndex,
                // M361: no shake with ux_v3_habit on.
                shakeAnimation:
                    habitOn ? kAlwaysDismissedAnimation : _shakeAnim,
                onSelected: _submit,
              ),
              if (progress.cluesRevealed >= 5)
                _RevealAnswerButton(onPressed: _revealAnswer)
              // M372: with free reveals the button stays until clue 5.
              else if (guessesLeft > 1 || heritageV2)
                _RevealClueButton(
                  nextClueNumber: progress.cluesRevealed + 1,
                  onPressed:
                      () =>
                          ref
                              .read(dailyChallengeNotifierProvider.notifier)
                              .revealNextClue(),
                ),
              const SizedBox(height: 16),
            ],
          ],
        ),
        if (gameOver)
          _ChallengeResultOverlay(
            state: state,
            solved: progress.solved,
            isRestored: _gameWasAlreadyOver,
          ),
        if (showCoachMarks)
          Positioned.fill(
            child: HeritageCoachMarks(
              targets: [_clueKey, _searchKey, _counterKey],
              onDone: _coachMarksDone,
            ),
          ),
      ],
    );
  }
}

// ── Animated clue entry ────────────────────────────────────────────────────────

/// Wraps a [_ClueCard] with a one-shot slide-and-fade entrance so a freshly
/// revealed clue (which now lands at the top of the list) visibly announces
/// itself instead of just popping into place above the others. Keyed by clue
/// index so the animation only plays once, on first build, and never replays
/// as older clues are pushed down the list by later reveals.
class _AnimatedClueEntry extends StatefulWidget {
  const _AnimatedClueEntry({
    super.key,
    required this.child,
    this.animate = true,
  });

  final Widget child;

  /// False under Reduce Motion (M371 H8): the clue appears in place.
  final bool animate;

  @override
  State<_AnimatedClueEntry> createState() => _AnimatedClueEntryState();
}

class _AnimatedClueEntryState extends State<_AnimatedClueEntry>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
      value: widget.animate ? 0 : 1,
    )..forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.animate) return widget.child;
    final curved = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, -0.15),
          end: Offset.zero,
        ).animate(curved),
        child: widget.child,
      ),
    );
  }
}

// ── Clue card ─────────────────────────────────────────────────────────────────

class _ClueCard extends StatelessWidget {
  const _ClueCard({
    required this.number,
    required this.total,
    required this.clue,
    this.imageUrl,
  });

  final int number;
  final int total;
  final ChallengeClue clue;
  final String? imageUrl;

  static ({IconData icon, Color color}) _typeStyle(
    String type,
  ) => switch (type) {
    'geography' => (icon: Icons.public, color: const Color(0xFF1976D2)),
    'historical' => (
      icon: Icons.history_edu_outlined,
      color: const Color(0xFFF9A825),
    ),
    'location' => (icon: Icons.place_outlined, color: const Color(0xFFFF6F00)),
    'natural' => (icon: Icons.park_outlined, color: const Color(0xFF388E3C)),
    'direct' => (
      icon: Icons.lightbulb_outlined,
      color: const Color(0xFF26C6DA),
    ),
    'atmosphere' => (
      icon: Icons.wb_sunny_outlined,
      color: const Color(0xFFFF8F00),
    ),
    'pop_culture' => (
      icon: Icons.movie_outlined,
      color: const Color(0xFF7B1FA2),
    ),
    _ => (icon: Icons.help_outline, color: Colors.white38),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = _typeStyle(clue.type);
    final hasImage = imageUrl != null && imageUrl!.isNotEmpty;
    return Semantics(
      container: true,
      label: clueSemanticsLabel(number, total, clue.text),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: style.color.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: style.color.withValues(alpha: 0.5),
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Icon(style.icon, size: 13, color: style.color),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Clue $number',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: style.color,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(clue.text, style: theme.textTheme.bodyMedium),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (hasImage)
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(12),
                  ),
                  child: Image.network(
                    imageUrl!,
                    height: 180,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Reveal clue button ────────────────────────────────────────────────────────

class _RevealClueButton extends StatelessWidget {
  const _RevealClueButton({
    required this.nextClueNumber,
    required this.onPressed,
  });

  final int nextClueNumber;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: FilledButton.tonal(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          minimumSize: const Size(double.infinity, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: Text('Reveal Clue $nextClueNumber'),
      ),
    );
  }
}

// ── Reveal answer button ───────────────────────────────────────────────────────

/// Shown when all 5 clues are revealed and the player hasn't solved it yet.
/// Tapping immediately ends the game as failed and shows the result overlay.
class _RevealAnswerButton extends StatelessWidget {
  const _RevealAnswerButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(double.infinity, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          foregroundColor: Theme.of(context).colorScheme.error,
          side: BorderSide(
            color: Theme.of(context).colorScheme.error.withValues(alpha: 0.5),
          ),
        ),
        child: const Text('Reveal Answer'),
      ),
    );
  }
}

// ── Heritage site search input (autocomplete) ─────────────────────────────────

/// Autocomplete guess input backed by the bundled UNESCO WHS dataset.
///
/// Suggestions open upward (above the keyboard). Selecting a site immediately
/// submits it as a guess — the autocomplete selection IS the confirmation.
///
/// Includes a region dropdown, starting on "All regions" (M371 H2: pre-setting
/// it to the answer's region gave the answer away), so the user can narrow
/// guesses to a UNESCO region.
class _HeritageSiteSearchInput extends StatefulWidget {
  const _HeritageSiteSearchInput({
    super.key,
    required this.sites,
    required this.shakeAnimation,
    required this.onSelected,
    this.searchIndex,
  });

  final List<WorldHeritageSite> sites;

  /// M372 (heritage_v2): accent/typo-tolerant search with aliases. Null keeps
  /// the M371 "name contains" search.
  final HeritageSearchIndex? searchIndex;
  final Animation<double> shakeAnimation;
  final void Function(WorldHeritageSite site) onSelected;

  @override
  State<_HeritageSiteSearchInput> createState() =>
      _HeritageSiteSearchInputState();
}

/// All UNESCO regions in display order, plus the "All regions" option.
const _kAllRegions = [
  null, // null = All regions
  'Africa',
  'Arab States',
  'Asia and the Pacific',
  'Europe and North America',
  'Latin America and the Caribbean',
];

/// Returns a shorter display label for a site name, truncating at common
/// UNESCO separators while preserving enough context to identify the site.
String _shortSiteName(String name) {
  if (name.length <= 45) return name;
  for (final sep in [', the ', ' — ', ': ', ' (']) {
    final idx = name.indexOf(sep);
    if (idx > 15) return name.substring(0, idx);
  }
  return '${name.substring(0, 45)}…';
}

class _HeritageSiteSearchInputState extends State<_HeritageSiteSearchInput> {
  Key _key = UniqueKey();

  /// Null = All regions (the default).
  String? _regionFilter;

  void _onSelected(HeritageSearchHit hit) {
    widget.onSelected(hit.site);
    setState(() => _key = UniqueKey());
  }

  Iterable<HeritageSearchHit> _options(String text) {
    final index = widget.searchIndex;
    if (index != null) {
      final region = _regionFilter;
      return index.search(
        text,
        where: region == null ? null : (s) => s.region == region,
      );
    }
    final q = normalizeForGuess(text);
    if (q.length < 2) return const Iterable.empty();
    return _filteredSites
        .where((s) => normalizeForGuess(s.name).contains(q))
        .take(8)
        .map(HeritageSearchHit.new);
  }

  /// Option title: M371 short name, or with heritage_v2 the alias label
  /// ("Machu Picchu · Historic Sanctuary of Machu Picchu").
  String _optionTitle(HeritageSearchHit hit) =>
      widget.searchIndex == null
          ? _shortSiteName(hit.site.name)
          : hit.alias == null
          ? _shortSiteName(stripHtmlTags(hit.site.name))
          : hit.label;

  List<WorldHeritageSite> get _filteredSites =>
      _regionFilter == null
          ? widget.sites
          : widget.sites.where((s) => s.region == _regionFilter).toList();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Region filter row
          Row(
            children: [
              const Icon(Icons.public, size: 16, color: Colors.grey),
              const SizedBox(width: 6),
              Expanded(
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String?>(
                    value: _regionFilter,
                    isDense: true,
                    isExpanded: true,
                    hint: const Text(
                      'All regions',
                      style: TextStyle(fontSize: 13),
                    ),
                    style: theme.textTheme.bodySmall,
                    items:
                        _kAllRegions
                            .map(
                              (r) => DropdownMenuItem<String?>(
                                value: r,
                                child: Text(
                                  r ?? 'All regions',
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                            )
                            .toList(),
                    onChanged: (r) {
                      setState(() {
                        _regionFilter = r;
                        _key = UniqueKey();
                      });
                    },
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          // Search autocomplete
          AnimatedBuilder(
            animation: widget.shakeAnimation,
            builder: (context, child) {
              final offset =
                  math.sin(widget.shakeAnimation.value * math.pi * 6) * 8;
              return Transform.translate(
                offset: Offset(offset, 0),
                child: child,
              );
            },
            child: Autocomplete<HeritageSearchHit>(
              key: _key,
              displayStringForOption: (h) => _shortSiteName(h.site.name),
              optionsViewOpenDirection: OptionsViewOpenDirection.up,
              optionsBuilder: (value) => _options(value.text),
              onSelected: _onSelected,
              fieldViewBuilder: (ctx, textCtrl, focusNode, onFieldSubmitted) {
                return Semantics(
                  label: "Guess today's World Heritage site",
                  child: TextField(
                    controller: textCtrl,
                    focusNode: focusNode,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Search World Heritage Sites…',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      prefixIcon: const Icon(Icons.search_rounded),
                    ),
                  ),
                );
              },
              optionsViewBuilder: (ctx, onSelected, options) {
                return Align(
                  alignment: Alignment.bottomLeft,
                  child: Material(
                    elevation: 6,
                    borderRadius: BorderRadius.circular(12),
                    child: ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      shrinkWrap: true,
                      itemCount: options.length,
                      itemBuilder: (_, i) {
                        final hit = options.elementAt(i);
                        final site = hit.site;
                        return ListTile(
                          dense: true,
                          leading: Text(
                            _flag(site.countryCode),
                            style: const TextStyle(fontSize: 20),
                          ),
                          title: Text(
                            _optionTitle(hit),
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => onSelected(hit),
                        );
                      },
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ── Hot/cold chip ─────────────────────────────────────────────────────────────

class _HotColdChip extends StatelessWidget {
  const _HotColdChip({super.key, required this.result, this.gentle = false});

  final GuessResult result;

  /// M361: the helpful line ("So close: 240 km north").
  final bool gentle;

  @override
  Widget build(BuildContext context) {
    final color = result.hotColdColor;
    return Semantics(
      container: true,
      liveRegion: true,
      label: hotColdSemanticsLabel(
        result.hotColdLabel,
        result.distanceKm,
        result.direction,
      ),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            border: Border.all(color: color.withValues(alpha: 0.5)),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(result.hotColdEmoji, style: const TextStyle(fontSize: 16)),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  gentle
                      ? gentleGuessLine(result.distanceKm, result.direction)
                      : '${result.hotColdLabel} — '
                          '${result.distanceKm.round()} km · '
                          'Travel ${result.direction}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Guess history ─────────────────────────────────────────────────────────────

class _GuessHistory extends StatelessWidget {
  const _GuessHistory({
    required this.guesses,
    this.gentle = false,
    this.scalable = false,
  });

  final List<String> guesses;

  /// M374 (heritage_v2): the row grows with Dynamic Type and reads as one
  /// "Your guesses: …" label.
  final bool scalable;

  /// M361: neutral chips, not error red.
  final bool gentle;

  @override
  Widget build(BuildContext context) {
    final row = SizedBox(
      height: scalable ? guessRowHeight(MediaQuery.textScalerOf(context)) : 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        children:
            guesses
                .map(
                  (g) => Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Chip(
                      label: Text(g, style: const TextStyle(fontSize: 12)),
                      backgroundColor:
                          gentle
                              ? Theme.of(
                                context,
                              ).colorScheme.surfaceContainerHigh
                              : Theme.of(context).colorScheme.errorContainer,
                      labelStyle: TextStyle(
                        color:
                            gentle
                                ? Theme.of(context).colorScheme.onSurfaceVariant
                                : Theme.of(
                                  context,
                                ).colorScheme.onErrorContainer,
                      ),
                      padding: EdgeInsets.zero,
                    ),
                  ),
                )
                .toList(),
      ),
    );
    if (!scalable) return row;
    return Semantics(
      container: true,
      label: guessHistorySemanticsLabel(guesses),
      excludeSemantics: true,
      child: row,
    );
  }
}

/// M374: the guess row's height for a text scale, so chips never clip at
/// the largest Dynamic Type size (44 at 1.0×).
double guessRowHeight(TextScaler scaler) => scaler.scale(12) * 1.5 + 26;

/// M374: "Your guesses: Petra, Angkor".
String guessHistorySemanticsLabel(List<String> guesses) =>
    'Your guesses: ${guesses.join(', ')}';

// ── Result overlay ────────────────────────────────────────────────────────────

class _ChallengeResultOverlay extends ConsumerStatefulWidget {
  const _ChallengeResultOverlay({
    required this.state,
    required this.solved,
    required this.isRestored,
  });

  final DailyChallengeState state;
  final bool solved;

  /// True when the game was already finished before this screen session started
  /// (user is returning to view results). Suppresses audio and confetti.
  final bool isRestored;

  @override
  ConsumerState<_ChallengeResultOverlay> createState() =>
      _ChallengeResultOverlayState();
}

class _ChallengeResultOverlayState
    extends ConsumerState<_ChallengeResultOverlay>
    with WidgetsBindingObserver {
  late final ConfettiController _confetti;
  // M373 (heritage_v2): tiered confetti replaces the flat 20 particles.
  late final ConfettiController _confettiSmall;
  late final ConfettiController _confettiLarge;
  late final bool _heritageV2;
  late final DraggableScrollableController _sheetCtrl;
  bool _freezeHapticDone = false;
  final _audio = ChallengeAudioService();

  @override
  void initState() {
    super.initState();
    _sheetCtrl = DraggableScrollableController();
    _confetti = ConfettiController(duration: const Duration(seconds: 3));
    _confettiSmall = ConfettiController(
      duration: const Duration(milliseconds: 1200),
    );
    _confettiLarge = ConfettiController(duration: const Duration(seconds: 3));
    _heritageV2 = ref.read(heritageV2Provider);
    WidgetsBinding.instance.addObserver(this);
    // Only play audio and confetti when the game was JUST finished this session.
    // On return visits the overlay appears silently so the user can review results.
    if (_heritageV2) {
      // M373: one celebration per result, by stars, via the queue.
      final celebrated = ref.read(heritageCelebratedDaysProvider);
      final day = widget.state.progress.date;
      if (!widget.isRestored && celebrated.add(day)) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _celebrate());
      }
    } else if (!widget.isRestored && ref.read(uxV3FlagsProvider).habit) {
      // M361: the celebration setting and Reduce Motion decide.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final cue = gentleResultCue(
          ref.read(celebrationModeProvider),
          solved: widget.solved,
          reduceMotion: MediaQuery.of(context).disableAnimations,
        );
        ref.read(challengeFeedbackProvider).result(cue, solved: widget.solved);
        if (cue.motion) _confetti.play();
      });
    } else if (!widget.isRestored) {
      _audio.preload().then((_) {
        if (!mounted) return;
        if (widget.solved) {
          _audio.playSolve();
        } else {
          _audio.playFail();
        }
      });
      if (widget.solved) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _confetti.play();
        });
      }
    }
  }

  int get _stars => HeritageScore.ofProgress(widget.state.progress);

  int get _cluesSeen => HeritageScore.cluesSeenOf(widget.state.progress);

  /// M373: 3★ moment, 1–2★ beat, miss nothing; the mode and Reduce Motion
  /// decide what plays (see [HeritageCelebrationPresenter]).
  Future<void> _celebrate() async {
    if (!mounted) return;
    final presenter = HeritageCelebrationPresenter(
      output: ref.read(heritageCelebrationOutputProvider),
      mode: ref.read(celebrationModeProvider),
      reduceMotion: MediaQuery.of(context).disableAnimations,
      onConfetti: (size) {
        if (!mounted) return;
        (size == HeritageConfetti.large ? _confettiLarge : _confettiSmall)
            .play();
      },
    );
    await celebrateHeritageResult(
      queue: ref.read(celebrationQueueProvider),
      presenter: presenter,
      stars: _stars,
      cluesSeen: _cluesSeen,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sheetCtrl.dispose();
    _confetti.dispose();
    _confettiSmall.dispose();
    _confettiLarge.dispose();
    _audio.dispose();
    super.dispose();
  }

  /// When the app returns from background (e.g. after sharing to Messages),
  /// snap the sheet back to its initial position. This recovers from a stuck
  /// drag state caused by iOS interrupting the gesture cycle when the system
  /// share sheet opens.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _sheetCtrl.isAttached) {
          // M374 (heritage_v2): Reduce Motion jumps instead.
          if (_heritageV2 && MediaQuery.of(context).disableAnimations) {
            _sheetCtrl.jumpTo(0.82);
            return;
          }
          _sheetCtrl.animateTo(
            0.82,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  void _goToSite() {
    final site = widget.state.site;
    ref.read(globeTargetProvider.notifier).state = (
      site.latitude,
      site.longitude,
    );
    ref.read(challengeSiteHighlightProvider.notifier).state = (
      site.latitude,
      site.longitude,
    );
    Navigator.of(context).pop();
  }

  /// M361: the image card (with the text version kept for messages).
  Future<void> _shareCard({int? streakDays}) async {
    final state = widget.state;
    final p = state.progress;
    final site = state.site;
    final sites = ref.read(allWhsSitesProvider).valueOrNull ?? const [];
    final colors = <Color>[];
    for (final g in p.guesses) {
      final n = normalizeForGuess(g);
      final match = sites.where((s) => normalizeForGuess(s.name) == n);
      if (match.isEmpty) {
        colors.add(const Color(0xFF8A9A98));
        continue;
      }
      final km = distanceKm(
        match.first.latitude,
        match.first.longitude,
        site.latitude,
        site.longitude,
      );
      colors.add(hotColdRating(km).color);
    }
    final data = HeritageCardData(
      challengeNumber: _challengeNumber(),
      dateLabel: DateFormat('d MMMM yyyy').format(DateTime.now()),
      solved: widget.solved,
      cluesUsed: (p.solvedAtClue ?? p.cluesRevealed).clamp(1, 5),
      guessColors: colors,
      streakDays: streakDays,
      stars: _heritageV2 ? _stars : null,
    );
    await showGameShareSheet(
      context,
      painter: HeritageCardPainter(data),
      text: heritageShareText(
        challengeNumber: _challengeNumber(),
        date: DateTime.now(),
        clueCount: p.solvedAtClue ?? p.cluesRevealed,
        streakDays: streakDays,
        stars: _heritageV2 ? _stars : null,
      ),
      title: heritageShareSheetTitle(v2: _heritageV2),
    );
    if (mounted) setState(() {});
  }

  /// M371 H6: from the local date, like the puzzle itself.
  static int _challengeNumber() => heritagePuzzleNumber(DateTime.now());

  Future<void> _learnMore() async {
    try {
      await launchUrl(
        heritageLearnMoreUri(widget.state.site.siteId),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      // No browser: nothing to do.
    }
  }

  Future<void> _share() async {
    final p = widget.state.progress;
    final clueCount = p.solvedAtClue ?? p.cluesRevealed;
    final date = DateFormat('d MMMM yyyy').format(DateTime.now());
    final challengeNumber = _challengeNumber();
    final grid = List.generate(5, (i) => i < clueCount ? '⬛' : '⬜').join();
    final text =
        _heritageV2
            ? heritageShareText(
              challengeNumber: challengeNumber,
              date: DateTime.now(),
              clueCount: clueCount,
              stars: _stars,
            )
            : 'Roavvy Daily #$challengeNumber — $date\n$grid';

    // iOS 16+ requires a non-empty sourceRect even on iPhone because
    // UIActivityViewController always has a non-null popoverPresentationController.
    // share_plus explicitly returns an error when origin is CGRectZero.
    // We use the overlay widget's own bounds — position is irrelevant on iPhone
    // (it shows a bottom sheet regardless of the rect).
    final box = context.findRenderObject() as RenderBox?;
    final origin =
        box != null ? box.localToGlobal(Offset.zero) & box.size : null;

    try {
      await Share.share(text, sharePositionOrigin: origin);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open share sheet')),
        );
      }
    }

    // Force a rebuild after the share sheet dismisses. UIActivityViewController's
    // presentation/dismissal lifecycle sends pointer-cancel events to Flutter,
    // which can leave DraggableScrollableSheet's gesture recognizer in a stuck
    // state. A setState forces the sheet controller to re-sync.
    if (mounted) setState(() {});
  }

  /// XP today's play really earned (0 when capped or already awarded).
  int _awardedXp() {
    final a = ref.watch(heritageAwardedXpProvider);
    return a != null && a.date == widget.state.progress.date ? a.xp : 0;
  }

  Widget _tierConfetti(
    ConfettiController ctrl, {
    required int particles,
    required double maxForce,
  }) => Positioned(
    top: 0,
    left: 0,
    right: 0,
    child: Align(
      alignment: Alignment.topCenter,
      child: ConfettiWidget(
        confettiController: ctrl,
        blastDirectionality: BlastDirectionality.explosive,
        numberOfParticles: particles,
        maxBlastForce: maxForce,
        minBlastForce: 6,
        emissionFrequency: 0.05,
        gravity: 0.3,
        colors: const [
          kHeritageStarGold,
          Color(0xFF0F9D8A),
          Colors.white,
          Colors.orange,
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final site = state.site;
    final progress = state.progress;
    final theme = Theme.of(context);
    final clueCount = progress.solvedAtClue ?? progress.cluesRevealed;
    final guessCount = progress.guesses.length;
    final flag = _flag(site.countryCode);
    final country = kCountryNames[site.countryCode] ?? site.countryCode;
    // M359 (ux_v3_habit): playing counts, solved or not.
    final habitOn = ref.watch(uxV3FlagsProvider).habit;
    // M377: practice never shows or changes the streak.
    final practice = ref.watch(challengePracticeDateProvider) != null;
    final habit =
        habitOn && !practice
            ? ref.watch(challengeAggregateProvider).valueOrNull?.habit
            : null;
    if (habit != null &&
        habit.freezeKeptStreak &&
        !widget.isRestored &&
        !_freezeHapticDone) {
      _freezeHapticDone = true;
      freezeUsedHaptic(ref);
    }

    return Stack(
      alignment: Alignment.topCenter,
      children: [
        // Blurred backdrop
        Positioned.fill(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
            child: Container(color: Colors.black54),
          ),
        ),
        // Confetti falls from top center (solved only).
        if (widget.solved && _heritageV2) ...[
          _tierConfetti(_confettiSmall, particles: 12, maxForce: 12),
          _tierConfetti(_confettiLarge, particles: 60, maxForce: 24),
        ],
        if (widget.solved && !_heritageV2)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Align(
              alignment: Alignment.topCenter,
              child: ConfettiWidget(
                confettiController: _confetti,
                blastDirectionality: BlastDirectionality.directional,
                blastDirection: math.pi / 2, // straight down
                numberOfParticles: 20,
                maxBlastForce: 18,
                minBlastForce: 6,
                emissionFrequency: 0.04,
                gravity: 0.3,
                colors: const [
                  Colors.amber,
                  Colors.green,
                  Colors.blue,
                  Colors.pink,
                  Colors.purple,
                ],
              ),
            ),
          ),
        // Content sheet
        Positioned.fill(
          child: DraggableScrollableSheet(
            controller: _sheetCtrl,
            initialChildSize: 0.82,
            minChildSize: 0.5,
            maxChildSize: 0.95,
            builder:
                (ctx, scrollCtrl) => Container(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                  ),
                  child: ListView(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
                    children: [
                      // Drag handle — always shown at top so scrollability is clear.
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          margin: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.outlineVariant,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      // ── Hero image ────────────────────────────────────────────
                      if (!_heritageV2 &&
                          site.imageUrl != null &&
                          site.imageUrl!.isNotEmpty) ...[
                        _RevealHeroImage(imageUrl: site.imageUrl!),
                        const SizedBox(height: 16),
                      ],
                      // Solve / fail header
                      if (_heritageV2) ...[
                        HeritageResultHeader(
                          stars: _stars,
                          cluesSeen: _cluesSeen,
                          siteName: site.name,
                          animate: !widget.isRestored,
                        ),
                        // M374: the learning card — photo, one memorable
                        // line, why it's World Heritage, facts, Learn more.
                        const SizedBox(height: 16),
                        HeritageLearningCard(
                          site: site,
                          countryLabel: '$flag $country',
                          hook: state.challenge.hook,
                          onLearnMore: _learnMore,
                        ),
                      ] else ...[
                        Text(
                          widget.solved
                              ? '✅ Solved!'
                              : habitOn
                              ? failedDayCopy(site.name)
                              : '❌ Better luck tomorrow',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color:
                                widget.solved || habitOn
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.error,
                          ),
                        ),
                        const SizedBox(height: 16),
                        // Site name
                        Text(
                          site.name,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        // Country
                        Text(
                          '$flag $country',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 16),
                        // Metadata chips
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            _MetaChip(label: site.inscriptionYear.toString()),
                            _MetaChip(label: _capitalise(site.category)),
                            _MetaChip(label: site.region),
                            if (site.criteria.isNotEmpty)
                              _MetaChip(
                                label: site.criteria
                                    .map((c) => 'Criterion $c')
                                    .join(' · '),
                              ),
                          ],
                        ),
                        if (site.shortDescription != null) ...[
                          const SizedBox(height: 16),
                          Text(
                            site.shortDescription!,
                            style: theme.textTheme.bodyMedium,
                          ),
                        ],
                      ],
                      const SizedBox(height: 20),
                      // Score summary (M373: the stars say it)
                      if (widget.solved && !_heritageV2) ...[
                        Text(
                          'Solved in $clueCount clue${clueCount == 1 ? '' : 's'}',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (guessCount > 0)
                          Text(
                            '$guessCount wrong guess${guessCount == 1 ? '' : 'es'}',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                      const SizedBox(height: 12),
                      // Clue grid
                      if (!_heritageV2)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(5, (i) {
                            final revealed = i < clueCount;
                            return Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                              ),
                              child: Icon(
                                revealed
                                    ? Icons.square_rounded
                                    : Icons.square_outlined,
                                size: 24,
                                color:
                                    revealed
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.outline,
                              ),
                            );
                          }),
                        ),
                      if (habit != null) ...[
                        const SizedBox(height: 20),
                        HabitStreakPanel(streak: habit),
                      ],
                      if (habitOn && !practice && !widget.isRestored) ...[
                        const SizedBox(height: 12),
                        const HeritageReminderOptIn(),
                      ],
                      if (practice) ...[
                        const SizedBox(height: 16),
                        const PracticeResultNote(),
                      ],
                      // M373: the closing beat, then one next step.
                      if (_heritageV2) ...[
                        const SizedBox(height: 16),
                        HeritageClosingBeat(xp: _awardedXp(), habit: habit),
                        // M375: the passport stamp lands.
                        const SizedBox(height: 16),
                        HeritagePassportStampSection(
                          site: site,
                          date: progress.date,
                          stars: _stars,
                          solved: widget.solved,
                          animate: !widget.isRestored,
                        ),
                      ],
                      const SizedBox(height: 24),
                      if (habitOn) ...[
                        // M361: one next step, then Share and Learn more.
                        FilledButton.icon(
                          key: const Key('challenge-see-on-map'),
                          onPressed:
                              () => openMapAt(
                                context,
                                ref.read,
                                lat: site.latitude,
                                lng: site.longitude,
                              ),
                          icon: const Icon(Icons.public),
                          label: Text(seeOnMapLabel(country)),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(double.infinity, 48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                        // M377: a practice day has no share card (it would
                        // carry today's puzzle number).
                        if (!practice) const SizedBox(height: 8),
                        if (!practice)
                          OutlinedButton.icon(
                            key: const Key('challenge-share'),
                            onPressed:
                                () => _shareCard(streakDays: habit?.current),
                            icon: const Icon(Icons.ios_share),
                            label: const Text('Share'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(double.infinity, 48),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        // M374: with heritage_v2 Learn more lives in the
                        // learning card.
                        if (!_heritageV2)
                          Center(
                            child: TextButton(
                              key: const Key('challenge-learn-more'),
                              onPressed: _learnMore,
                              child: const Text('Learn more'),
                            ),
                          ),
                      ] else ...[
                        // Go to site
                        FilledButton.icon(
                          onPressed: _goToSite,
                          icon: const Icon(Icons.public),
                          label: const Text('Go to site on globe'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(double.infinity, 48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                        if (!practice) const SizedBox(height: 8),
                        if (!practice)
                          OutlinedButton.icon(
                            onPressed: _share,
                            icon: const Icon(Icons.share),
                            label: const Text('Share result'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(double.infinity, 48),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                      ],
                      if (_heritageV2 && !practice) ...[
                        const SizedBox(height: 16),
                        HeritageNextSiteCountdown(
                          nextRegion: state.challenge.nextRegion,
                        ),
                        const SizedBox(height: 8),
                      ],
                      // View stats
                      Center(
                        child: TextButton(
                          onPressed:
                              () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const ChallengeStatsScreen(),
                                ),
                              ),
                          child: const Text('View Stats'),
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

// ── Reveal hero image ─────────────────────────────────────────────────────────

/// Wikipedia hero image shown at the top of the result overlay when available.
class _RevealHeroImage extends StatelessWidget {
  const _RevealHeroImage({required this.imageUrl});

  final String imageUrl;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 180,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.network(
                  imageUrl,
                  fit: BoxFit.cover,
                  errorBuilder:
                      (_, __, ___) => Container(
                        color:
                            Theme.of(context).colorScheme.surfaceContainerHigh,
                        child: Icon(
                          Icons.landscape_outlined,
                          color: Theme.of(context).colorScheme.outline,
                          size: 40,
                        ),
                      ),
                ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.4),
                        ],
                        stops: const [0.5, 1.0],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '© Wikipedia / CC BY-SA',
          style: const TextStyle(color: Colors.white38, fontSize: 10),
        ),
      ],
    );
  }
}

// ── Small supporting widgets ──────────────────────────────────────────────────

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

// ── Helpers ───────────────────────────────────────────────────────────────────

String _flag(String code) {
  if (code.length != 2) return '';
  const base = 0x1F1E6;
  return String.fromCharCode(base + code.codeUnitAt(0) - 65) +
      String.fromCharCode(base + code.codeUnitAt(1) - 65);
}

String _capitalise(String s) =>
    s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';
