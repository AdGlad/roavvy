import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/data/achievement_repository.dart';
import 'package:mobile_flutter/data/db/roavvy_database.dart';
import 'package:mobile_flutter/data/heritage_repository.dart';
import 'package:mobile_flutter/data/region_repository.dart';
import 'package:mobile_flutter/data/trip_repository.dart';
import 'package:mobile_flutter/data/visit_repository.dart';
import 'package:mobile_flutter/features/journey/journey_flags.dart';
import 'package:mobile_flutter/features/journey/year_in_travel_providers.dart';
import 'package:mobile_flutter/features/journey/year_in_travel_screen.dart';
import 'package:mobile_flutter/features/journey/year_recap_flags.dart';
import 'package:mobile_flutter/features/stats/stats_screen.dart';
import 'package:mobile_flutter/features/stats/widgets/year_in_review_card.dart';
import 'package:shared_models/shared_models.dart';

/// M345 / ADR-198: with `year_recap_v2` on, Stats shows one year card that
/// opens the Year in Travel recap.
Future<void> _pumpStats(WidgetTester tester, {required bool oneRecap}) async {
  await tester.binding.setSurfaceSize(const Size(800, 3000));
  addTearDown(() async => tester.binding.setSurfaceSize(null));
  final db = RoavvyDatabase(NativeDatabase.memory());
  final year = DateTime.now().year;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        roavvyDatabaseProvider.overrideWithValue(db),
        visitRepositoryProvider.overrideWithValue(VisitRepository(db)),
        achievementRepositoryProvider.overrideWithValue(
          AchievementRepository(db),
        ),
        regionRepositoryProvider.overrideWithValue(RegionRepository(db)),
        tripRepositoryProvider.overrideWithValue(TripRepository(db)),
        heritageRepositoryProvider.overrideWithValue(HeritageRepository(db)),
        polygonsProvider.overrideWithValue(const []),
        thisYearCountryCountProvider.overrideWith((ref) async => 3),
        yearRecapV2Provider.overrideWithValue(oneRecap),
        journeyFlagsProvider.overrideWithValue(
          const JourneyFlags(phase1: true, phase2: true, phase3: true),
        ),
        // December: the separate Year in Travel card would show.
        yearInTravelClockProvider.overrideWithValue(
          () => DateTime(year, 12, 17),
        ),
        tripListProvider.overrideWith(
          (ref) async => [
            TripRecord(
              id: 'a',
              countryCode: 'ES',
              startedOn: DateTime(year, 4, 1),
              endedOn: DateTime(year, 4, 10),
              photoCount: 3,
              isManual: false,
            ),
          ],
        ),
        yearInTravelGlobeProvider.overrideWithValue(null),
      ],
      child: const MaterialApp(home: Scaffold(body: StatsScreen())),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(seconds: 2));
}

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  final year = DateTime.now().year;

  group('Stats year card (M345)', () {
    testWidgets('year_recap_v2 on: one card that opens the recap', (
      tester,
    ) async {
      await _pumpStats(tester, oneRecap: true);
      expect(find.text('Your $year in Travel'), findsOneWidget);
      expect(find.text('$year in Review'), findsNothing);
      expect(find.byKey(const Key('year_in_travel_entry')), findsNothing);
      // The count is the recap's (one country this year), not the old
      // first-seen count (3).
      expect(
        find.descendant(
          of: find.byKey(const Key('year_in_review_card')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('year_in_review_card')));
      // Bounded pumps: the recap player auto-advances (M347), so
      // pumpAndSettle would play it to the end and close it.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final screen = tester.widget<YearInTravelScreen>(
        find.byType(YearInTravelScreen),
      );
      expect(screen.year, year);
    });

    testWidgets('year_recap_v2 off: old cards, year card not tappable', (
      tester,
    ) async {
      await _pumpStats(tester, oneRecap: false);
      expect(find.text('$year in Review'), findsOneWidget);
      expect(find.text('Your $year in Travel'), findsNothing);
      expect(find.byKey(const Key('year_in_review_card')), findsNothing);
      // The separate Year in Travel card still shows (Dec, phase 3 on).
      expect(find.byKey(const Key('year_in_travel_entry')), findsOneWidget);
    });
  });

  group('YearInReviewCard', () {
    testWidgets('old title and no tap target by default', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: YearInReviewCard(thisYearCount: 2)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('$year in Review'), findsOneWidget);
      expect(find.byKey(const Key('year_in_review_card')), findsNothing);
      expect(find.byIcon(Icons.chevron_right), findsNothing);
    });

    testWidgets('one recap: new title, tap reports the year', (tester) async {
      int? tapped;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: YearInReviewCard(
              thisYearCount: 2,
              oneRecap: true,
              onTap: (y) => tapped = y,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Your $year in Travel'), findsOneWidget);
      await tester.tap(find.byKey(const Key('year_in_review_card')));
      expect(tapped, year);
    });
  });
}
