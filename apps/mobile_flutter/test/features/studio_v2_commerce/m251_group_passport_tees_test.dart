import 'dart:io';
import 'dart:ui' as ui;

import 'package:design_studio/design_studio.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/studio_v2/host/bundle_asset_resolver.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tees.dart';
import 'package:shared_models/shared_models.dart';

/// M251 — Passport Stamps for a group: one passport page with each country's
/// real entry/exit stamps, dated from that country's own latest trip.
TripRecord _trip(String cc, DateTime start, DateTime end) => TripRecord(
  id: '$cc-${start.toIso8601String()}',
  countryCode: cc,
  startedOn: start,
  endedOn: end,
  photoCount: 3,
  isManual: false,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final trips = [
    _trip('ZA', DateTime(2025, 6, 1), DateTime(2025, 6, 9)),
    _trip('ZA', DateTime(2019, 1, 2), DateTime(2019, 1, 5)), // older
    _trip('MZ', DateTime(2025, 6, 9), DateTime(2025, 6, 14)),
    _trip('SZ', DateTime(2025, 6, 14), DateTime(2025, 6, 16)),
  ];

  test("each country's stamps carry its own trips (every trip, M261)", () {
    expect(
      groupPassportTrips(['za', 'mz', 'sz', 'na'], trips),
      'za|02 JAN 19|05 JAN 19;za|01 JUN 25|09 JUN 25;'
      'mz|09 JUN 25|14 JUN 25;sz|14 JUN 25|16 JUN 25;na||',
    );
  });

  testWidgets('South Africa, Mozambique and Eswatini get a passport tee', (
    tester,
  ) async {
    late SignatureTee tee;
    late ui.Image img;
    await tester.runAsync(() async {
      final catalog = await SignatureCatalog.load(
        rootBundle.loadString,
        includeDrafts: true,
      );
      final packs = [
        for (final p in catalog.packs)
          if (p.isPair || (p.isList && p.maxCountries >= 2)) p,
      ];
      final group = teeGroup('ZA', ['MZ', 'SZ']);
      tee = teesForPair(
        packs,
        group,
        trips: trips,
      ).firstWhere((t) => t.pack.id == 'passport_stamps');
      final service = RenderService(createBundleAssetResolver());
      final r = await service.renderFull(tee.recipe, 1200);
      img = r.image;
      final png = r.pngBytes;
      File(
        '${Platform.environment['M251_OUT'] ?? Directory.systemTemp.path}'
        '/za_mz_sz.png',
      ).writeAsBytesSync(png);
    });
    expect(
      tee.recipe.clip!.code,
      'za|02 JAN 19|05 JAN 19;za|01 JUN 25|09 JUN 25;'
      'mz|09 JUN 25|14 JUN 25;sz|14 JUN 25|16 JUN 25',
    );
    expect(img.height, 1200);
  });
}
