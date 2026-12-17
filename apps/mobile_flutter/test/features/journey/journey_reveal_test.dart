import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/celebration/celebration_event.dart';
import 'package:mobile_flutter/features/celebration/celebration_moment_view.dart';
import 'package:mobile_flutter/features/celebration/celebration_queue.dart';
import 'package:mobile_flutter/features/celebration/scan_celebration_events.dart';
import 'package:mobile_flutter/features/journey/journey_feedback.dart';
import 'package:mobile_flutter/features/journey/journey_reveal.dart';
import 'package:mobile_flutter/features/journey/model/journey_model.dart';
import 'package:mobile_flutter/features/travel_timeline/travel_timeline_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'journey_test_harness.dart';

final _trips = [
  journeyTrip('t1', 'FR', DateTime(2019, 4)),
  journeyTrip('t2', 'IT', DateTime(2020, 6)),
  journeyTrip('t3', 'JP', DateTime(2021, 3)),
];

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
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('per-country beats', () {
    test('one newCountries event per country; continent once', () {
      final events = buildScanCelebrationEvents(
        previousCodes: const ['FR', 'IT', 'JP', 'TH'],
        newCodes: const ['IT', 'JP', 'TH'],
        perCountryBeats: true,
      );
      final countries =
          events
              .where((e) => e.type == CelebrationEventType.newCountries)
              .toList();
      expect(countries.map((e) => e.codes.single), ['IT', 'JP', 'TH']);
      expect(countries.map((e) => e.countBefore), [1, 2, 3]);
      expect(countries.map((e) => e.countAfter), [2, 3, 4]);
      expect(countries[1].newContinents, ['Asia']);
      expect(countries[2].newContinents, isEmpty);
    });

    test('default stays one merged event', () {
      final events = buildScanCelebrationEvents(
        previousCodes: const ['FR', 'IT', 'JP'],
        newCodes: const ['IT', 'JP'],
      );
      expect(
        events.where((e) => e.type == CelebrationEventType.newCountries),
        hasLength(1),
      );
    });
  });

  test('revealDropGroups: one group per country beat, oldest first', () {
    final model = JourneyModel.build(
      trips: [
        ..._trips,
        journeyTrip('t4', 'FR', DateTime(2022, 1)), // repeat visit
      ],
      unlocks: const [],
    );
    final events = buildScanCelebrationEvents(
      previousCodes: const ['FR', 'IT', 'JP'],
      newCodes: const ['IT', 'JP'],
      perCountryBeats: true,
    );
    final beats = [
      for (final e in events)
        if (e.type == CelebrationEventType.newCountries) CelebrationBeat(e),
    ];
    final groups = revealDropGroups(
      request: const JourneyRevealRequest(tripIds: ['t4', 't3', 't2', 'x']),
      beats: beats,
      items: model.items,
    );
    expect(groups, [
      {'t2'},
      {'t3'},
      {'t4'},
    ]);
  });

  testWidgets('reveal drops new nodes in with a beat each, then a moment', (
    tester,
  ) async {
    final haptics = _recordHaptics(tester);
    final sounds = <String>[];
    await tester.pumpWidget(
      journeyApp(
        trips: _trips,
        phase2: true,
        seenIds: {'t1'},
        extra: [
          journeySoundPlayerProvider.overrideWithValue((a) async {
            sounds.add(a);
          }),
        ],
      ),
    );
    await tester.pump();
    await tester.pump();
    // Ignore the M329 new-find beat from opening the tab.
    haptics.clear();
    sounds.clear();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(TravelTimelineScreen)),
    );
    container
        .read(celebrationQueueProvider)
        .add(
          buildScanCelebrationEvents(
            previousCodes: const ['FR', 'IT', 'JP'],
            newCodes: const ['IT', 'JP'],
            newTripIds: const ['t2', 't3'],
            perCountryBeats: true,
          ),
        );
    container
        .read(journeyRevealProvider.notifier)
        .state = const JourneyRevealRequest(
      tripIds: ['t2', 't3'],
      newCodes: ['IT', 'JP'],
    );
    await tester.pump(); // build schedules the reveal
    await tester.pump(); // post-frame: hides the new nodes
    await tester.pump();
    expect(container.read(journeyRevealProvider), isNull);
    expect(find.byKey(const ValueKey('journey_reveal_hidden')), findsWidgets);

    // Two beats, ~600 ms apart.
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(haptics.where((h) => h == 'HapticFeedbackType.lightImpact'), [
      'HapticFeedbackType.lightImpact',
      'HapticFeedbackType.lightImpact',
    ]);
    expect(sounds, [kJourneyStampSound, kJourneyStampSound]);
    expect(find.byKey(const ValueKey('journey_reveal_hidden')), findsNothing);

    // JP is a new continent: one moment over the path.
    expect(find.byType(CelebrationMomentView), findsOneWidget);
    expect(find.textContaining('NEW CONTINENT'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byKey(const Key('celebration-continue')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(CelebrationMomentView), findsNothing);
    expect(container.read(celebrationQueueProvider).pending, isEmpty);
  });

  testWidgets('phase 2 off: a reveal request is cleared, nothing hidden', (
    tester,
  ) async {
    await tester.pumpWidget(journeyApp(trips: _trips, seenIds: {'t1'}));
    await tester.pump();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(TravelTimelineScreen)),
    );
    container
        .read(journeyRevealProvider.notifier)
        .state = const JourneyRevealRequest(tripIds: ['t2']);
    await tester.pump();
    await tester.pump();
    expect(container.read(journeyRevealProvider), isNull);
    expect(find.byKey(const ValueKey('journey_reveal_hidden')), findsNothing);
  });
}
