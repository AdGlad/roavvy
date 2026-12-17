import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/journey/quokka_guide.dart';
import 'package:mobile_flutter/features/shared/quokka/quokka_animation.dart';
import 'package:mobile_flutter/features/travel_timeline/travel_timeline_screen.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'journey_test_harness.dart';

NextGoal _goal({required int current, required int target}) => NextGoal(
  id: 'g',
  kind: NextGoalKind.achievement,
  title: 'Europe Explorer',
  current: current,
  target: target,
  progress: current / target,
  needsTravel: true,
  score: 1,
  achievement: kAchievements.first,
);

final _trips = [
  journeyTrip('t1', 'FR', DateTime(2019, 4)),
  journeyTrip('t2', 'IT', DateTime(2020, 6)),
];

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  group('mood state machine', () {
    test('priority: celebrate > wave > point > idle', () {
      expect(
        quokkaMood(celebrating: true, firstOpenToday: true, goalProgress: 0.9),
        QuokkaGuideMood.celebrate,
      );
      expect(
        quokkaMood(celebrating: false, firstOpenToday: true, goalProgress: 0.9),
        QuokkaGuideMood.wave,
      );
      expect(
        quokkaMood(
          celebrating: false,
          firstOpenToday: false,
          goalProgress: 0.8,
        ),
        QuokkaGuideMood.point,
      );
      expect(
        quokkaMood(
          celebrating: false,
          firstOpenToday: false,
          goalProgress: 0.3,
        ),
        QuokkaGuideMood.idle,
      );
    });

    test('a played one-shot settles back to idle; celebrate still wins', () {
      expect(
        quokkaMood(
          celebrating: false,
          firstOpenToday: true,
          goalProgress: 0.9,
          settled: true,
        ),
        QuokkaGuideMood.idle,
      );
      expect(
        quokkaMood(
          celebrating: true,
          firstOpenToday: false,
          goalProgress: null,
          settled: true,
        ),
        QuokkaGuideMood.celebrate,
      );
    });
  });

  group('hint copy', () {
    test('short and warm', () {
      expect(
        quokkaHint(_goal(current: 8, target: 10)),
        '2 more for Europe Explorer!',
      );
      expect(
        quokkaHint(_goal(current: 2, target: 10)),
        'Next stop: Europe Explorer.',
      );
      expect(quokkaHint(null), 'Every trip adds to the map.');
    });

    test('never guilt or urgency', () {
      final lines = [
        for (final mood in QuokkaGuideMood.values) ...[
          quokkaHint(null, mood: mood),
          for (var c = 0; c <= 10; c++)
            quokkaHint(_goal(current: c, target: 10), mood: mood),
        ],
      ];
      final banned = RegExp(
        r"streak|lose|lost|miss|hurry|don't|last chance|only \d+ left|before it'?s",
        caseSensitive: false,
      );
      for (final l in lines) {
        expect(banned.hasMatch(l), isFalse, reason: l);
        expect(l.length, lessThanOrEqualTo(40), reason: l);
      }
    });
  });

  group('QuokkaGuideStore', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('waves once per day; hidden persists', () async {
      final store = QuokkaGuideStore();
      final day = DateTime(2026, 12, 17, 8);
      expect(await store.claimWave(day), isTrue);
      expect(await store.claimWave(day.add(const Duration(hours: 5))), isFalse);
      expect(await store.claimWave(DateTime(2026, 12, 18, 7)), isTrue);
      expect(await store.isHidden(), isFalse);
      await store.setHidden(true);
      expect(await QuokkaGuideStore().isHidden(), isTrue);
    });
  });

  group('on the path', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    testWidgets('waves on the first open of the day', (tester) async {
      await tester.pumpWidget(journeyApp(trips: _trips, phase2: true));
      await _settle(tester);
      expect(find.byKey(const Key('journey_quokka')), findsOneWidget);
      expect(find.byKey(const Key('journey_quokka_hint')), findsOneWidget);
      final anim = tester.widget<QuokkaAnimation>(find.byType(QuokkaAnimation));
      expect(anim.anim, QuokkaAnim.wave);
    });

    testWidgets('long-press → Hide guide hides it and persists', (
      tester,
    ) async {
      await tester.pumpWidget(journeyApp(trips: _trips, phase2: true));
      await _settle(tester);
      await tester.longPress(find.byKey(const Key('journey_quokka')));
      await _settle(tester);
      await tester.tap(find.byKey(const Key('journey_quokka_hide')));
      await _settle(tester);
      expect(find.byKey(const Key('journey_quokka')), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(QuokkaGuideStore.kHiddenKey), isTrue);
    });

    testWidgets('stored hidden: never shown', (tester) async {
      SharedPreferences.setMockInitialValues({
        QuokkaGuideStore.kHiddenKey: true,
      });
      await tester.pumpWidget(journeyApp(trips: _trips, phase2: true));
      await _settle(tester);
      expect(find.byKey(const Key('journey_quokka')), findsNothing);
    });

    testWidgets('Reduce Motion shows a still pose', (tester) async {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: journeyApp(trips: _trips, phase2: true),
        ),
      );
      await _settle(tester);
      expect(
        find.byKey(const ValueKey('journey_quokka_still')),
        findsOneWidget,
      );
      expect(find.byType(QuokkaAnimation), findsNothing);
    });

    testWidgets('celebrates while a moment plays', (tester) async {
      SharedPreferences.setMockInitialValues({
        // Already waved today.
        QuokkaGuideStore.kLastWaveKey: _today(),
      });
      await tester.pumpWidget(journeyApp(trips: _trips, phase2: true));
      await _settle(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(TravelTimelineScreen)),
      );
      container.read(quokkaCelebratingProvider.notifier).state = true;
      await _settle(tester);
      expect(
        tester.widget<QuokkaAnimation>(find.byType(QuokkaAnimation)).anim,
        QuokkaAnim.celebrate,
      );
    });

    testWidgets('phase 2 off: no guide', (tester) async {
      await tester.pumpWidget(journeyApp(trips: _trips));
      await _settle(tester);
      expect(find.byKey(const Key('journey_quokka')), findsNothing);
    });
  });
}

String _today() {
  final d = DateTime.now();
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}
