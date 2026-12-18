// M361 — World Leap haptics through celebration mode, and kind end copy.

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/celebration/celebration_mode.dart';
import 'package:mobile_flutter/features/world_leap/application/world_leap_state.dart';
import 'package:mobile_flutter/features/world_leap/domain/models/world_leap_failure_reason.dart';
import 'package:mobile_flutter/features/world_leap/domain/models/world_leap_launch.dart';
import 'package:mobile_flutter/features/world_leap/domain/models/world_leap_run.dart';
import 'package:mobile_flutter/features/world_leap/domain/models/world_leap_score_breakdown.dart';
import 'package:mobile_flutter/features/world_leap/presentation/world_leap_feedback.dart';

WorldLeapLaunch launch(int n, String to, {int heritage = 0}) => WorldLeapLaunch(
  launchNumber: n,
  fromCountryCode: 'AU',
  fromCountryName: 'Australia',
  toCountryCode: to,
  toCountryName: to,
  bearing: 0,
  power: 0.5,
  distanceKm: 1000,
  landingLat: -10.0 + n,
  landingLon: 140.0 + n,
  scoreBreakdown: WorldLeapScoreBreakdown(
    baseCountry: 100,
    distanceBonus: 0,
    longShotBonus: 0,
    heritageBonus: heritage,
  ),
  timestamp: DateTime(2026, 12, 19),
);

WorldLeapRun run({
  int hops = 7,
  int score = 900,
  WorldLeapFailureReason? reason = WorldLeapFailureReason.water,
}) => WorldLeapRun(
  id: 'r1',
  userId: 'u',
  date: '2026-12-19',
  startCountryCode: 'AU',
  startCountryName: 'Australia',
  launches: [for (var i = 1; i <= hops; i++) launch(i, 'C$i')],
  totalScore: score,
  failureReason: reason,
);

