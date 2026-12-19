import 'package:shared_models/shared_models.dart';
import 'package:test/test.dart';

PassportDayRow _row(
  String date,
  String site, {
  bool solved = true,
  bool finished = true,
  int clues = 2,
}) =>
    PassportDayRow(
      date: date,
      siteId: site,
      solved: solved,
      finished: finished,
      cluesUsed: clues,
    );

TripRecord _trip(
  String id,
  String code, {
  double? lat,
  double? lng,
  DateTime? start,
}) =>
    TripRecord(
      id: id,
      countryCode: code,
      startedOn: start ?? DateTime.utc(2024, 1, 1),
      endedOn: (start ?? DateTime.utc(2024, 1, 1)).add(const Duration(days: 3)),
      photoCount: 5,
      isManual: false,
      firstLat: lat,
      firstLng: lng,
      lastLat: lat,
      lastLng: lng,
    );

void main() {
  group('HeritagePassport.stamps', () {
    test('one stamp per finished day, newest first, stars from history', () {
      final stamps = HeritagePassport.stamps(history: [
        _row('2026-12-01', '1', clues: 2),
        _row('2026-12-03', '3', clues: 5),
        _row('2026-12-02', '2', solved: false, clues: 5),
      ]);
      expect(stamps.map((s) => s.date), [
        '2026-12-03',
        '2026-12-02',
        '2026-12-01',
      ]);
      expect(stamps.map((s) => s.stars), [1, 0, 3]);
      expect(stamps[1].solved, isFalse); // revealed day is still a stamp
    });

    test('includes old history and finished progress rows without history', () {
      final stamps = HeritagePassport.stamps(
        history: [_row('2026-06-01', 'old', clues: 3)],
        progress: [
          _row('2026-12-10', 'today', solved: false, finished: true, clues: 5),
          _row('2026-12-11', 'unfinished', solved: false, finished: false),
          // History wins for the same date.
          _row('2026-06-01', 'other', clues: 1),
        ],
      );
      expect(stamps.map((s) => s.siteId), ['today', 'old']);
      expect(stamps.last.stars, 2);
    });

    test('marks been-here stamps and counts distinct sites', () {
      final stamps = HeritagePassport.stamps(
        history: [
          _row('2026-12-01', 'a'),
          _row('2026-12-02', 'b'),
          _row('2026-12-03', 'a'),
        ],
        beenHere: (id) => id == 'a',
      );
      expect(stamps.where((s) => s.beenHere), hasLength(2));
      expect(HeritagePassport.sitesDiscovered(stamps), 2);
      expect(HeritagePassport.sitesBeenHere(stamps), 1);
    });

    test('byRegion groups in the given order', () {
      final stamps = HeritagePassport.stamps(history: [
        _row('2026-12-01', 'eu'),
        _row('2026-12-02', 'af'),
        _row('2026-12-03', 'x'),
      ]);
      final groups = HeritagePassport.byRegion(
        stamps,
        (id) => {'eu': 'Europe and North America', 'af': 'Africa'}[id],
        regionOrder: kHeritageRegions,
      );
      expect(groups.keys, ['Africa', 'Europe and North America']);
    });
  });

  group('region badges', () {
    String? region(String id) =>
        id.startsWith('as') ? 'Asia and the Pacific' : 'Africa';

    test('10 distinct sites in a region earns the badge on the 10th day', () {
      final rows = [
        for (var i = 1; i <= 9; i++)
          _row('2026-11-${i.toString().padLeft(2, '0')}', 'as$i'),
        _row('2026-11-10', 'as1'), // repeat site does not count
        _row('2026-11-11', 'af1'),
        _row('2026-11-12', 'as10'),
        _row('2026-11-13', 'as11'),
      ];
      final stamps = HeritagePassport.stamps(history: rows);
      final dates = HeritagePassport.regionBadgeDates(stamps, region);
      expect(dates, {'Asia and the Pacific': '2026-11-12'});
      final unlocks = SurpriseBadgeEngine.heritageRegionUnlocks(dates);
      expect(unlocks.keys, [
        'surprise_heritage_region_asia_and_the_pacific',
      ]);
      expect(unlocks.values.single.unlockedAt, DateTime.utc(2026, 11, 12));
    });

    test('earned once: more sites keep the same badge and date', () {
      final rows = [
        for (var i = 1; i <= 25; i++)
          _row('2026-10-${i.toString().padLeft(2, '0')}', 'as$i'),
      ];
      final a = HeritagePassport.regionBadgeDates(
        HeritagePassport.stamps(history: rows.take(10)),
        region,
      );
      final b = HeritagePassport.regionBadgeDates(
        HeritagePassport.stamps(history: rows),
        region,
      );
      expect(a, b);
      expect(SurpriseBadgeEngine.heritageRegionUnlocks(b), hasLength(1));
    });

    test('badge definition round-trips by id', () {
      final id =
          SurpriseBadgeIds.heritageRegion('Latin America and the Caribbean');
      final badge = heritageRegionBadgeFor(id)!;
      expect(badge.title, 'Latin America and the Caribbean Passport');
      expect(badge.hidden, isTrue);
      expect(heritageRegionBadgeFor('surprise_island_hopper'), isNull);
    });
  });

  group('HeritageBeenHere', () {
    // Petra, Jordan.
    const lat = 30.3285;
    const lng = 35.4444;

    test('country visited', () {
      final m = HeritageBeenHere.match(
        siteId: '326',
        siteCountryCodes: {'JO'},
        latitude: lat,
        longitude: lng,
        visitedCountries: {'JO', 'FR'},
        trips: [
          _trip('old', 'JO', start: DateTime.utc(2019)),
          _trip('new', 'JO', start: DateTime.utc(2023)),
        ],
      )!;
      expect(m.reason, BeenHereReason.countryVisited);
      expect(m.countryCode, 'JO');
      expect(m.tripId, 'new');
    });

    test('transboundary site matches any member country', () {
      final m = HeritageBeenHere.match(
        siteId: 't',
        siteCountryCodes: {'AR', 'BR'},
        latitude: -25.68,
        longitude: -54.44,
        visitedCountries: {'BR'},
      )!;
      expect(m.countryCode, 'BR');
      expect(m.tripId, isNull);
    });

    test('trip GPS within 50 km counts even in another country', () {
      // ~40 km from Petra, recorded as an Israel trip.
      final m = HeritageBeenHere.match(
        siteId: '326',
        siteCountryCodes: {'JO'},
        latitude: lat,
        longitude: lng,
        visitedCountries: {'IL'},
        trips: [_trip('il', 'IL', lat: 30.6, lng: 35.2)],
      )!;
      expect(m.reason, BeenHereReason.tripNearby);
      expect(m.tripId, 'il');
      expect(m.countryCode, 'IL');
      expect(m.distanceKm, lessThan(50));
    });

    test('trip GPS beyond 50 km does not count', () {
      final m = HeritageBeenHere.match(
        siteId: '326',
        siteCountryCodes: {'JO'},
        latitude: lat,
        longitude: lng,
        visitedCountries: {'IL'},
        trips: [_trip('il', 'IL', lat: 31.77, lng: 35.21)], // Jerusalem
      );
      expect(m, isNull);
    });

    test('a photo matched at the site counts', () {
      final m = HeritageBeenHere.match(
        siteId: '326',
        siteCountryCodes: {'JO'},
        latitude: lat,
        longitude: lng,
        visitedCountries: const {},
        visitedSiteIds: {'326'},
      )!;
      expect(m.reason, BeenHereReason.photoAtSite);
    });

    test('distance is great-circle km', () {
      // London to Paris ≈ 344 km.
      expect(
        HeritageBeenHere.distanceKm(51.5074, -0.1278, 48.8566, 2.3522),
        closeTo(344, 2),
      );
    });
  });

  group('NextGoalEngine.withWishlist', () {
    const a = NextGoal(
      id: 'a',
      kind: NextGoalKind.achievement,
      title: 'A',
      current: 1,
      target: 2,
      progress: .5,
      needsTravel: false,
      score: .5,
    );
    const b = NextGoal(
      id: 'b',
      kind: NextGoalKind.achievement,
      title: 'B',
      current: 1,
      target: 4,
      progress: .25,
      needsTravel: false,
      score: .25,
    );

    test('adds the goal after the top goal, others keep their order', () {
      final out = NextGoalEngine.withWishlist([a, b], wishlistSites: 3);
      expect(out.map((g) => g.id), ['a', 'heritage_wishlist', 'b']);
      expect(out[1].kind, NextGoalKind.wishlist);
      expect(out[1].title, 'Visit a site from your wishlist');
    });

    test('empty wishlist leaves the ranking untouched', () {
      final ranked = [a, b];
      expect(
          NextGoalEngine.withWishlist(ranked, wishlistSites: 0), same(ranked));
    });

    test('alone when nothing else is ranked', () {
      expect(
        NextGoalEngine.withWishlist(const [], wishlistSites: 1).single.id,
        'heritage_wishlist',
      );
    });
  });
}
