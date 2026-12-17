import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/analytics/app_analytics.dart';
import 'package:mobile_flutter/features/celebration/celebration_event.dart';
import 'package:mobile_flutter/features/celebration/celebration_mode.dart';
import 'package:mobile_flutter/features/celebration/celebration_queue.dart';
import 'package:mobile_flutter/features/celebration/celebration_rules.dart';
import 'package:mobile_flutter/features/celebration/scan_celebration_events.dart';
import 'package:mobile_flutter/features/world_leap/application/world_leap_analytics_service.dart'
    show IAnalyticsLogger;
import 'package:shared_models/shared_models.dart';

class _Log implements IAnalyticsLogger {
  final events = <String>[];
  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async =>
      events.add('$name:${parameters['tier']}');
}

class _Presenter implements CelebrationPresenter {
  _Presenter({this.skipAt});

  /// Index of the moment on which the user taps "skip".
  final int? skipAt;
  final calls = <String>[];

  @override
  Future<void> showBeats(List<CelebrationBeat> beats) async =>
      calls.add('beats:${beats.length}');

  @override
  Future<MomentOutcome> showMoment(
    CelebrationMoment moment, {
    bool still = false,
  }) async {
    final i = calls.where((c) => c.startsWith('moment')).length;
    calls.add('moment:${moment.kind.name}${still ? ':still' : ''}');
    return i == skipAt ? MomentOutcome.skipAll : MomentOutcome.next;
  }

  @override
  Future<MomentOutcome> showSummary(List<CelebrationMoment> moments) async {
    calls.add('summary:${moments.length}');
    return MomentOutcome.next;
  }

  @override
  Future<void> showCommerce() async => calls.add('commerce');
}

const _rules = CelebrationTierRules();

/// A big scan: 3 → 11 countries over two new continents, a level-up, a
/// record and a surprise badge.
List<CelebrationEvent> _bigScan() => buildScanCelebrationEvents(
  previousCodes: const ['GB', 'FR', 'DE'],
  newCodes: const ['JP', 'TH', 'VN', 'BR', 'AR', 'CL', 'PE', 'ES'],
  newTripIds: const ['t1', 't2'],
  newAchievementIds: const ['countries_10'],
  levelUp: (level: 3, label: 'Navigator'),
  rewards: JourneyRewardsDiff(
    newRecords: [
      PersonalRecord(
        id: PersonalRecordIds.longestTrip,
        value: 14,
        setAt: DateTime.utc(2026, 5),
      ),
    ],
    newSurprises: [
      SurpriseUnlock(
        badgeId: SurpriseBadgeIds.islandHopper,
        unlockedAt: DateTime.utc(2026, 5),
        tripIds: const ['t1'],
      ),
    ],
  ),
);

