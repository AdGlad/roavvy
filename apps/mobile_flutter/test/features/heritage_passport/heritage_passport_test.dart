// M375 — Heritage Passport (heritage_v2): stamps from the device's Heritage
// Daily rows (incl. history), "You've been here!" (country and 50 km trip
// GPS), wishlist persistence + next-goal option, region badge once,
// passportCountProvider, entry points and flag off unchanged.

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/experiments/experiment_service.dart';
import 'package:mobile_flutter/core/heritage_flags.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/data/db/roavvy_database.dart';
import 'package:mobile_flutter/features/badges/badges_model.dart';
import 'package:mobile_flutter/features/celebration/celebration_mode.dart';
import 'package:mobile_flutter/features/heritage_passport/heritage_wishlist.dart';
import 'package:mobile_flutter/features/heritage_passport/passport_entry_points.dart';
import 'package:mobile_flutter/features/heritage_passport/passport_providers.dart';
import 'package:mobile_flutter/features/heritage_passport/passport_result_section.dart';
import 'package:mobile_flutter/features/heritage_passport/passport_screen.dart';
import 'package:mobile_flutter/features/journey/journey_providers.dart';
import 'package:mobile_flutter/features/journey/model/goal_copy.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

WorldHeritageSite _site(
  String id,
  String code,
  String region, {
  double lat = 0,
  double lng = 0,
}) => WorldHeritageSite(
  siteId: id,
  name: 'Site $id',
  countryCode: code,
  latitude: lat,
  longitude: lng,
  category: 'cultural',
  region: region,
  inscriptionYear: 2000,
);

const _arab = 'Arab States';
const _asia = 'Asia and the Pacific';

final _petra = _site('326', 'JO', _arab, lat: 30.33, lng: 35.44);
final _wadiRum = _site('1377', 'JO', _arab, lat: 29.6, lng: 35.4);
final _angkor = _site('668', 'KH', _asia, lat: 13.41, lng: 103.87);
final _asiaSites = [
  for (var i = 1; i <= 11; i++) _site('as$i', 'JP', _asia, lat: 35, lng: 135),
];
final _sites = [_petra, _wadiRum, _angkor, ..._asiaSites];

TripRecord _trip(String id, String code, {double? lat, double? lng}) =>
    TripRecord(
      id: id,
      countryCode: code,
      startedOn: DateTime.utc(2023, 4, 1),
      endedOn: DateTime.utc(2023, 4, 8),
      photoCount: 10,
      isManual: false,
      firstLat: lat,
      firstLng: lng,
      lastLat: lat,
      lastLng: lng,
    );

class FixedMode extends CelebrationModeNotifier {
  FixedMode(CelebrationMode m) : super(CelebrationModeStore()) {
    set(m);
  }
}

Future<void> _addHistory(
  RoavvyDatabase db,
  String date,
  String siteId, {
  bool solved = true,
  int clues = 2,
}) => db
    .into(db.challengeStatsTable)
    .insert(
      ChallengeStatsTableCompanion.insert(
        date: date,
        siteId: siteId,
        solved: Value(solved ? 1 : 0),
        cluesUsed: Value(clues),
      ),
    );