void main() {
  group('hapticStrengthFor', () {
    test('Full maps the configured lengths; a miss is never heavy', () {
      const m = CelebrationMode.full;
      expect(
        hapticStrengthFor(WorldLeapHapticEvent.pull, m),
        HapticStrength.selection,
      );
      expect(
        hapticStrengthFor(WorldLeapHapticEvent.release, m),
        HapticStrength.light,
      );
      expect(
        hapticStrengthFor(WorldLeapHapticEvent.landing, m),
        HapticStrength.medium,
      );
      expect(
        hapticStrengthFor(WorldLeapHapticEvent.heritage, m),
        HapticStrength.heavy,
      );
      expect(
        hapticStrengthFor(WorldLeapHapticEvent.failure, m),
        HapticStrength.medium,
      );
    });

    test('Calm caps every haptic at light', () {
      for (final e in WorldLeapHapticEvent.values) {
        final s = hapticStrengthFor(e, CelebrationMode.calm);
        expect(s, isNotNull);
        expect(s!.index, lessThanOrEqualTo(HapticStrength.light.index));
      }
    });

    test('Off fires none', () {
      for (final e in WorldLeapHapticEvent.values) {
        expect(hapticStrengthFor(e, CelebrationMode.off), isNull);
      }
    });
  });

  group('WorldLeapHapticsDriver', () {
    late List<HapticStrength> fired;
    var mode = CelebrationMode.full;
    var enabled = true;
    late WorldLeapHapticsDriver driver;

    setUp(() {
      fired = [];
      mode = CelebrationMode.full;
      enabled = true;
      driver = WorldLeapHapticsDriver(
        enabled: () => enabled,
        mode: () => mode,
        sink: fired.add,
      );
    });

    test('release, landing, heritage landing and a live miss fire', () {
      final r = run(hops: 1);
      driver.onState(WorldLeapStateAiming(run: r));
      driver.onState(WorldLeapStateLaunching(run: r, bearingDeg: 0, power: 1));
      driver.onState(WorldLeapStateLanded(run: r, lastLaunch: launch(1, 'NZ')));
      driver.onState(WorldLeapStateAiming(run: r));
      driver.onState(WorldLeapStateLaunching(run: r, bearingDeg: 0, power: 1));
      driver.onState(
        WorldLeapStateLanded(run: r, lastLaunch: launch(2, 'FJ', heritage: 50)),
      );
      driver.onState(WorldLeapStateAiming(run: r));
      driver.onState(WorldLeapStateLaunching(run: r, bearingDeg: 0, power: 1));
      driver.onState(
        WorldLeapStateFailed(run: r, reason: WorldLeapFailureReason.water),
      );
      expect(fired, [
        HapticStrength.light,
        HapticStrength.medium,
        HapticStrength.light,
        HapticStrength.heavy,
        HapticStrength.light,
        HapticStrength.medium,
      ]);
    });

    test('a finished run reopened does not buzz', () {
      final r = run();
      driver.onState(WorldLeapStateLoading());
      driver.onState(
        WorldLeapStateFailed(run: r, reason: WorldLeapFailureReason.water),
      );
      expect(fired, isEmpty);
    });

    test('pull ticks once per quarter of power, then resets', () {
      for (final p in [0.1, 0.2, 0.3, 0.55, 0.6, 0.8, 1.0]) {
        driver.onAim(p);
      }
      expect(fired, List.filled(4, HapticStrength.selection));
      driver.onAim(null);
      driver.onAim(0.3);
      expect(fired.length, 5);
    });

    test('Calm softens, Off and flag off silence', () {
      final r = run(hops: 1);
      mode = CelebrationMode.calm;
      driver.onState(WorldLeapStateAiming(run: r));
      driver.onState(WorldLeapStateLaunching(run: r, bearingDeg: 0, power: 1));
      driver.onState(
        WorldLeapStateLanded(run: r, lastLaunch: launch(1, 'FJ', heritage: 9)),
      );
      expect(fired, [HapticStrength.light, HapticStrength.light]);

      fired.clear();
      mode = CelebrationMode.off;
      driver.onState(WorldLeapStateAiming(run: r));
      driver.onState(WorldLeapStateLaunching(run: r, bearingDeg: 0, power: 1));
      expect(fired, isEmpty);

      mode = CelebrationMode.full;
      enabled = false;
      driver.onState(WorldLeapStateAiming(run: r));
      driver.onState(WorldLeapStateLaunching(run: r, bearingDeg: 0, power: 1));
      driver.onAim(1);
      expect(fired, isEmpty);
    });
  });

  group('kind copy', () {
    test('week best', () {
      expect(
        worldLeapKindHeadline(run(), weekBest: 900),
        'Splash! 7 hops, your best this week',
      );
      expect(worldLeapKindHeadline(run(), weekBest: 1200), 'Splash! 7 hops');
      expect(worldLeapKindHeadline(run()), 'Splash! 7 hops');
    });

    test('every ending is kind, never blunt', () {
      final lines = {
        for (final r in WorldLeapFailureReason.values)
          r: worldLeapKindHeadline(run(hops: 1, reason: r)),
      };
      expect(lines[WorldLeapFailureReason.wrongCountry], 'Nice try! 1 hop');
      expect(lines[WorldLeapFailureReason.timeout], "Time's up! 1 hop");
      for (final l in lines.values) {
        expect(l, isNot(contains('Missed')));
        expect(l, isNot(contains('Invalid')));
      }
      expect(
        worldLeapKindHeadline(run(hops: 3, reason: null)),
        'Well played! 3 hops',
      );
    });

    test('text share uses the kind line', () {
      final text = worldLeapKindShareText(run(), weekBest: 900);
      expect(text, contains('Splash! 7 hops, your best this week'));
      expect(text, isNot(contains('Ended:')));
    });

    test('card data: route starts at home, then each landing', () {
      final d = worldLeapCardData(run(hops: 2), weekBest: 900);
      expect(d.route.length, 3);
      expect(d.route[1], (-9.0, 141.0));
      expect(d.isWeekBest, isTrue);
      expect(d.dateLabel, '19 December 2026');
      expect(d.hops, 2);
    });
  });
}
