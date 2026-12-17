import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/journey/model/journey_model.dart';
import 'package:mobile_flutter/features/journey/widgets/journey_header.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'journey_test_harness.dart';

final _codes = ['FR', 'IT', 'ES', 'PT', 'DE', 'JP', 'TH', 'VN', 'US', 'CA'];

/// Ten trips over five years: enough path to scroll well past a section.
final _trips = [
  for (var i = 0; i < _codes.length; i++)
    journeyTrip('t$i', _codes[i], DateTime(2016 + i ~/ 2, 1 + (i % 2) * 6)),
];

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

ScrollableState _scrollable(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable).last);

Future<void> _scrollTo(WidgetTester tester, double offset) async {
  _scrollable(tester).position.jumpTo(offset);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('header collapses past the threshold and expands at the top', (
    tester,
  ) async {
    await tester.pumpWidget(journeyApp(trips: _trips));
    await _settle(tester);
    final bar = find.byKey(const Key('journey_collapsed_bar'));
    expect(bar, findsNothing);
    expect(find.text('Share your journey'), findsOneWidget);

    await _scrollTo(tester, kJourneyCollapseAt - 10);
    expect(bar, findsNothing, reason: 'below the collapse threshold');

    await _scrollTo(tester, kJourneyCollapseAt + 20);
    expect(bar, findsOneWidget);
    expect(find.text('Share your journey'), findsNothing);

    // Hysteresis: still collapsed between the two thresholds.
    await _scrollTo(tester, kJourneyExpandAt + 10);
    expect(bar, findsOneWidget);

    await _scrollTo(tester, 0);
    expect(bar, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('back-to-now pill appears past the first section', (
    tester,
  ) async {
    await tester.pumpWidget(journeyApp(trips: _trips));
    await _settle(tester);
    double opacity() =>
        tester
            .widget<AnimatedOpacity>(
              find.ancestor(
                of: find.byKey(const Key('journey_back_to_now')),
                matching: find.byType(AnimatedOpacity),
              ),
            )
            .opacity;
    expect(opacity(), 0);

    await _scrollTo(tester, 100);
    expect(opacity(), 0, reason: 'still inside the first year section');

    final max = _scrollable(tester).position.maxScrollExtent;
    await _scrollTo(tester, max);
    expect(opacity(), 1);

    await tester.tap(find.byKey(const Key('journey_back_to_now')));
    await _settle(tester);
    expect(_scrollable(tester).position.pixels, 0);
    expect(opacity(), 0);
  });

  testWidgets('flag off: no pill, no collapsed bar', (tester) async {
    await tester.pumpWidget(journeyApp(trips: _trips, phase1: false));
    await _settle(tester);
    expect(find.byKey(const Key('journey_back_to_now')), findsNothing);
    await _scrollTo(tester, 400);
    expect(find.byKey(const Key('journey_collapsed_bar')), findsNothing);
  });

  testWidgets('collapsed bar fits at large Dynamic Type', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(375, 812),
            textScaler: TextScaler.linear(2.0),
          ),
          child: Scaffold(
            body: JourneyCollapsedBar(
              xp: const JourneyXp(
                totalXp: 380,
                level: 3,
                levelLabel: 'Navigator',
                progressFraction: 0.5,
                xpToNextLevel: 120,
              ),
              onLevelsTap: () {},
              onShare: () {},
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('120 XP to Globetrotter'), findsOneWidget);
  });

  testWidgets('phase 1 path labels are at least 12 pt', (tester) async {
    await tester.pumpWidget(journeyApp(trips: _trips.take(3).toList()));
    await _settle(tester);
    for (final t in tester.widgetList<Text>(find.byType(Text))) {
      final size = t.style?.fontSize;
      if (size == null) continue;
      final text = t.data ?? '';
      // Year index (11 pt until M334) and emoji glyphs are exempt.
      if (RegExp(r'^\d{4}$').hasMatch(text)) continue;
      if (text.runes.every((r) => r > 0x2000)) continue;
      expect(size, greaterThanOrEqualTo(12), reason: '"$text" is $size pt');
    }
  });

  test('back-to-now threshold is the second section start', () {
    final m = JourneyModel.build(trips: _trips, unlocks: const []);
    final positions = [
      for (var i = 0; i < m.items.length; i++) Offset(0, 56.0 + i * 130),
    ];
    final secondHeader =
        m.items
            .asMap()
            .entries
            .where((e) => e.value is JourneySectionHeader)
            .elementAt(1)
            .key;
    expect(
      journeyBackToNowThreshold(
        items: m.items,
        positions: positions,
        topPadding: 56,
        fallback: 999,
      ),
      secondHeader * 130.0,
    );
  });
}