List<Override> _overrides(
  RoavvyDatabase db, {
  bool flag = true,
  Set<String> visited = const {},
  List<TripRecord> trips = const [],
}) => [
  heritageV2Provider.overrideWithValue(flag),
  roavvyDatabaseProvider.overrideWithValue(db),
  allWhsSitesProvider.overrideWith((_) async => _sites),
  effectiveVisitsProvider.overrideWith(
    (_) async => [
      for (final c in visited)
        EffectiveVisitedCountry(countryCode: c, hasPhotoEvidence: true),
    ],
  ),
  tripListProvider.overrideWith((_) async => trips),
  visitedHeritageProvider.overrideWith((_) async => const []),
  celebrationModeProvider.overrideWith((_) => FixedMode(CelebrationMode.full)),
];

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late RoavvyDatabase db;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = RoavvyDatabase(NativeDatabase.memory());
  });
  tearDown(() => db.close());

  group('passport from challenge rows', () {
    test(
      'a stamp per played day incl. history and a finished progress row',
      () async {
        await _addHistory(db, '2026-06-01', '668', clues: 5);
        await _addHistory(db, '2026-12-01', '326', solved: false, clues: 5);
        await db
            .into(db.dailyChallengeProgressTable)
            .insert(
              DailyChallengeProgressTableCompanion.insert(
                date: '2026-12-19',
                siteId: '1377',
                solved: const Value(1),
                solvedAtClue: const Value(1),
              ),
            );
        // Unfinished day: not a stamp.
        await db
            .into(db.dailyChallengeProgressTable)
            .insert(
              DailyChallengeProgressTableCompanion.insert(
                date: '2026-12-18',
                siteId: 'as1',
              ),
            );
        final c = ProviderContainer(overrides: _overrides(db, visited: {'JO'}));
        addTearDown(c.dispose);
        final view = (await c.read(heritagePassportProvider.future))!;
        expect(view.stamps.map((s) => s.date), [
          '2026-12-19',
          '2026-12-01',
          '2026-06-01',
        ]);
        expect(view.stamps.map((s) => s.stars), [3, 0, 1]);
        expect(view.sitesDiscovered, 3);
        // Jordan was visited: both Jordan sites are "been here".
        expect(view.sitesBeenHere, 2);
        expect(view.matches['326']!.reason, BeenHereReason.countryVisited);
      },
    );

    test('been here by trip GPS within 50 km of the site', () async {
      await _addHistory(db, '2026-12-01', '326');
      final c = ProviderContainer(
        overrides: _overrides(
          db,
          visited: {'IL'},
          trips: [_trip('il-trip', 'IL', lat: 30.6, lng: 35.2)],
        ),
      );
      addTearDown(c.dispose);
      final view = (await c.read(heritagePassportProvider.future))!;
      final m = view.matches['326']!;
      expect(m.reason, BeenHereReason.tripNearby);
      expect(m.tripId, 'il-trip');
      expect(view.stamps.single.beenHere, isTrue);
    });

    test('passportCountProvider: count with the flag on, null off', () async {
      await _addHistory(db, '2026-12-01', '326');
      await _addHistory(db, '2026-12-02', '326');
      await _addHistory(db, '2026-12-03', '668');
      final on = ProviderContainer(overrides: _overrides(db));
      addTearDown(on.dispose);
      on.listen(passportCountProvider, (_, __) {});
      await on.read(heritagePassportProvider.future);
      expect(on.read(passportCountProvider), 2);

      final off = ProviderContainer(overrides: _overrides(db, flag: false));
      addTearDown(off.dispose);
      expect(await off.read(heritagePassportProvider.future), isNull);
      expect(off.read(passportCountProvider), isNull);
    });
  });

  group('region badges', () {
    test('10 sites in a region earns one badge, once', () async {
      for (var i = 1; i <= 11; i++) {
        await _addHistory(
          db,
          '2026-11-${i.toString().padLeft(2, '0')}',
          'as$i',
        );
      }
      // A repeat site does not count twice.
      await _addHistory(db, '2026-11-20', 'as1');
      final c = ProviderContainer(overrides: _overrides(db));
      addTearDown(c.dispose);
      final badges = await c.read(heritageRegionBadgesProvider.future);
      final id = SurpriseBadgeIds.heritageRegion(_asia);
      expect(badges.keys, [id]);
      expect(badges[id]!.unlockedAt, DateTime.utc(2026, 11, 10));
      expect(surpriseBadgeFor(id)!.title, 'Asia and the Pacific Passport');
    });

    test('flag off: no region badges', () async {
      for (var i = 1; i <= 10; i++) {
        await _addHistory(
          db,
          '2026-11-${i.toString().padLeft(2, '0')}',
          'as$i',
        );
      }
      final c = ProviderContainer(overrides: _overrides(db, flag: false));
      addTearDown(c.dispose);
      expect(await c.read(heritageRegionBadgesProvider.future), isEmpty);
    });
  });

  group('wishlist', () {
    test('persists across app sessions', () async {
      final a = ProviderContainer();
      addTearDown(a.dispose);
      await a.read(heritageWishlistProvider.future);
      await a.read(heritageWishlistProvider.notifier).add('668');
      await a.read(heritageWishlistProvider.notifier).toggle('326');
      await a.read(heritageWishlistProvider.notifier).toggle('326');

      final b = ProviderContainer();
      addTearDown(b.dispose);
      expect(await b.read(heritageWishlistProvider.future), {'668'});
    });

    Future<List<NextGoal>> goals({required bool flag}) async {
      SharedPreferences.setMockInitialValues({
        HeritageWishlistStore.kKey: ['668'],
      });
      final c = ProviderContainer(
        overrides: [
          heritageV2Provider.overrideWithValue(flag),
          experimentAssignmentsProvider.overrideWithValue(
            const ExperimentAssignments(),
          ),
          tripListProvider.overrideWith((_) async => [_trip('t', 'FR')]),
          unlockedAchievementIdsProvider.overrideWith((_) async => {}),
          effectiveVisitsProvider.overrideWith(
            (_) async => const [
              EffectiveVisitedCountry(
                countryCode: 'FR',
                hasPhotoEvidence: true,
              ),
            ],
          ),
          visitedHeritageProvider.overrideWith((_) async => const []),
        ],
      );
      addTearDown(c.dispose);
      await c.read(tripListProvider.future);
      await c.read(unlockedAchievementIdsProvider.future);
      await c.read(effectiveVisitsProvider.future);
      await c.read(visitedHeritageProvider.future);
      await c.read(heritageWishlistProvider.future);
      return c.read(journeyGoalsProvider);
    }

    test('feeds the next goal as an option, others keep their order', () async {
      final off = await goals(flag: false);
      final on = await goals(flag: true);
      expect(off.any((g) => g.kind == NextGoalKind.wishlist), isFalse);
      expect(on[1].kind, NextGoalKind.wishlist);
      expect(goalLabel(on[1]), 'Visit a site from your wishlist');
      expect(
        [
          for (final g in on)
            if (g.kind != NextGoalKind.wishlist) g.id,
        ],
        [for (final g in off) g.id],
      );
    });
  });

  group('widgets', () {
    Widget app(
      Widget child, {
      bool flag = true,
      Set<String> visited = const {},
    }) => ProviderScope(
      overrides: _overrides(db, flag: flag, visited: visited),
      child: MaterialApp(home: Scaffold(body: child)),
    );

    testWidgets('passport screen: count, been-here count, filter', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(400, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await _addHistory(db, '2026-12-01', '326');
      await _addHistory(db, '2026-12-02', '668', solved: false, clues: 5);
      await tester.pumpWidget(
        app(const HeritagePassportScreen(), visited: {'JO'}),
      );
      await tester.pumpAndSettle();
      expect(find.text('2 sites discovered'), findsOneWidget);
      expect(find.text("1 you've been to"), findsOneWidget);
      expect(
        find.byKey(const Key('passport-stamp-2026-12-02')),
        findsOneWidget,
      );
      await tester.tap(find.text('Solved'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('passport-stamp-2026-12-02')), findsNothing);
      expect(
        find.byKey(const Key('passport-stamp-2026-12-01')),
        findsOneWidget,
      );
    });

    testWidgets('result section: been here shows the link', (tester) async {
      await tester.pumpWidget(
        app(
          SingleChildScrollView(
            child: HeritagePassportStampSection(
              site: _petra,
              date: '2026-12-19',
              stars: 3,
              solved: true,
            ),
          ),
          visited: {'JO'},
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Stamp added to your passport'), findsOneWidget);
      expect(find.text("You've been here!"), findsOneWidget);
      expect(find.text('Your Jordan page'), findsOneWidget);
      expect(find.byKey(const Key('passport-wishlist')), findsNothing);
    });

    testWidgets('result section: not been here offers the wishlist', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          SingleChildScrollView(
            child: HeritagePassportStampSection(
              site: _angkor,
              date: '2026-12-19',
              stars: 2,
              solved: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 site discovered'), findsOneWidget);
      await tester.tap(find.text('Add to wishlist'));
      await tester.pumpAndSettle();
      expect(find.text('On your wishlist'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(HeritageWishlistStore.kKey), ['668']);
    });

    testWidgets('entry points hidden with the flag off', (tester) async {
      await tester.pumpWidget(
        app(
          const Column(
            children: [
              HeritagePassportHubLink(),
              HeritagePassportBadgesAction(),
            ],
          ),
          flag: false,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('play_hub_passport')), findsNothing);
      expect(find.byKey(const Key('badges-passport-link')), findsNothing);
    });

    testWidgets('entry points shown with the flag on and open the passport', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          const Column(
            children: [
              HeritagePassportHubLink(),
              HeritagePassportBadgesAction(),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('badges-passport-link')), findsOneWidget);
      await tester.tap(find.byKey(const Key('play_hub_passport')));
      await tester.pumpAndSettle();
      expect(find.text('Heritage Passport'), findsWidgets);
      expect(find.byType(HeritagePassportScreen), findsOneWidget);
    });
  });
}
