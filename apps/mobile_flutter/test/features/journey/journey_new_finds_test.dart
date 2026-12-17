import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/journey/data/journey_seen_store.dart';
import 'package:mobile_flutter/features/journey/journey_feedback.dart';
import 'package:mobile_flutter/features/journey/widgets/journey_sparkle.dart';
import 'package:mobile_flutter/features/celebration/celebration_mode.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'journey_test_harness.dart';

final _trips = [
  journeyTrip('t1', 'FR', DateTime(2019, 4)),
  journeyTrip('t2', 'IT', DateTime(2020, 6)),
];

/// Seen store already seeded with t1, so t2 is a new find.
void _seed({String? mode}) => SharedPreferences.setMockInitialValues({
  JourneySeenStore.kSeededKey: true,
  JourneySeenStore.kSeenIdsKey: ['t1'],
  if (mode != null) CelebrationModeStore.kKey: mode,
});

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Records haptic calls sent over the platform channel.
List<String> _recordHaptics(WidgetTester tester) {
  final calls = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        calls.add(call.arguments as String);
      }
      return null;
    },
  );
  return calls;
}

void main() {
  testWidgets('new trip glows, beats once, and clears after tab exit', (
    tester,
  ) async {
    _seed();
    final haptics = _recordHaptics(tester);
    final sounds = <String>[];
    final active = ValueNotifier(true);
    await tester.pumpWidget(
      journeyApp(
        trips: _trips,
        realSeenStore: true,
        tabActive: active,
        extra: [
          journeySoundPlayerProvider.overrideWithValue((a) async {
            sounds.add(a);
          }),
        ],
      ),
    );
    await _settle(tester);

    expect(find.text('NEW'), findsOneWidget);
    expect(find.byKey(const ValueKey('journey_new_rim')), findsOneWidget);
    expect(find.byType(JourneySparkle), findsOneWidget);
    expect(haptics, contains('HapticFeedbackType.lightImpact'));
    expect(sounds, [kJourneyStampSound]);

    // Still new while the tab stays open (no second beat).
    await _settle(tester);
    expect(find.text('NEW'), findsOneWidget);
    expect(sounds, hasLength(1));

    // Leave the tab → markViewed; come back → no glow.
    active.value = false;
    await _settle(tester);
    active.value = true;
    await _settle(tester);
    expect(find.text('NEW'), findsNothing);
    expect(find.byKey(const ValueKey('journey_new_rim')), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList(JourneySeenStore.kSeenIdsKey), contains('t2'));
  });

  testWidgets('Calm: haptic beat, no sound', (tester) async {
    _seed(mode: 'calm');
    final haptics = _recordHaptics(tester);
    final sounds = <String>[];
    await tester.pumpWidget(
      journeyApp(
        trips: _trips,
        realSeenStore: true,
        extra: [
          journeySoundPlayerProvider.overrideWithValue((a) async {
            sounds.add(a);
          }),
        ],
      ),
    );
    await _settle(tester);
    expect(find.text('NEW'), findsOneWidget);
    expect(haptics, contains('HapticFeedbackType.lightImpact'));
    expect(sounds, isEmpty);
  });

  testWidgets('Off: no haptics, sound or sparkle; glow still shows', (
    tester,
  ) async {
    _seed(mode: 'off');
    final haptics = _recordHaptics(tester);
    final sounds = <String>[];
    await tester.pumpWidget(
      journeyApp(
        trips: _trips,
        realSeenStore: true,
        extra: [
          journeySoundPlayerProvider.overrideWithValue((a) async {
            sounds.add(a);
          }),
        ],
      ),
    );
    await _settle(tester);
    expect(find.text('NEW'), findsOneWidget);
    expect(find.byType(JourneySparkle), findsNothing);
    expect(haptics, isEmpty);
    expect(sounds, isEmpty);
  });

  testWidgets('Reduce Motion: no sparkle and no draw-in', (tester) async {
    _seed();
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: journeyApp(trips: _trips, realSeenStore: true),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(JourneySparkle), findsNothing);
    expect(_partialOpacity(tester), isEmpty);
    await _settle(tester);
    expect(find.text('NEW'), findsOneWidget);
  });

  testWidgets('no draw-in animation when nothing changed', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(journeyApp(trips: _trips));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(_partialOpacity(tester), isEmpty);
    }
  });

  testWidgets('draw-in plays when the model changed', (tester) async {
    _seed();
    await tester.pumpWidget(journeyApp(trips: _trips, realSeenStore: true));
    var sawAnimation = false;
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 30));
      if (_partialOpacity(tester).isNotEmpty) sawAnimation = true;
    }
    expect(sawAnimation, isTrue);
    await _settle(tester);
    expect(_partialOpacity(tester), isEmpty);
  });

  group('CelebrationModeStore', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('defaults to full and persists a choice', () async {
      final store = CelebrationModeStore();
      expect(await store.load(), CelebrationMode.full);
      await store.save(CelebrationMode.calm);
      expect(await CelebrationModeStore().load(), CelebrationMode.calm);
    });

    test('mode capabilities', () {
      expect(CelebrationMode.full.sound, isTrue);
      expect(CelebrationMode.calm.sound, isFalse);
      expect(CelebrationMode.calm.haptics, isTrue);
      expect(CelebrationMode.off.haptics, isFalse);
      expect(CelebrationMode.off.sparkles, isFalse);
    });
  });
}

/// Opacity widgets mid-fade on the path (node drop-in in progress).
List<Opacity> _partialOpacity(WidgetTester tester) => [
  for (final o in tester.widgetList<Opacity>(find.byType(Opacity)))
    if (o.opacity > 0 && o.opacity < 1) o,
];
