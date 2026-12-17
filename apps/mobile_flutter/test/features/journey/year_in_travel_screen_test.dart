import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/features/journey/journey_flags.dart';
import 'package:mobile_flutter/features/journey/year_in_travel_providers.dart';
import 'package:mobile_flutter/features/journey/year_in_travel_screen.dart';
import 'package:mobile_flutter/features/share_card/share_card_data.dart';
import 'package:shared_models/shared_models.dart';

TripRecord _trip(String id, String cc, DateTime start, int nights) =>
    TripRecord(
      id: id,
      countryCode: cc,
      startedOn: start,
      endedOn: DateTime(start.year, start.month, start.day + nights),
      photoCount: 3,
      isManual: false,
    );

final _trips = [
  _trip('a', 'FR', DateTime(2025, 5, 1), 3),
  _trip('b', 'ES', DateTime(2026, 4, 1), 21),
];

Widget _app({
  required Widget child,
  List<TripRecord>? trips,
  bool phase3 = true,
  DateTime? now,
}) => ProviderScope(
  overrides: [
    journeyFlagsProvider.overrideWithValue(
      JourneyFlags(phase1: true, phase2: true, phase3: phase3),
    ),
    tripListProvider.overrideWith((ref) async => trips ?? _trips),
    journeyTripUnitGapDaysProvider.overrideWithValue(3),
    yearInTravelGlobeProvider.overrideWithValue(null),
    yearInTravelClockProvider.overrideWithValue(
      () => now ?? DateTime(2026, 12, 17),
    ),
  ],
  child: MaterialApp(home: Scaffold(body: child)),
);

Color _segmentColor(WidgetTester tester, int i) {
  final box =
      tester.widget<Container>(find.byKey(Key('yit_segment_$i'))).decoration
          as BoxDecoration;
  return box.color!;
}

void main() {
  group('YearInTravelScreen', () {
    testWidgets('tap and Next advance through six slides, then close', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(child: const YearInTravelScreen(year: 2026)),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('yit_segment_5')), findsOneWidget);
      expect(find.byKey(const Key('yit_segment_6')), findsNothing);
      expect(
        find.bySemanticsLabel(RegExp('Slide 1 of 6: Your year')),
        findsOneWidget,
      );
      expect(_segmentColor(tester, 1), isNot(Colors.white));

      // Tap the right of the slide: next.
      final area = tester.getRect(find.byKey(const Key('yit_slide_area')));
      await tester.tapAt(Offset(area.right - 20, area.center.dy));
      await tester.pumpAndSettle();
      expect(_segmentColor(tester, 1), Colors.white);
      expect(find.bySemanticsLabel(RegExp('Slide 2 of 6:')), findsOneWidget);

      // Tap the left: back.
      await tester.tapAt(Offset(area.left + 20, area.center.dy));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('Slide 1 of 6:')), findsOneWidget);

      for (var i = 0; i < 5; i++) {
        await tester.tap(find.byKey(const Key('yit_next')));
        await tester.pumpAndSettle();
      }
      expect(
        find.bySemanticsLabel(RegExp('Slide 6 of 6: Your persona')),
        findsOneWidget,
      );
      expect(find.text('Done'), findsOneWidget);
    });

    testWidgets('Share sends the current slide; Share all sends every slide', (
      tester,
    ) async {
      final exported = <List<String>>[];
      final sent = <List<String>>[];
      await tester.pumpWidget(
        _app(
          child: YearInTravelScreen(
            year: 2026,
            export: (slides, ShareCardData mapData) async {
              final ids = [for (final s in slides) s.id];
              exported.add(ids);
              return [for (final id in ids) '/tmp/$id.png'];
            },
            send: (paths, text, origin) async {
              sent.add(paths);
              expect(text, contains('2026'));
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('yit_share')));
      await tester.pumpAndSettle();
      expect(exported.single, ['year_2026_intro']);
      expect(sent.single, ['/tmp/year_2026_intro.png']);

      await tester.tap(find.byKey(const Key('yit_share_all')));
      await tester.pumpAndSettle();
      expect(sent.last, hasLength(6));
      expect(exported.last.toSet(), hasLength(6));
    });

    testWidgets('a home year gets four kind slides', (tester) async {
      await tester.pumpWidget(
        _app(
          trips: [_trip('a', 'FR', DateTime(2024, 5, 1), 3)],
          child: const YearInTravelScreen(year: 2026),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('yit_segment_3')), findsOneWidget);
      expect(find.byKey(const Key('yit_segment_4')), findsNothing);
    });

    testWidgets('Reduce Motion switches slides without animating', (
      tester,
    ) async {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: _app(child: const YearInTravelScreen(year: 2026)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('yit_next')));
      await tester.pump();
      final switcher = tester.widget<AnimatedSwitcher>(
        find.byType(AnimatedSwitcher),
      );
      expect(switcher.duration, Duration.zero);
      expect(find.bySemanticsLabel(RegExp('Slide 2 of 6:')), findsOneWidget);
    });
  });

  group('YearInTravelEntryCard', () {
    testWidgets('shows in December with the flag on and opens the story', (
      tester,
    ) async {
      await tester.pumpWidget(_app(child: const YearInTravelEntryCard()));
      await tester.pumpAndSettle();
      expect(find.text('Your 2026 in travel'), findsOneWidget);
      await tester.tap(find.byKey(const Key('year_in_travel_entry')));
      await tester.pumpAndSettle();
      expect(find.byType(YearInTravelScreen), findsOneWidget);
    });

    testWidgets('January recaps last year', (tester) async {
      await tester.pumpWidget(
        _app(now: DateTime(2027, 1, 20), child: const YearInTravelEntryCard()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Your 2026 in travel'), findsOneWidget);
    });

    testWidgets('hidden outside Dec–Jan', (tester) async {
      await tester.pumpWidget(
        _app(now: DateTime(2026, 6, 1), child: const YearInTravelEntryCard()),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('year_in_travel_entry')), findsNothing);
    });

    testWidgets('hidden with journey_v2_phase3 off', (tester) async {
      await tester.pumpWidget(
        _app(phase3: false, child: const YearInTravelEntryCard()),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('year_in_travel_entry')), findsNothing);
    });
  });
}
