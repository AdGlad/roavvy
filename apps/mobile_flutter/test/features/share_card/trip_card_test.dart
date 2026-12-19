import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/share_card/share_card_data.dart';
import 'package:mobile_flutter/features/share_card/share_card_renderer.dart';
import 'package:mobile_flutter/features/share_card/share_card_style.dart';
import 'package:mobile_flutter/features/share_card/trip_card_style.dart';
import 'package:shared_models/shared_models.dart';

TripRecord _trip({
  DateTime? start,
  DateTime? end,
  int photos = 20,
  double? lat = 41.9,
  double? lng = 12.5,
}) => TripRecord(
  id: 'it1',
  countryCode: 'it',
  startedOn: start ?? DateTime.utc(2023, 4, 2),
  endedOn: end ?? DateTime.utc(2023, 4, 9),
  photoCount: photos,
  isManual: false,
  firstLat: lat,
  firstLng: lng,
  lastLat: lat,
  lastLng: lng,
);

ui.Image _solid(int w, int h, Color c) {
  final r = ui.PictureRecorder();
  ui.Canvas(r).drawRect(
    Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    Paint()..color = c,
  );
  final p = r.endRecording();
  final img = p.toImageSync(w, h);
  p.dispose();
  return img;
}

/// The PNG chunk types in [png], in order.
List<String> _pngChunks(Uint8List png) {
  final out = <String>[];
  final bd = ByteData.sublistView(png);
  var i = 8; // signature
  while (i + 8 <= png.length) {
    final len = bd.getUint32(i);
    out.add(String.fromCharCodes(png.sublist(i + 4, i + 8)));
    i += 12 + len;
  }
  return out;
}

const _empty = ShareCardData(visitedCodes: <String>{});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TripCardData (M333)', () {
    test('from a trip: country, nights, highlights', () {
      final d = TripCardData.fromTrip(
        _trip(),
        isFirstVisit: true,
        unescoCount: 3,
        placeCount: 2,
      );
      expect(d.countryCode, 'IT');
      expect(d.countryName, 'Italy');
      expect(d.nights, 7);
      expect(d.nightsLabel, '7 nights');
      expect(d.highlights, [
        'First visit',
        '7 nights',
        '20 photos',
        '2 regions',
        '3 UNESCO',
      ]);
    });

    test('zero counts are left out; a same-day trip is a day trip', () {
      final day = DateTime.utc(2023, 4, 2);
      final d = TripCardData.fromTrip(_trip(start: day, end: day, photos: 0));
      expect(d.nights, 0);
      expect(d.highlights, ['Day trip']);
      expect(d.dateRangeLabel, '2 Apr 2023');
    });

    test('one night, singular', () {
      final d = TripCardData.fromTrip(
        _trip(
          start: DateTime.utc(2023, 4, 2),
          end: DateTime.utc(2023, 4, 3),
          photos: 1,
        ),
        placeCount: 1,
      );
      expect(d.highlights, ['1 night', '1 photo', '1 region']);
    });

    test('date ranges', () {
      String label(DateTime a, DateTime b) =>
          TripCardData.fromTrip(_trip(start: a, end: b)).dateRangeLabel;
      expect(
        label(DateTime.utc(2023, 4, 2), DateTime.utc(2023, 4, 9)),
        '2–9 Apr 2023',
      );
      expect(
        label(DateTime.utc(2023, 3, 28), DateTime.utc(2023, 4, 4)),
        '28 Mar – 4 Apr 2023',
      );
      expect(
        label(DateTime.utc(2023, 12, 30), DateTime.utc(2024, 1, 2)),
        '30 Dec 2023 – 2 Jan 2024',
      );
    });

    test('share text names the country and month, never coordinates', () {
      final d = TripCardData.fromTrip(_trip());
      expect(d.shareText, contains('Italy'));
      expect(d.shareText, contains('April 2023'));
      expect(d.shareText, isNot(contains('41.9')));
      expect(d.shareText, isNot(contains('12.5')));
    });

    test('at most four photos, in pick order', () {
      expect(TripCardData.clampPhotos([1, 2, 3, 4, 5, 6]), [1, 2, 3, 4]);
      expect(TripCardData.clampPhotos([2, 1]), [2, 1]);
      expect(TripCardData.clampPhotos(<int>[]), isEmpty);
    });
  });

  group('TripCardStyle (M333)', () {
    test('is the "trip" style', () {
      final s = TripCardStyle(TripCardData.fromTrip(_trip()));
      expect(s.id, 'trip');
      expect(s.label, 'Trip');
    });

    test('photo slots tile the photo area without overlap', () {
      final area = TripCardStyle.photoRect(ShareCardFormat.story);
      for (var n = 1; n <= 4; n++) {
        final slots = TripCardStyle.photoSlots(area, n);
        expect(slots, hasLength(n));
        for (final s in slots) {
          expect(area.inflate(0.01).contains(s.topLeft), isTrue);
          expect(area.inflate(0.01).contains(s.bottomRight), isTrue);
        }
        for (var i = 0; i < n; i++) {
          for (var j = i + 1; j < n; j++) {
            final o = slots[i].intersect(slots[j]);
            expect(o.width <= 0 || o.height <= 0, isTrue);
          }
        }
      }
      expect(TripCardStyle.photoSlots(area, 0), isEmpty);
    });

    test('keeps at most four photos', () {
      final imgs = [
        for (var i = 0; i < 6; i++) _solid(4, 4, const Color(0xFFFF0000)),
      ];
      final s = TripCardStyle(TripCardData.fromTrip(_trip()), photos: imgs);
      expect(s.photos, hasLength(4));
      for (final i in imgs) {
        i.dispose();
      }
    });

    for (final format in ShareCardFormat.values) {
      test(
        'renders a full-size PNG with no metadata chunks (${format.name})',
        () async {
          final photos = [
            _solid(300, 200, const Color(0xFFFF0000)),
            _solid(200, 300, const Color(0xFF0000FF)),
          ];
          for (final style in [
            TripCardStyle(TripCardData.fromTrip(_trip())), // flag fallback
            TripCardStyle(
              TripCardData.fromTrip(_trip(), isFirstVisit: true),
              photos: photos,
            ),
          ]) {
            final png = await ShareCardRenderer.renderPng(
              style,
              _empty,
              format,
            );
            final chunks = _pngChunks(png);
            expect(chunks.first, 'IHDR');
            final bd = ByteData.sublistView(png);
            expect(bd.getUint32(16), format.width);
            expect(bd.getUint32(20), format.height);
            // Pixels only: no EXIF or text chunks that could carry a location.
            for (final c in chunks) {
              expect(['eXIf', 'tEXt', 'iTXt', 'zTXt'], isNot(contains(c)));
            }
          }
          for (final p in photos) {
            p.dispose();
          }
        },
      );
    }
  });
}
