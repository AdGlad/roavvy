import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/core/ux_v3_flags.dart';
import 'package:mobile_flutter/data/achievement_repository.dart';
import 'package:mobile_flutter/data/db/roavvy_database.dart';
import 'package:mobile_flutter/data/firestore_sync_service.dart';
import 'package:mobile_flutter/data/visit_repository.dart';
import 'package:mobile_flutter/data/xp_repository.dart';
import 'package:mobile_flutter/features/journey/journey_flags.dart';
import 'package:mobile_flutter/features/journey/year_in_travel_providers.dart';
import 'package:mobile_flutter/features/journey/year_in_travel_screen.dart';
import 'package:mobile_flutter/features/journey/year_recap_flags.dart';
import 'package:mobile_flutter/features/journey/year_recap_launcher.dart';
import 'package:mobile_flutter/features/map/map_screen.dart';
import 'package:mobile_flutter/features/memory/memory_anniversary_photo.dart';
import 'package:mobile_flutter/features/year_in_review/year_in_review_providers.dart';
import 'package:mobile_flutter/features/year_in_review/year_in_review_screen.dart';
import 'package:mobile_flutter/features/year_in_review/year_in_review_service.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

RoavvyDatabase _makeDb() => RoavvyDatabase(NativeDatabase.memory());

final _trip = TripRecord(
  id: 'a',
  countryCode: 'ES',
  startedOn: DateTime(2026, 4, 1),
  endedOn: DateTime(2026, 4, 10),
  photoCount: 3,
  isManual: false,
);

/// The Map screen in December 2026 with Year in Review data for 2026, so the
/// banner shows (M94; M345 with `year_recap_v2`).
Widget _map({required bool oneRecap, NavigatorObserver? observer}) {
  final mockAuth = MockFirebaseAuth(
    signedIn: true,
    mockUser: MockUser(isAnonymous: true, uid: 'anon-test-uid'),
  );
  final db = _makeDb();
  return ProviderScope(
    overrides: [
      roavvyDatabaseProvider.overrideWithValue(db),
      visitRepositoryProvider.overrideWithValue(VisitRepository(db)),
      achievementRepositoryProvider.overrideWithValue(
        AchievementRepository(db),
      ),
      xpRepositoryProvider.overrideWithValue(XpRepository(db)),
      polygonsProvider.overrideWithValue(const []),
      // M364 adds the banner slot / Stats story behind ux_v3_progress; these
      // tests cover the legacy layout.
      uxV3FlagsProvider.overrideWithValue(
        const UxV3Flags(firstRun: true, habit: true, structure: true),
      ),
      authStateProvider.overrideWith((_) => mockAuth.authStateChanges()),
      onboardingCompleteProvider.overrideWith((_) async => false),
      todaysMemoriesProvider.overrideWith(
        (ref) => Future<List<MemoryAnniversaryPhoto>>.value([]),
      ),
      yearRecapV2Provider.overrideWithValue(oneRecap),
      journeyFlagsProvider.overrideWithValue(
        const JourneyFlags(phase1: true, phase2: true, phase3: false),
      ),
      yearInTravelClockProvider.overrideWithValue(() => DateTime(2026, 12, 17)),
      yearInReviewDataProvider.overrideWith(
        (ref, year) async => YearInReviewData(
          year: year,
          trips: [_trip],
          heroByTripId: const {},
          countryCount: 1,
          tripCount: 1,
          totalPhotos: 3,
        ),
      ),
      tripListProvider.overrideWith((ref) async => [_trip]),
      journeyTripUnitGapDaysProvider.overrideWithValue(3),
      recapWorldMapProvider.overrideWithValue(null),
    ],
    child: MaterialApp(
      navigatorObservers: [if (observer != null) observer],
      home: const MapScreen(syncService: NoOpSyncService()),
    ),
  );
}

class _Observer extends NavigatorObserver {
  final pushed = <Route<dynamic>>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      pushed.add(route);
}

Future<void> _pump(
  WidgetTester tester, {
  required bool oneRecap,
  NavigatorObserver? observer,
}) async {
  await tester.pumpWidget(_map(oneRecap: oneRecap, observer: observer));
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('year_recap_v2 on: banner names the recap and opens it', (
    tester,
  ) async {
    await _pump(tester, oneRecap: true);
    // M351: in December the recap is "so far".
    expect(find.text('Your 2026 in Travel… so far'), findsOneWidget);
    expect(find.textContaining('in Review'), findsNothing);

    await tester.tap(find.byKey(const Key('year_recap_banner_view')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final screen = tester.widget<YearInTravelScreen>(
      find.byType(YearInTravelScreen),
    );
    expect(screen.year, 2026);
    expect(find.byType(YearInReviewScreen), findsNothing);
  });

  testWidgets('year_recap_v2 off: banner keeps the old copy and screen', (
    tester,
  ) async {
    final observer = _Observer();
    await _pump(tester, oneRecap: false, observer: observer);
    expect(
      find.text('2026 in Review — see your year in travel'),
      findsOneWidget,
    );

    // The old screen trips a setState-during-build assertion under these
    // test overrides (pre-existing, unrelated to M345), so the pushed route
    // is inspected without building it.
    await tester.tap(find.byKey(const Key('year_recap_banner_view')));
    final route = observer.pushed.last as MaterialPageRoute<void>;
    expect(route.settings.name, isNot(kYearRecapRouteName));
    final page = route.builder(tester.element(find.byType(MapScreen)));
    expect(page, isA<YearInReviewScreen>());
    expect((page as YearInReviewScreen).year, 2026);
    await tester.pumpWidget(const SizedBox());
  });
}
