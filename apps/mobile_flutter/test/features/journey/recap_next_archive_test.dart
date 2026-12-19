import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/app_tab.dart';
import 'package:mobile_flutter/core/notification_service.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/features/celebration/celebration_mode.dart';
import 'package:mobile_flutter/features/journey/data/season_goal_store.dart';
import 'package:mobile_flutter/features/journey/journey_feedback.dart';
import 'package:mobile_flutter/features/journey/journey_flags.dart';
import 'package:mobile_flutter/features/journey/model/year_in_travel.dart';
import 'package:mobile_flutter/features/journey/recap/recap_archive.dart';
import 'package:mobile_flutter/features/journey/recap/recap_beat.dart';
import 'package:mobile_flutter/features/journey/recap/recap_script.dart';
import 'package:mobile_flutter/features/journey/recap/slides/recap_next_slide.dart';
import 'package:mobile_flutter/features/journey/year_in_travel_providers.dart';
import 'package:mobile_flutter/features/journey/year_in_travel_screen.dart';
import 'package:mobile_flutter/features/journey/year_recap_flags.dart';
import 'package:mobile_flutter/features/share_card/year_in_travel_style.dart' show RecapSlideAssets;
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'journey_test_harness.dart';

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
  _trip('a', 'FR', DateTime(2023, 5, 1), 3),
  _trip('b', 'ES', DateTime(2025, 4, 1), 10),
  _trip('c', 'IT', DateTime(2026, 4, 1), 21),
];

List<Override> _overrides({
  required DateTime now,
  bool recapV2 = true,
  bool phase3 = true,
}) => [
  journeyFlagsProvider.overrideWithValue(
    JourneyFlags(phase1: true, phase2: true, phase3: phase3),
  ),
  yearRecapV2Provider.overrideWithValue(recapV2),
  tripListProvider.overrideWith((ref) async => _trips),
  journeyTripUnitGapDaysProvider.overrideWithValue(3),
  recapTimingProvider.overrideWithValue(const RecapTiming()),
  recapWorldMapProvider.overrideWithValue(null),
  recapFlagAssetsProvider.overrideWith(
    (ref, year) async => RecapSlideAssets.none,
  ),
  recapHeroPhotoProvider.overrideWith((ref, year) async => null),
  yearInTravelClockProvider.overrideWithValue(() => now),
  celebrationModeProvider.overrideWith(
    (ref) => CelebrationModeNotifier(
      CelebrationModeStore(prefs: () async => throw StateError('no prefs')),
    )..set(CelebrationMode.off),
  ),
  recapHapticsProvider.overrideWithValue((_) async {}),
  journeySoundPlayerProvider.overrideWithValue((_) async {}),
  recapTopNextGoalProvider.overrideWithValue(null),
  recapQuokkaShownProvider.overrideWithValue(true),
];

Widget _app(Widget child, {DateTime? now, bool recapV2 = true}) =>
    ProviderScope(
      overrides: _overrides(
        now: now ?? DateTime(2026, 12, 17),
        recapV2: recapV2,
      ),
      child: MaterialApp(home: Scaffold(body: child)),
    );

