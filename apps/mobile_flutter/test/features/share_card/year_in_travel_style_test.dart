import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/journey/model/year_in_travel.dart';
import 'package:mobile_flutter/features/share_card/share_card_style.dart';
import 'package:mobile_flutter/features/share_card/year_in_travel_style.dart';
import 'package:shared_models/shared_models.dart';

TripRecord _trip(String id, String cc, DateTime start, int nights) =>
    TripRecord(
      id: id,
      countryCode: cc,
      startedOn: start,
      endedOn: DateTime(start.year, start.month, start.day + nights),
      photoCount: 3,
      isManual: false,
      firstLat: 40,
      firstLng: 10,
      lastLat: 41,
      lastLng: 11,
    );

void _paintAll(YearInTravelData d) {
  final map = YearInTravelSlideStyle.yearMapData(d);
  for (final k in YearInTravelSlideStyle.slidesFor(d)) {
    for (final f in ShareCardFormat.values) {
      final rec = ui.PictureRecorder();
      final canvas = ui.Canvas(rec);
      YearInTravelSlideStyle(d, k).paint(canvas, map, f);
      rec.endRecording().dispose();
    }
  }
}

void main() {
  final trips = [
    _trip('a', 'FR', DateTime(2023, 5, 1), 3),
    _trip('b', 'FR', DateTime(2026, 2, 1), 2),
    _trip('c', 'IT', DateTime(2026, 4, 1), 9),
    _trip('d', 'CH', DateTime(2026, 4, 11), 2),
    _trip('e', 'JP', DateTime(2026, 9, 1), 5),
  ];

  test('every slide paints for a travel year, a home year and an empty '
      'account (golden-free smoke test)', () {
    _paintAll(YearInTravelData.build(trips, 2026));
    _paintAll(YearInTravelData.build(trips, 2025));
    _paintAll(YearInTravelData.build(const [], 2026));
  });

  test('slide ids are distinct and name the year', () {
    final d = YearInTravelData.build(trips, 2026);
    final ids = [
      for (final k in YearInTravelSlideStyle.slidesFor(d))
        YearInTravelSlideStyle(d, k).id,
    ];
    expect(ids.toSet(), hasLength(ids.length));
    expect(ids, hasLength(greaterThanOrEqualTo(7)));
    expect(ids.every((id) => id.startsWith('year_2026_')), isTrue);
  });

  test('map data lights this year, or every country in a home year', () {
    final d = YearInTravelData.build(trips, 2026);
    expect(YearInTravelSlideStyle.yearMapData(d).visitedCodes, {
      'FR',
      'IT',
      'CH',
      'JP',
    });
    final home = YearInTravelData.build(trips, 2027);
    expect(home.isHomeYear, isTrue);
    expect(YearInTravelSlideStyle.yearMapData(home).visitedCodes, {
      'FR',
      'IT',
      'CH',
      'JP',
    });
  });

  test('every persona has a glyph', () {
    for (final p in TravellerPersona.values) {
      expect(YearInTravelSlideStyle.personaGlyph(p), isNotEmpty);
    }
  });
}