void main() {
  group('planCelebrations', () {
    test('merges one scan into beats, 3 moments by importance, a summary', () {
      final seq = planCelebrations(
        _bigScan(),
        rules: _rules,
        offerCommerce: true,
      );
      // Trips, countries, achievement and the surprise badge are beats.
      expect(seq.beats.map((b) => b.event.type), [
        CelebrationEventType.newTrips,
        CelebrationEventType.newCountries,
        CelebrationEventType.achievementUnlocked,
        CelebrationEventType.surpriseBadge,
      ]);
      expect(seq.moments.map((m) => m.kind), [
        CelebrationMomentKind.countryCount,
        CelebrationMomentKind.newContinent,
        CelebrationMomentKind.newContinent,
      ]);
      expect(seq.moments.first.number, '10');
      expect(seq.moments[1].headline, 'NEW CONTINENT · ASIA');
      expect(seq.moments[2].headline, 'NEW CONTINENT · SOUTH AMERICA');
      expect(seq.summary.map((m) => m.kind), [
        CelebrationMomentKind.levelUp,
        CelebrationMomentKind.record,
      ]);
      expect(seq.offerCommerce, isTrue);
    });

    test('a routine scan is beats only', () {
      final seq = planCelebrations(
        buildScanCelebrationEvents(
          previousCodes: const ['GB', 'FR'],
          newCodes: const ['DE'],
          newTripIds: const ['t1'],
        ),
        rules: _rules,
      );
      expect(seq.beats, hasLength(2));
      expect(seq.moments, isEmpty);
      expect(seq.summary, isEmpty);
    });

    test('crossing several thresholds celebrates only the highest', () {
      expect(_rules.crossedThreshold(0, 30), 25);
      expect(_rules.crossedThreshold(4, 5), 5);
      expect(_rules.crossedThreshold(5, 9), isNull);
      expect(_rules.crossedThreshold(149, 150), 150);
    });

    test('Remote Config rules: thresholds, cap and tiers are overridable', () {
      final rules = CelebrationTierRules.fromValues(
        thresholds: '8, 3',
        maxMoments: 1,
        continentIsMoment: false,
        surpriseIsMoment: true,
      );
      expect(rules.countryThresholds, [3, 8]);
      final seq = planCelebrations(_bigScan(), rules: rules);
      expect(seq.moments.single.kind, CelebrationMomentKind.countryCount);
      expect(seq.moments.single.number, '8');
      expect(seq.summary.map((m) => m.kind), [
        CelebrationMomentKind.levelUp,
        CelebrationMomentKind.record,
        CelebrationMomentKind.surpriseBadge,
      ]);
    });

    test('malformed Remote Config values fall back to defaults', () {
      final rules = CelebrationTierRules.fromValues(
        thresholds: '5,ten',
        maxMoments: -1,
      );
      expect(rules.countryThresholds, _rules.countryThresholds);
      expect(rules.maxMoments, 3);
    });

    test('Calm plays one moment; the rest go to the summary', () {
      final seq = planCelebrations(
        _bigScan(),
        rules: _rules,
        mode: CelebrationMode.calm,
      );
      expect(seq.moments, hasLength(1));
      expect(seq.summary, hasLength(4));
    });

    test('Off plays nothing but keeps the commerce step', () {
      final seq = planCelebrations(
        _bigScan(),
        rules: _rules,
        mode: CelebrationMode.off,
        offerCommerce: true,
      );
      expect(seq.hasCelebrations, isFalse);
      expect(seq.offerCommerce, isTrue);
    });
  });

  group('CelebrationQueue', () {
    CelebrationQueue queue({
      CelebrationMode mode = CelebrationMode.full,
      _Log? log,
    }) => CelebrationQueue(
      rules: () => _rules,
      mode: () => mode,
      analytics: JourneyAnalytics(log ?? _Log()),
    );

    test('plays beats, moments, summary, then commerce last', () async {
      final q = queue()..add(_bigScan());
      final p = _Presenter();
      final skipped = await q.play(q.drain(offerCommerce: true), p);
      expect(skipped, isFalse);
      expect(p.calls, [
        'beats:4',
        'moment:countryCount',
        'moment:newContinent',
        'moment:newContinent',
        'summary:2',
        'commerce',
      ]);
      expect(q.pending, isEmpty);
    });

    test('skip-all ends the celebrations; commerce still comes last', () async {
      final log = _Log();
      final q = queue(log: log)..add(_bigScan());
      final p = _Presenter(skipAt: 0);
      final skipped = await q.play(q.drain(offerCommerce: true), p);
      expect(skipped, isTrue);
      expect(p.calls, ['beats:4', 'moment:countryCount', 'commerce']);
      expect(log.events, [
        ...List.filled(4, 'celebration_shown:beat'),
        'celebration_shown:moment',
        'celebration_skipped:moment',
      ]);
    });

    test('Calm passes still to the presenter', () async {
      final q = queue(mode: CelebrationMode.calm)..add(_bigScan());
      final p = _Presenter();
      await q.play(q.drain(), p);
      expect(p.calls, ['beats:4', 'moment:countryCount:still', 'summary:4']);
    });

    test('logs celebration_shown by tier', () async {
      final log = _Log();
      final q = queue(log: log)..add(
        buildScanCelebrationEvents(
          previousCodes: const ['GB', 'FR', 'DE', 'IT'],
          newCodes: const ['ES'],
        ),
      );
      await q.play(q.drain(), _Presenter());
      expect(log.events, [
        'celebration_shown:beat',
        'celebration_shown:moment',
      ]);
    });
  });
}
