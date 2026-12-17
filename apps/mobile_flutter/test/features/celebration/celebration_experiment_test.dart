import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/experiments/experiment_service.dart';
import 'package:mobile_flutter/features/celebration/celebration_event.dart';
import 'package:mobile_flutter/features/celebration/celebration_queue.dart';
import 'package:mobile_flutter/features/celebration/celebration_rules.dart';

// M343 `exp_celebration_tiers`.

final _events = [
  CelebrationEvent.newTrips(['t1', 't2']),
  CelebrationEvent.newCountries(
    codes: ['FR', 'JP'],
    countBefore: 8,
    countAfter: 10,
    newContinents: ['Asia'],
  ),
  CelebrationEvent.achievementUnlocked(['countries_10']),
  CelebrationEvent.levelUp(level: 3, levelLabel: 'Explorer'),
  CelebrationEvent.recordSet(recordId: 'longest', title: 'Longest trip'),
];

ProviderContainer _container(CelebrationTiersVariant v) {
  final c = ProviderContainer(
    overrides: [
      experimentAssignmentsProvider.overrideWithValue(
        ExperimentAssignments(celebrationTiers: v),
      ),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  test('beats_and_moments (default) plays beats and every moment kind', () {
    final rules = _container(
      CelebrationTiersVariant.beatsAndMoments,
    ).read(celebrationTierRulesProvider);
    expect(rules.milestoneOnly, isFalse);
    final seq = planCelebrations(_events, rules: rules);
    expect(seq.beats, isNotEmpty);
    expect(seq.moments.map((m) => m.kind), [
      CelebrationMomentKind.countryCount,
      CelebrationMomentKind.newContinent,
      CelebrationMomentKind.levelUp,
    ]);
    expect(seq.summary.map((m) => m.kind), [CelebrationMomentKind.record]);
  });

  test('default provider rules equal the pre-M343 defaults', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final rules = c.read(celebrationTierRulesProvider);
    expect(rules.milestoneOnly, isFalse);
    final a = planCelebrations(_events, rules: rules);
    final b = planCelebrations(_events, rules: const CelebrationTierRules());
    expect(a.beats.length, b.beats.length);
    expect(a.moments.map((m) => m.kind), b.moments.map((m) => m.kind));
    expect(a.summary.length, b.summary.length);
  });

  test('milestone_only plays only the country-count milestone', () {
    final rules = _container(
      CelebrationTiersVariant.milestoneOnly,
    ).read(celebrationTierRulesProvider);
    expect(rules.milestoneOnly, isTrue);
    final seq = planCelebrations(_events, rules: rules, offerCommerce: true);
    expect(seq.beats, isEmpty);
    expect(seq.moments.map((m) => m.kind), [
      CelebrationMomentKind.countryCount,
    ]);
    expect(seq.moments.single.number, '10');
    expect(seq.summary, isEmpty);
    // Commerce keeps its own gates; the experiment does not touch it.
    expect(seq.offerCommerce, isTrue);
  });

  test('milestone_only with no milestone crossed plays nothing', () {
    final seq = planCelebrations([
      CelebrationEvent.newTrips(['t1']),
      CelebrationEvent.newCountries(
        codes: ['FR'],
        countBefore: 1,
        countAfter: 2,
      ),
    ], rules: const CelebrationTierRules(milestoneOnly: true));
    expect(seq.beats, isEmpty);
    expect(seq.moments, isEmpty);
    expect(seq.summary, isEmpty);
  });
}
