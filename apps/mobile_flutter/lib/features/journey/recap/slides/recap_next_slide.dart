import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../../../../core/app_tab.dart';
import '../../../../core/notification_service.dart';
import '../../journey_providers.dart' show journeyGoalsProvider;
import '../../model/goal_copy.dart';
import '../../model/year_in_travel.dart';
import '../../quokka_guide.dart';
import '../../seasons_providers.dart';
import '../../year_in_travel_providers.dart' show yearInTravelClockProvider;
import '../recap_player.dart' show RecapSlideHandle;
import '../recap_season.dart';
import '../recap_theme.dart';

/// The one-tap targets for next year's travel-season goal (M340).
const kRecapGoalTargets = [1, 3, 5];

/// The top next goal from `NextGoalEngine` (the Journey next node's), or
/// null when it is not available.
final recapTopNextGoalProvider = Provider<NextGoal?>((ref) {
  try {
    final goals = ref.watch(journeyGoalsProvider);
    return goals.isEmpty ? null : goals.first;
  } catch (_) {
    return null;
  }
});

/// Whether the Quokka guide line shows (M337 guide on, not hidden).
final recapQuokkaShownProvider = Provider<bool>((ref) {
  try {
    if (!ref.watch(quokkaExperimentOnProvider)) return false;
    return ref.watch(quokkaGuideHiddenProvider) == false;
  } catch (_) {
    return false;
  }
});

/// Switches the app to the Journey tab (behind the recap, so closing the
/// recap lands there). Swappable in tests.
typedef RecapOpenJourney = void Function();

void _openJourneyTab() =>
    NotificationService.instance.pendingTab.value = AppTab.journey;

/// The Next slide (M351, ADR-198 rule 7), on the sunrise ground with navy
/// text: "Make {year} yours." with the travel-season goal picker (1, 3 or 5
/// new places), the top next goal and the Quokka's line.
///
/// It waits for input: "Set goal" saves the goal to the M340 store, puts
/// Journey (goal at the top) behind the recap and moves on; Skip in the
/// player moves on without saving.
class RecapNextSlide extends ConsumerStatefulWidget {
  const RecapNextSlide({
    super.key,
    required this.data,
    required this.handle,
    this.openJourney = _openJourneyTab,
  });

  final YearInTravelData data;
  final RecapSlideHandle handle;
  final RecapOpenJourney openJourney;

  @override
  ConsumerState<RecapNextSlide> createState() => _RecapNextSlideState();
}

class _RecapNextSlideState extends ConsumerState<RecapNextSlide> {
  int _target = 3;
  bool _saving = false;
  bool _saved = false;

  late final int _goalYear = recapNextGoalYear(
    widget.data.year,
    ref.read(yearInTravelClockProvider)(),
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final goal = await ref.read(seasonGoalStoreProvider).loadGoal();
      if (!mounted || goal == null || goal.year != _goalYear) return;
      setState(() => _target = goal.targetNewCountries);
    } catch (_) {}
  }

  Future<void> _setGoal() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(seasonGoalStoreProvider)
          .setGoal(SeasonGoal(year: _goalYear, targetNewCountries: _target));
      ref.invalidate(seasonGoalProvider);
      if (!mounted) return;
      setState(() => _saved = true);
      widget.openJourney();
      widget.handle.complete();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('Could not save your goal.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const navy = RecapColors.navy;
    final goal = ref.watch(recapTopNextGoalProvider);
    final quokka = ref.watch(recapQuokkaShownProvider);
    final hint = quokkaHint(goal, mood: QuokkaGuideMood.point);
    final label = TextStyle(
      color: navy,
      fontSize: 13,
      fontWeight: FontWeight.w700,
      letterSpacing: 13 * 0.14,
    );

    return DecoratedBox(
      key: const Key('recap_next_slide'),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [RecapColors.sunriseA, RecapColors.sunriseB],
        ),
      ),
      child: SizedBox.expand(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('LOOKING AHEAD', style: label),
              const SizedBox(height: 12),
              Text(
                'Make $_goalYear yours.',
                style: const TextStyle(
                  color: navy,
                  fontFamily: 'ArchivoBlack',
                  fontSize: 36,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 24),
              Text('NEW PLACES IN $_goalYear', style: label),
              const SizedBox(height: 10),
              Row(
                children: [
                  for (final n in kRecapGoalTargets) ...[
                    if (n != kRecapGoalTargets.first) const SizedBox(width: 10),
                    Expanded(child: _targetButton(n)),
                  ],
                ],
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const Key('recap_next_set_goal'),
                  style: FilledButton.styleFrom(
                    backgroundColor: navy,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: _saving || _saved ? null : _setGoal,
                  child: Text(_saved ? 'Goal set' : 'Set goal'),
                ),
              ),
              if (goal != null) ...[
                const SizedBox(height: 24),
                Text('NEXT UP', style: label),
                const SizedBox(height: 6),
                Text(
                  goalLabel(goal),
                  key: const Key('recap_next_goal'),
                  style: const TextStyle(
                    color: navy,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              if (quokka) ...[
                const SizedBox(height: 20),
                Row(
                  key: const Key('recap_next_quokka'),
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    ExcludeSemantics(
                      child: Image.asset(
                        'assets/mascot/quokka_point.png',
                        width: 64,
                        height: 64,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const SizedBox(width: 64),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          hint,
                          style: const TextStyle(
                            color: navy,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _targetButton(int n) {
    final selected = n == _target;
    return Semantics(
      selected: selected,
      button: true,
      label: '$n new ${n == 1 ? 'place' : 'places'}',
      excludeSemantics: true,
      child: Material(
        color: selected
            ? RecapColors.navy
            : Colors.white.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          key: Key('recap_next_target_$n'),
          borderRadius: BorderRadius.circular(14),
          onTap: _saved ? null : () => setState(() => _target = n),
          child: SizedBox(
            height: 56,
            child: Center(
              child: Text(
                '$n',
                style: TextStyle(
                  color: selected ? Colors.white : RecapColors.navy,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