Future<void> _frames(WidgetTester tester, [int n = 6]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

int _shownYear(WidgetTester tester) =>
    tester.widget<YearInTravelScreen>(find.byType(YearInTravelScreen)).year;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    NotificationService.instance.pendingTab.value = null;
  });

  group('Next slide', () {
    Future<void> toNext(WidgetTester tester, {required int year}) async {
      await _frames(tester);
      // Next (or Skip on the M349 interactive slides) until the Next slide.
      for (var i = 0; i < 20; i++) {
        if (find.byKey(const Key('recap_next_slide')).evaluate().isNotEmpty) {
          break;
        }
        await tester.tap(find.byKey(const Key('yit_next')));
        await _frames(tester, 4);
      }
      expect(find.byKey(const Key('recap_next_slide')), findsOneWidget);
      // …persona, next (M351), share (M350): Share is still to come.
      final n =
          RecapScript.build(YearInTravelData.build(_trips, year)).length;
      expect(find.byKey(Key('yit_segment_${n - 1}')), findsOneWidget);
      expect(find.byKey(const Key('recap_share_slide')), findsNothing);
    }

    testWidgets('waits for input: it does not auto-advance', (tester) async {
      await tester.pumpWidget(_app(const YearInTravelScreen(year: 2026)));
      await toNext(tester, year: 2026);
      expect(find.text('Make 2027 yours.'), findsOneWidget);
      expect(find.byKey(const Key('recap_next_quokka')), findsOneWidget);
      await _frames(tester, 80);
      expect(find.byKey(const Key('recap_next_slide')), findsOneWidget);
    });

    testWidgets(
      'Set goal saves the season goal and opens Journey, where it shows',
      (tester) async {
        await tester.pumpWidget(_app(const YearInTravelScreen(year: 2026)));
        await toNext(tester, year: 2026);
        await tester.tap(find.byKey(const Key('recap_next_target_5')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('recap_next_set_goal')));
        await _frames(tester);

        expect(
          await SeasonGoalStore().loadGoal(),
          const SeasonGoal(year: 2027, targetNewCountries: 5),
        );
        expect(NotificationService.instance.pendingTab.value, AppTab.journey);

        // The goal is on the Journey path (M340 arc on the next node).
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(
          journeyApp(
            trips: [
              journeyTrip('t1', 'FR', DateTime(2019, 4)),
              journeyTrip('t2', 'IT', DateTime(2020, 6)),
            ],
            phase2: true,
          ),
        );
        await _frames(tester, 10);
        expect(find.byKey(const Key('journey_season_arc')), findsOneWidget);
      },
    );

    testWidgets('home year: Next comes before Share', (tester) async {
      await tester.pumpWidget(
        _app(const YearInTravelScreen(year: 2024), now: DateTime(2025, 1, 5)),
      );
      await toNext(tester, year: 2024);
      // An archived year looks ahead to a year not yet over.
      expect(find.text('Make 2025 yours.'), findsOneWidget);
      // It waits: Skip, not Next.
      expect(find.text('Skip'), findsOneWidget);
    });
  });

  group('archive', () {
    testWidgets('recap header chips list the years and open another', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(const YearInTravelScreen(year: 2026), now: DateTime(2027, 3, 1)),
      );
      await _frames(tester);
      for (final y in [2027, 2026, 2025, 2023]) {
        expect(find.byKey(Key('recap_year_$y')), findsOneWidget);
      }
      expect(find.byKey(const Key('recap_year_2024')), findsNothing);
      await tester.tap(find.byKey(const Key('recap_year_2023')));
      await _frames(tester, 10);
      expect(find.byType(YearInTravelScreen), findsOneWidget);
      expect(_shownYear(tester), 2023);
    });

    testWidgets('no chips with year_recap_v2 off', (tester) async {
      await tester.pumpWidget(
        _app(
          const YearInTravelScreen(year: 2026),
          now: DateTime(2027, 3, 1),
          recapV2: false,
        ),
      );
      await _frames(tester);
      expect(find.byKey(const Key('recap_year_chips')), findsNothing);
    });

    testWidgets('Stats "Earlier years" opens any year, any time of year', (
      tester,
    ) async {
      // June: no promotion, the Stats card is 2026; the row offers the rest.
      await tester.pumpWidget(
        _app(const RecapEarlierYearsRow(), now: DateTime(2026, 6, 1)),
      );
      await _frames(tester);
      expect(find.byKey(const Key('recap_archive_2026')), findsNothing);
      expect(find.byKey(const Key('recap_archive_2025')), findsOneWidget);
      expect(find.byKey(const Key('recap_archive_2023')), findsOneWidget);
      await tester.tap(find.byKey(const Key('recap_archive_2023')));
      await _frames(tester, 10);
      expect(_shownYear(tester), 2023);
    });

    testWidgets('January: the row offers the new year (card is last year)', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(const RecapEarlierYearsRow(), now: DateTime(2027, 1, 10)),
      );
      await _frames(tester);
      expect(find.byKey(const Key('recap_archive_2027')), findsOneWidget);
      expect(find.byKey(const Key('recap_archive_2026')), findsNothing);
    });
  });

  group('Stats card year', () {
    Future<int> cardYear(DateTime now) async {
      final c = ProviderContainer(overrides: _overrides(now: now));
      addTearDown(c.dispose);
      return (await c.read(recapStatsYearDataProvider.future)).year;
    }

    test('January opens last year, not the near-empty new one', () async {
      expect(await cardYear(DateTime(2027, 1, 10)), 2026);
    });

    test('December and the rest of the year: the current year', () async {
      expect(await cardYear(DateTime(2026, 12, 10)), 2026);
      expect(await cardYear(DateTime(2027, 2, 1)), 2027);
    });
  });

  group('promotions', () {
    testWidgets('Journey node hidden in February; archive still there', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          const Column(
            children: [YearInTravelEntryCard(), RecapEarlierYearsRow()],
          ),
          now: DateTime(2027, 2, 2),
        ),
      );
      await _frames(tester);
      expect(find.byKey(const Key('year_in_travel_entry')), findsNothing);
      expect(find.byKey(const Key('recap_earlier_years')), findsOneWidget);
    });
  });
}
