import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/journey/data/season_goal_store.dart';
import 'package:mobile_flutter/features/journey/widgets/journey_seasons.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'journey_test_harness.dart';

final _trips = [
  journeyTrip('t1', 'FR', DateTime(2019, 4)),
  journeyTrip('t2', 'IT', DateTime(2020, 6)),
  journeyTrip('t3', 'FR', DateTime(2021, 6)), // repeat: a quieter year
];

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('copy', () {
    test('●/○ markers, never loss framing', () {
      const open = SeasonYear(
        year: 2026,
        newCountryCodes: [],
        newRegionCodes: [],
        isOpen: true,
      );
      const quiet = SeasonYear(
        year: 2021,
        newCountryCodes: [],
        newRegionCodes: [],
        isOpen: false,
      );
      const busy = SeasonYear(
        year: 2020,
        newCountryCodes: ['IT', 'ES'],
        newRegionCodes: ['FR-IDF'],
        isOpen: false,
      );
      expect(seasonMarkerLabel(busy), '● 3 new places');
      expect(seasonMarkerLabel(quiet), '○');
      expect(seasonMarkerLabel(open), '○ still to come');
      expect(seasonMarkerLabel(null), isNull);
      final banned = RegExp(
        r'lost|lose|broke|break|streak|miss|fail|penalt',
        caseSensitive: false,
      );
      for (final y in [open, quiet, busy]) {
        expect(banned.hasMatch(seasonMarkerSemantics(y)), isFalse);
        expect(banned.hasMatch(seasonMarkerLabel(y)!), isFalse);
      }
    });
  });

  testWidgets('bands show ● for a year with a new place and ○ without', (
    tester,
  ) async {
    await tester.pumpWidget(journeyApp(trips: _trips, phase2: true));
    await _settle(tester);
    expect(find.text('● 1 new place'), findsWidgets);
    final quiet = find.byKey(const ValueKey('journey_band_marker_2021'));
    expect(quiet, findsOneWidget);
    expect(
      find.descendant(of: quiet, matching: find.text('○')),
      findsOneWidget,
    );
  });

  testWidgets('season chip opens the goal sheet; set shows the arc', (
    tester,
  ) async {
    await tester.pumpWidget(journeyApp(trips: _trips, phase2: true));
    await _settle(tester);
    expect(find.byKey(const Key('journey_season_arc')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('journey_band_marker_2021')));
    await _settle(tester);
    expect(find.byKey(const Key('journey_season_goal_sheet')), findsOneWidget);
    await tester.tap(find.byKey(const Key('season_goal_plus')));
    await tester.pump();
    final year = DateTime.now().year;
    expect(find.text('4 new countries in $year'), findsOneWidget);
    await tester.tap(find.byKey(const Key('season_goal_save')));
    await _settle(tester);

    final goal = await SeasonGoalStore().loadGoal();
    expect(goal, SeasonGoal(year: year, targetNewCountries: 4));
    expect(find.byKey(const Key('journey_season_arc')), findsOneWidget);
  });

  testWidgets('clear goal removes it', (tester) async {
    final year = DateTime.now().year;
    SharedPreferences.setMockInitialValues({
      SeasonGoalStore.kGoalYearKey: year,
      SeasonGoalStore.kGoalTargetKey: 2,
    });
    await tester.pumpWidget(journeyApp(trips: _trips, phase2: true));
    await _settle(tester);
    expect(find.byKey(const Key('journey_season_arc')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('journey_band_marker_2021')));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('season_goal_clear')));
    await _settle(tester);
    expect(await SeasonGoalStore().loadGoal(), isNull);
    expect(find.byKey(const Key('journey_season_arc')), findsNothing);
  });

  testWidgets('year end: "You reached 1 of 3. Set a new goal?"', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      SeasonGoalStore.kGoalYearKey: 2020,
      SeasonGoalStore.kGoalTargetKey: 3,
    });
    await tester.pumpWidget(journeyApp(trips: _trips, phase2: true));
    await _settle(tester);
    expect(find.text('You reached 1 of 3. Set a new goal?'), findsOneWidget);
    expect(find.byKey(const Key('journey_season_arc')), findsNothing);
    await tester.tap(find.byKey(const Key('season_result_later')));
    await _settle(tester);
    expect(find.byKey(const Key('journey_season_result')), findsNothing);
    expect(await SeasonGoalStore().loadGoal(), isNull);
  });

  testWidgets('seasons hidden: no chips, arc or card', (tester) async {
    SharedPreferences.setMockInitialValues({
      SeasonGoalStore.kSeasonsHiddenKey: true,
      SeasonGoalStore.kGoalYearKey: DateTime.now().year,
      SeasonGoalStore.kGoalTargetKey: 2,
    });
    await tester.pumpWidget(journeyApp(trips: _trips, phase2: true));
    await _settle(tester);
    expect(
      find.byKey(const ValueKey('journey_band_marker_2021')),
      findsNothing,
    );
    expect(find.byKey(const Key('journey_season_arc')), findsNothing);
  });

  testWidgets('phase 2 off: no season UI', (tester) async {
    await tester.pumpWidget(journeyApp(trips: _trips));
    await _settle(tester);
    expect(
      find.byKey(const ValueKey('journey_band_marker_2021')),
      findsNothing,
    );
  });
}
