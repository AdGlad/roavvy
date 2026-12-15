import 'dart:io';
import 'dart:ui' as ui;

import 'package:country_lookup/country_lookup.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/share_card/lit_globe_style.dart';
import 'package:mobile_flutter/features/share_card/share_card_data.dart';
import 'package:mobile_flutter/features/share_card/share_card_renderer.dart';
import 'package:mobile_flutter/features/share_card/share_card_style.dart';
import 'package:shared_models/shared_models.dart';

EffectiveVisitedCountry _visit(
  String code, {
  DateTime? first,
  DateTime? last,
}) => EffectiveVisitedCountry(
  countryCode: code,
  hasPhotoEvidence: first != null,
  firstSeen: first,
  lastSeen: last ?? first,
);

TripRecord _trip(String code, int year, {int month = 3}) => TripRecord(
  id: '$code-$year-$month',
  countryCode: code,
  startedOn: DateTime.utc(year, month, 1),
  endedOn: DateTime.utc(year, month, 9),
  photoCount: 4,
  isManual: false,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ShareCardData.build', () {
    test('empty', () {
      final d = ShareCardData.build(visits: const [], trips: const []);
      expect(d.countryCount, 0);
      expect(d.worldPercentLabel, '0%');
      expect(d.yearsLabel, isNull);
      expect(d.mostVisitedCode, isNull);
      expect(d.continentCount, 0);
    });

    test('one country', () {
      final d = ShareCardData.build(
        visits: [_visit('JP', first: DateTime.utc(2019, 4, 2))],
        trips: [_trip('JP', 2019)],
      );
      expect(d.countryCount, 1);
      expect(d.worldPercentLabel, '0.5%');
      expect(d.yearsLabel, '2019');
      expect(d.continentCount, 1);
      // A single trip is not a "most visited".
      expect(d.mostVisitedCode, isNull);
    });

    test('stats, most visited and first-visit order', () {
      final d = ShareCardData.build(
        visits: [
          _visit('FR', first: DateTime.utc(2014, 6, 1)),
          _visit(
            'JP',
            first: DateTime.utc(2016, 4, 1),
            last: DateTime.utc(2026, 1, 5),
          ),
          _visit('PE', first: DateTime.utc(2026, 2, 1)),
          _visit('AU'),
        ],
        trips: [
          _trip('FR', 2014),
          for (final y in [2016, 2018, 2022, 2024, 2025]) _trip('JP', y),
          _trip('PE', 2026, month: 2),
        ],
        newCodes: const ['PE', 'XX'],
        levelLabel: 'Globetrotter',
      );
      expect(d.countryCount, 4);
      expect(d.worldPercentLabel, '2.1%');
      expect(d.continentCount, 4); // Europe, Asia, South America, Oceania
      expect(d.tripCount, 7);
      expect(d.mostVisitedCode, 'JP');
      expect(d.mostVisitedTrips, 5);
      expect(d.mostVisitedName, 'Japan');
      expect(d.yearsLabel, '2014–2026');
      expect(d.newCodes, {'PE'}); // XX is not visited, so dropped
      expect(d.firstVisitOrder, ['FR', 'JP', 'PE', 'AU']);
    });

    test('codes override the visit list; % caps at 100', () {
      final many = [for (var i = 0; i < 230; i++) 'C$i'];
      final d = ShareCardData.build(
        visits: const [],
        trips: const [],
        codes: many,
      );
      expect(d.countryCount, 230);
      expect(d.worldPercent, 100);
      expect(d.worldPercentLabel, '100%');
    });

    test('copyWith hides level and name', () {
      final d = const ShareCardData(
        visitedCodes: {'GB'},
        levelLabel: 'Explorer',
        displayName: 'Sam',
      ).copyWith(clearLevel: true, clearName: true);
      expect(d.levelLabel, isNull);
      expect(d.displayName, isNull);
    });
  });

  group('LitGlobeStyle', () {
    late List<CountryPolygon> polygons;

    setUpAll(() async {
      final bytes = File('assets/geodata/ne_countries.bin').readAsBytesSync();
      initCountryLookup(Uint8List.fromList(bytes));
      polygons = loadPolygons();
      final font = FontLoader(kShareDisplayFont)
        ..addFont(rootBundle.load('assets/fonts/ArchivoBlack-Regular.ttf'));
      await font.load();
    });

    final data = ShareCardData.build(
      visits: [
        for (final c in [
          'FR',
          'IT',
          'ES',
          'GB',
          'JP',
          'TH',
          'VN',
          'AU',
          'NZ',
          'US',
          'CA',
          'MX',
          'PE',
          'SG',
          'MT',
        ])
          _visit(c, first: DateTime.utc(2014 + c.codeUnitAt(0) % 12, 3, 1)),
      ],
      trips: [
        for (final y in [2016, 2018, 2022, 2024, 2025]) _trip('JP', y),
        _trip('FR', 2014),
        _trip('PE', 2026),
      ],
      newCodes: const ['PE', 'MX'],
      levelLabel: 'Globetrotter',
    );

    for (final format in ShareCardFormat.values) {
      testWidgets('renders a full-size ${format.name} card', (tester) async {
        final style = LitGlobeStyle(polygons);
        final png = await tester.runAsync(
          () => ShareCardRenderer.renderPng(style, data, format),
        );
        expect(png, isNotNull);
        final codec = await tester.runAsync(
          () => ui.instantiateImageCodec(png!),
        );
        final frame = await tester.runAsync(() => codec!.getNextFrame());
        expect(frame!.image.width, format.width);
        expect(frame.image.height, format.height);

        // Keep a copy for eyeballing when SHARE_CARD_OUT is set.
        final out = Platform.environment['SHARE_CARD_OUT'];
        if (out != null) {
          File('$out/lit_globe_${format.name}.png').writeAsBytesSync(png!);
        }
      });
    }

    testWidgets('every animation frame paints', (tester) async {
      final style = LitGlobeStyle(polygons);
      for (final t in [0.0, 0.25, 0.5, 0.8, 1.0]) {
        final image = ShareCardRenderer.renderImage(
          style,
          data,
          ShareCardFormat.story,
          t: t,
        );
        expect(image.width, 1080);
        image.dispose();
      }
    });

    testWidgets('no countries still paints', (tester) async {
      final image = ShareCardRenderer.renderImage(
        LitGlobeStyle(polygons),
        const ShareCardData(visitedCodes: {}),
        ShareCardFormat.post,
      );
      expect(image.height, 1350);
      image.dispose();
    });
  });
}
