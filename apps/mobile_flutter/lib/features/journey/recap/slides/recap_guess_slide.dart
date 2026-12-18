import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../model/year_in_travel.dart';
import '../recap_analytics.dart';
import '../recap_beat.dart';
import '../recap_choices_store.dart';
import '../recap_player.dart' show RecapSlideHandle;
import '../recap_theme.dart';

/// How the guess slide reacts to an answer. Always kind.
enum RecapGuessReaction {
  spotOn,
  moreThanThought,
  plentyLeft,
  close;

  /// Exact → "Spot on!"; under by more than 2 → "More than you thought!";
  /// over by more than 2 → "Plenty of road left"; else "Close!".
  static RecapGuessReaction of({required int guess, required int actual}) {
    if (guess == actual) return spotOn;
    if (actual - guess > 2) return moreThanThought;
    if (guess - actual > 2) return plentyLeft;
    return close;
  }

  String get copy => switch (this) {
    spotOn => 'Spot on!',
    moreThanThought => 'More than you thought!',
    plentyLeft => 'Plenty of road left',
    close => 'Close!',
  };
}

/// The slider's top value: max(20, 2 × actual).
int recapGuessMax(int actual) => math.max(20, 2 * actual);

/// "How many countries do you think you visited this year?" (M349): a
/// slider, Lock it in, then the real number counts up (medium haptic on the
/// reveal in Full) with a kind reaction. Night navy ground. Skip is the
/// player's Next button, always there.
class RecapGuessSlide extends ConsumerStatefulWidget {
  const RecapGuessSlide({super.key, required this.data, required this.handle});

  final YearInTravelData data;
  final RecapSlideHandle handle;

  @override
  ConsumerState<RecapGuessSlide> createState() => _RecapGuessSlideState();
}

class _RecapGuessSlideState extends ConsumerState<RecapGuessSlide> {
  late final int _max = recapGuessMax(widget.data.countryCount);
  double? _value;
  int? _locked;

  int get _actual => widget.data.countryCount;

  void _lock() {
    final guess = (_value ?? _initial).round();
    setState(() => _locked = guess);
    unawaited(
      ref.read(recapChoicesProvider(widget.data.year).notifier).setGuess(guess),
    );
    unawaited(
      ref
          .read(recapAnalyticsProvider)
          .recapGuess(RecapGuessDelta.of(guess: guess, actual: _actual)),
    );
  }

  double get _initial {
    final stored =
        ref.read(recapChoicesProvider(widget.data.year)).valueOrNull?.guess;
    return (stored ?? (_max / 4).round()).clamp(0, _max).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final locked = _locked;
    return DecoratedBox(
      key: const Key('recap_guess_slide'),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [RecapColors.navyLift, RecapColors.navy],
        ),
      ),
      child: SizedBox.expand(
        child: Padding(
          padding: const EdgeInsets.all(RecapType.margin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'GUESS',
                style: TextStyle(
                  color: RecapColors.gold,
                  fontSize: RecapType.label,
                  fontWeight: FontWeight.w700,
                  letterSpacing: RecapType.label * RecapType.labelTracking,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'How many countries do you think you visited this year?',
                style: const TextStyle(
                  color: RecapColors.white,
                  fontFamily: RecapType.display,
                  fontSize: RecapType.heading,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 32),
              if (locked == null) _ask() else _reveal(locked),
            ],
          ),
        ),
      ),
    );
  }

  Widget _ask() {
    final v = _value ?? _initial;
    // Absorbs taps so fiddling with the slider never skips the slide.
    return GestureDetector(
      onTap: () {},
      behavior: HitTestBehavior.opaque,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${v.round()}',
            key: const Key('recap_guess_value'),
            style: const TextStyle(
              color: RecapColors.white,
              fontFamily: RecapType.display,
              fontSize: RecapType.heroMin,
            ),
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: RecapColors.gold,
              thumbColor: RecapColors.gold,
              inactiveTrackColor: RecapColors.tile,
            ),
            child: Slider(
              key: const Key('recap_guess_slider'),
              value: v,
              max: _max.toDouble(),
              divisions: _max,
              label: '${v.round()}',
              semanticFormatterCallback: (x) => '${x.round()} countries',
              onChanged: (x) => setState(() => _value = x),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('recap_guess_lock'),
            style: FilledButton.styleFrom(
              backgroundColor: RecapColors.gold,
              foregroundColor: RecapColors.navy,
            ),
            onPressed: _lock,
            child: const Text('Lock it in'),
          ),
        ],
      ),
    );
  }

  Widget _reveal(int guess) {
    final reaction = RecapGuessReaction.of(guess: guess, actual: _actual);
    return RecapBeat(
      kind: RecapBeatKind.countUp,
      event: RecapBeatEvent.guessReveal,
      builder:
          (context, t) => GestureDetector(
            onTap: () {},
            behavior: HitTestBehavior.opaque,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'You guessed $guess. You went to',
                  style: const TextStyle(
                    color: RecapColors.soft,
                    fontSize: RecapType.bodyLarge,
                  ),
                ),
                Text(
                  '${recapCountAt(_actual, t)}',
                  key: const Key('recap_guess_actual'),
                  style: const TextStyle(
                    color: RecapColors.white,
                    fontFamily: RecapType.display,
                    fontSize: RecapType.heroMax,
                  ),
                ),
                AnimatedOpacity(
                  opacity: t >= 1 ? 1 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        reaction.copy,
                        key: const Key('recap_guess_reaction'),
                        style: const TextStyle(
                          color: RecapColors.gold,
                          fontSize: RecapType.heading,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        key: const Key('recap_guess_continue'),
                        style: FilledButton.styleFrom(
                          backgroundColor: RecapColors.gold,
                          foregroundColor: RecapColors.navy,
                        ),
                        onPressed: t >= 1 ? widget.handle.complete : null,
                        child: const Text('Continue'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
    );
  }
}
