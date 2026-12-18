// M346: recap data v2 (previous year, continent progress, months, photos,
// distance, extremes, top country, persona reason).

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/journey/model/year_in_travel.dart';
import 'package:shared_models/shared_models.dart';

TripRecord _trip(
  String id,
  String cc,
  DateTime start,
  int nights, {
  int photos = 5,
  double? lat,
  double? lng,
  double? lastLat,
  double? lastLng,
}) => TripRecord(
  id: id,
  countryCode: cc,
  startedOn: start,
  endedOn: DateTime(start.year, start.month, start.day + nights),
  photoCount: photos,
  isManual: false,
  firstLat: lat,
  firstLng: lng,
  lastLat: lastLat ?? lat,
  lastLng: lastLng ?? lng,
);

TripRecord _dateless(String id, String cc, {double? lat, double? lng}) =>
    TripRecord(
      id: id,
      countryCode: cc,
      startedOn: DateTime.utc(1970),
      endedOn: DateTime.utc(1970),
      photoCount: 40,
      isManual: true,
      firstLat: lat,
      firstLng: lng,
      lastLat: lat,
      lastLng: lng,
    );

int _continentTotal(String c) =>
    kCountryContinent.values.where((v) => v == c).length;

void main() {
  group('empty year', () {
    test('no trips at all', () {
      final d = YearInTravelData.build(const [], 2026);
      expect(d.previous, isNull);
      expect(d.continentProgress, isEmpty);
      expect(d.worldShare, 0);
      expect(d.monthNights, List.filled(12, 0));
      expect(d.busiestMonth, isNull);
      expect(d.photoCount, 0);
      expect(d.distanceKm, isNull);
      expect(d.northernmost, isNull);
      expect(d.southernmost, isNull);
      expect(d.topCountry, isNull);
      expect(d.personaReason, isNotEmpty);
    });

    test('a home year after travel compares with last year', () {
      final trips = [
        _trip('a', 'FR', DateTime(2025, 5, 1), 4),
        _trip('b', 'ES', DateTime(2025, 8, 1), 2),
      ];
      final d = YearInTravelData.build(trips, 2026);
      expect(d.isHomeYear, isTrue);
      final p = d.previous!;
      expect(p.year, 2025);
      expect(p.countryCount, 2);
      expect(p.tripCount, 2);
      expect(p.nightsAway, 6);
      expect(p.firstVisitCount, 2);
      expect(d.worldShare, closeTo(2 / 195, 1e-9));
      expect(d.personaReason, 'because every great trip starts with a dream');
    });
  });

  group('previous', () {
    test('null for the first-ever year', () {
      final trips = [
        _trip('a', 'FR', DateTime(2026, 5, 1), 4),
        _trip('b', 'IT', DateTime(2027, 5, 1), 4),
      ];
      expect(YearInTravelData.build(trips, 2026).previous, isNull);
      final next = YearInTravelData.build(trips, 2027).previous!;
      expect(next.year, 2026);
      expect(next.countryCount, 1);
      expect(next.firstVisitCount, 1);
    });

    test('a gap year before is zeros, not null', () {
      final trips = [
        _trip('a', 'FR', DateTime(2023, 5, 1), 4),
        _trip('b', 'FR', DateTime(2026, 5, 1), 4),
      ];
      final p = YearInTravelData.build(trips, 2026).previous!;
      expect(p.year, 2025);
      expect(p.countryCount, 0);
      expect(p.tripCount, 0);
      expect(p.nightsAway, 0);
      expect(p.firstVisitCount, 0);
    });

    test('joins back-to-back trips and counts only true first visits', () {
      final trips = [
        _trip('a', 'FR', DateTime(2024, 1, 1), 2),
        _trip('b', 'FR', DateTime(2025, 3, 1), 3),
        _trip('c', 'IT', DateTime(2025, 3, 4), 3),
        _trip('d', 'DE', DateTime(2026, 3, 1), 3),
      ];
      final p = YearInTravelData.build(trips, 2026).previous!;
      expect(p.countryCount, 2);
      expect(p.tripCount, 1);
      expect(p.nightsAway, 6);
      expect(p.firstVisitCount, 1); // IT; FR was 2024.
    });

    test('ignores dateless trips', () {
      final trips = [
        _dateless('x', 'NZ'),
        _trip('a', 'FR', DateTime(2026, 5, 1), 4),
      ];
      expect(YearInTravelData.build(trips, 2026).previous, isNull);
    });
  });

  group('continentProgress and worldShare', () {
    test('visited ever to the end of the year / continent total', () {
      final trips = [
        _trip('a', 'FR', DateTime(2024, 5, 1), 4),
        _trip('b', 'IT', DateTime(2026, 5, 1), 4),
        _trip('c', 'US', DateTime(2026, 8, 1), 4),
        // Later travel does not count.
        _trip('d', 'ES', DateTime(2027, 5, 1), 4),
        // Dateless counts all-time, as for allTimeCodes.
        _dateless('x', 'DE'),
      ];
      final d = YearInTravelData.build(trips, 2026);
      expect(d.continentProgress.map((c) => c.continent), [
        'Europe',
        'North America',
      ]);
      final europe = d.continentProgress.first;
      expect(europe.visited, 3); // FR, IT, DE
      expect(europe.total, _continentTotal('Europe'));
      expect(europe.share, closeTo(3 / europe.total, 1e-9));
      final na = d.continentProgress.last;
      expect(na.visited, 1);
      expect(na.total, _continentTotal('North America'));
      expect(d.worldShare, closeTo(4 / 195, 1e-9));
    });

    test('a continent visited only in earlier years is not listed', () {
      final trips = [
        _trip('a', 'JP', DateTime(2024, 5, 1), 4),
        _trip('b', 'FR', DateTime(2026, 5, 1), 4),
      ];
      final d = YearInTravelData.build(trips, 2026);
      expect(d.continentProgress.map((c) => c.continent), ['Europe']);
    });
  });

  group('monthNights and busiestMonth', () {
    test('sums to nightsAway, overlaps not double-counted', () {
      final trips = [
        _trip('a', 'FR', DateTime(2026, 3, 1), 5),
        // Overlaps FR for 2 nights (3rd, 4th).
        _trip('b', 'IT', DateTime(2026, 3, 3), 4),
        // Crosses into May.
        _trip('c', 'ES', DateTime(2026, 4, 28), 5),
      ];
      final d = YearInTravelData.build(trips, 2026);
      expect(d.monthNights[2], 6); // 1–6 March
      expect(d.monthNights[3], 3); // 28–30 April
      expect(d.monthNights[4], 2); // 1–2 May
      expect(d.monthNights.reduce((a, b) => a + b), d.nightsAway);
      expect(d.busiestMonth, 3);
    });

    test('a trip spanning New Year counts only this year\'s nights', () {
      final trips = [_trip('a', 'DE', DateTime(2026, 12, 29), 6)];
      final d = YearInTravelData.build(trips, 2026);
      expect(d.monthNights[11], 3); // 29, 30, 31 December
      expect(d.nightsAway, 3);
      expect(d.busiestMonth, 12);
      // It belongs to the year it started in.
      final next = YearInTravelData.build(trips, 2027);
      expect(next.monthNights[0], 0);
      expect(next.previous!.nightsAway, 3);
    });

    test('ties go to the earlier month', () {
      final trips = [
        _trip('a', 'FR', DateTime(2026, 2, 1), 2),
        _trip('b', 'IT', DateTime(2026, 9, 1), 2),
      ];
      expect(YearInTravelData.build(trips, 2026).busiestMonth, 2);
    });
  });

  group('photos and topCountry', () {
    test('per unit, per year, top country by photos', () {
      final trips = [
        _trip('a', 'FR', DateTime(2026, 3, 1), 3, photos: 10),
        _trip('b', 'IT', DateTime(2026, 3, 4), 3, photos: 7),
        _trip('c', 'JP', DateTime(2026, 9, 1), 3, photos: 12),
        _trip('d', 'IT', DateTime(2026, 11, 1), 3, photos: 8),
        _trip('z', 'US', DateTime(2025, 1, 1), 3, photos: 999),
      ];
      final d = YearInTravelData.build(trips, 2026);
      expect(d.trips.map((u) => u.photoCount), [17, 12, 8]);
      expect(d.photoCount, 37);
      expect(d.topCountry, 'IT'); // 15 vs 12 vs 10
    });

    test('tie goes to the first visited; null with no photos', () {
      final tie = [
        _trip('a', 'FR', DateTime(2026, 3, 1), 3, photos: 4),
        _trip('b', 'IT', DateTime(2026, 6, 1), 3, photos: 4),
      ];
      expect(YearInTravelData.build(tie, 2026).topCountry, 'FR');
      final none = [_trip('a', 'FR', DateTime(2026, 3, 1), 3, photos: 0)];
      final d = YearInTravelData.build(none, 2026);
      expect(d.topCountry, isNull);
      expect(d.photoCount, 0);
    });
  });

  group('distanceKm', () {
    test('null with fewer than two located trips', () {
      final trips = [
        _trip('a', 'GB', DateTime(2026, 3, 1), 3, lat: 51.5, lng: -0.1),
        _trip('b', 'FR', DateTime(2026, 6, 1), 3), // unlocated
        _dateless('x', 'AU', lat: -33.9, lng: 151.2),
      ];
      final d = YearInTravelData.build(trips, 2026);
      expect(d.distanceKm, isNull);
      expect(d.northernmost!.countryCode, 'GB');
      expect(d.southernmost!.countryCode, 'GB');
    });

    test('chains first and last points in date order', () {
      // London -> (within trip) Edinburgh, then on to Paris.
      final trips = [
        _trip('b', 'FR', DateTime(2026, 6, 1), 3, lat: 48.8566, lng: 2.3522),
        _trip('m', 'IT', DateTime(2026, 4, 1), 3), // unlocated: skipped
        _trip(
          'a',
          'GB',
          DateTime(2026, 3, 1),
          3,
          lat: 51.5074,
          lng: -0.1278,
          lastLat: 55.9533,
          lastLng: -3.1883,
        ),
      ];
      final d = YearInTravelData.build(trips, 2026);
      final londonEdinburgh = YearInTravelData.greatCircleKm(
        51.5074,
        -0.1278,
        55.9533,
        -3.1883,
      );
      final edinburghParis = YearInTravelData.greatCircleKm(
        55.9533,
        -3.1883,
        48.8566,
        2.3522,
      );
      expect(londonEdinburgh, closeTo(534, 5));
      expect(d.distanceKm, closeTo(londonEdinburgh + edinburghParis, 1e-6));
      expect(d.northernmost!.countryCode, 'GB');
      expect(d.northernmost!.latitude, 55.9533);
      expect(d.southernmost!.countryCode, 'FR');
    });

    test('other years\' trips are not chained in', () {
      final trips = [
        _trip('z', 'AU', DateTime(2025, 12, 1), 3, lat: -33.9, lng: 151.2),
        _trip('a', 'GB', DateTime(2026, 3, 1), 3, lat: 51.5, lng: -0.1),
        _trip('b', 'FR', DateTime(2026, 6, 1), 3, lat: 48.9, lng: 2.4),
      ];
      final d = YearInTravelData.build(trips, 2026);
      expect(d.distanceKm, lessThan(500));
      expect(d.southernmost!.countryCode, 'FR');
    });
  });

  group('latitude band', () {
    test('bands', () {
      LatitudeExtreme e(double lat) =>
          LatitudeExtreme(countryCode: 'XX', latitude: lat);
      expect(e(70).band, 'arctic');
      expect(e(51).band, 'north');
      expect(e(0).band, 'tropics');
      expect(e(-33).band, 'south');
      expect(e(-70).band, 'antarctic');
    });
  });

  group('personaReason', () {
    test('is data-backed', () {
      final collector = [
        for (final (i, cc) in ['FR', 'IT', 'ES', 'DE', 'PT'].indexed)
          _trip('$i', cc, DateTime(2026, 1 + i * 2, 1), 2),
      ];
      expect(
        YearInTravelData.build(collector, 2026).personaReason,
        'because you visited 5 countries this year',
      );
      final deep = [
        _trip('a', 'FR', DateTime(2020, 5, 1), 2),
        _trip('b', 'FR', DateTime(2026, 4, 1), 9),
      ];
      final d = YearInTravelData.build(deep, 2026);
      expect(d.persona, TravellerPersona.deepDiver);
      expect(d.personaReason, 'because you spent 9 nights in one place');
    });
  });
}
