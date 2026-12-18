import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/experiments/experiment_service.dart';
import 'package:shared_models/shared_models.dart';

void main() {
  group('ExperimentAssignments.fromValues', () {
    test('missing values are the defaults (current behaviour)', () {
      final a = ExperimentAssignments.fromValues();
      expect(a, const ExperimentAssignments());
      expect(a.celebrationTiers, CelebrationTiersVariant.beatsAndMoments);
      expect(a.nextGoalRanking, NextGoalRanking.reachableFirst);
      expect(a.quokka, QuokkaVariant.on);
    });

    test('parses every variant, ignoring case and spaces', () {
      final a = ExperimentAssignments.fromValues(
        celebrationTiers: ' Milestone_Only ',
        nextGoalRanking: 'closest_first',
        quokka: 'OFF',
      );
      expect(a.celebrationTiers, CelebrationTiersVariant.milestoneOnly);
      expect(a.nextGoalRanking, NextGoalRanking.closestFirst);
      expect(a.quokka, QuokkaVariant.off);

      final b = ExperimentAssignments.fromValues(
        celebrationTiers: 'beats_and_moments',
        nextGoalRanking: 'reachable_first',
        quokka: 'on',
      );
      expect(b, const ExperimentAssignments());
    });

    test('unknown or empty values fall back per experiment', () {
      final a = ExperimentAssignments.fromValues(
        celebrationTiers: '',
        nextGoalRanking: 'random',
        quokka: 'off',
      );
      expect(a.celebrationTiers, CelebrationTiersVariant.beatsAndMoments);
      expect(a.nextGoalRanking, NextGoalRanking.reachableFirst);
      expect(a.quokka, QuokkaVariant.off);
    });

    test('user properties name each variant by its key', () {
      expect(
        ExperimentAssignments.fromValues(
          celebrationTiers: 'milestone_only',
        ).userProperties,
        {
          'exp_celebration_tiers': 'milestone_only',
          'exp_next_goal_ranking': 'reachable_first',
          'exp_quokka': 'on',
          'exp_recap_guess': 'on',
          'exp_recap_slide_ms': 'control',
        },
      );
    });

    test('Remote Config defaults are the current behaviour', () {
      expect(kExperimentRemoteConfigDefaults, {
        kExpCelebrationTiersKey: 'beats_and_moments',
        kExpNextGoalRankingKey: 'reachable_first',
        kExpQuokkaKey: 'on',
        kExpRecapGuessKey: 'on',
        kExpRecapSlideMsKey: 'control',
      });
      expect(
        ExperimentAssignments.fromValues(
          celebrationTiers:
              kExperimentRemoteConfigDefaults[kExpCelebrationTiersKey]
                  as String,
          nextGoalRanking:
              kExperimentRemoteConfigDefaults[kExpNextGoalRankingKey] as String,
          quokka: kExperimentRemoteConfigDefaults[kExpQuokkaKey] as String,
          recapGuess:
              kExperimentRemoteConfigDefaults[kExpRecapGuessKey] as String,
          recapSlideMs:
              kExperimentRemoteConfigDefaults[kExpRecapSlideMsKey] as String,
        ),
        const ExperimentAssignments(),
      );
    });
  });

  group('ExperimentService', () {
    test('reads the three keys', () {
      final values = {
        kExpCelebrationTiersKey: 'milestone_only',
        kExpNextGoalRankingKey: 'closest_first',
        kExpQuokkaKey: 'off',
      };
      final a = ExperimentService(getString: (k) => values[k] ?? '').read();
      expect(a.celebrationTiers, CelebrationTiersVariant.milestoneOnly);
      expect(a.nextGoalRanking, NextGoalRanking.closestFirst);
      expect(a.quokka, QuokkaVariant.off);
    });

    test('a failing read gives the defaults', () {
      final a = ExperimentService(getString: (_) => throw StateError('no rc'));
      expect(a.read(), const ExperimentAssignments());
    });

    test('without Firebase the provider gives the defaults', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(
        c.read(experimentAssignmentsProvider),
        const ExperimentAssignments(),
      );
    });
  });
}
