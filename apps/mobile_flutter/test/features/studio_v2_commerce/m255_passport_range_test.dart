import 'dart:io';

import 'package:design_forge/design_forge.dart';
import 'package:design_studio/design_studio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tee_screen.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/studio_v2/host/bundle_asset_resolver.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tees.dart';
import 'package:shared_models/shared_models.dart';

/// M255 — the group passport: an entry AND an exit stamp for every trip
/// (a missing artwork gets the built-in stamp, never a gap), and a choice of
/// years.
TripRecord _trip(String cc, DateTime start, DateTime end) => TripRecord(
  id: '$cc-${start.toIso8601String()}',
  countryCode: cc,
  startedOn: start,
  endedOn: end,
  photoCount: 3,
  isManual: false,
);

final _trips = [
  _trip('ZA', DateTime(2019, 3, 1), DateTime(2019, 3, 10)),
  _trip('MZ', DateTime(2019, 3, 10), DateTime(2019, 3, 15)),
  _trip('ZA', DateTime(2023, 6, 1), DateTime(2023, 6, 9)),
  _trip('MZ', DateTime(2023, 6, 9), DateTime(2023, 6, 14)),
  _trip('FR', DateTime(2022, 1, 1), DateTime(2022, 1, 5)), // not in group
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('which trips a group passport stamps', () {
    test('by default, every trip (M261), oldest first', () {
      expect(
        groupPassportTrips(['za', 'mz'], _trips),
        'za|01 MAR 19|10 MAR 19;mz|10 MAR 19|15 MAR 19;'
        'za|01 JUN 23|09 JUN 23;mz|09 JUN 23|14 JUN 23',
      );
    });

    test('a year range keeps only the trips that started in it', () {
      expect(
        groupPassportTrips(
          ['za', 'mz'],
          _trips,
          years: const PassportYears(2023, 2023),
        ),
        'za|01 JUN 23|09 JUN 23;mz|09 JUN 23|14 JUN 23',
      );
    });

    test('a year range stamps every trip in it, oldest first', () {
      expect(
        groupPassportTrips(
          ['za', 'mz'],
          _trips,
          years: const PassportYears(2019, 2023),
        ),
        'za|01 MAR 19|10 MAR 19;mz|10 MAR 19|15 MAR 19;'
        'za|01 JUN 23|09 JUN 23;mz|09 JUN 23|14 JUN 23',
      );
    });

    test('a chosen country with no trip in the range keeps its stamps', () {
      expect(
        groupPassportTrips(
          ['za', 'mz', 'sz'],
          _trips,
          years: const PassportYears(2019, 2019),
        ),
        'za|01 MAR 19|10 MAR 19;mz|10 MAR 19|15 MAR 19;sz||',
      );
    });

    test('a long range keeps every trip: no fixed cap (M261)', () {
      final many = [
        for (var y = 2000; y < 2020; y++)
          _trip('ZA', DateTime(y, 1, 1), DateTime(y, 1, 5)),
      ];
      final code = groupPassportTrips(
        ['za', 'mz'],
        many,
        years: const PassportYears(2000, 2019),
      );
      final segments = code.split(';');
      expect(segments.where((s) => s.startsWith('za|')), hasLength(20));
      expect(segments.first, startsWith('za|01 JAN 00'));
      expect(segments.last, 'mz||');
    });

    test("the years to choose from are the group's own", () {
      expect(passportTripYears(['za', 'mz'], _trips), [2019, 2023]);
    });
  });

  testWidgets('South Africa + Mozambique: four stamps, entry and exit each', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final catalog = await SignatureCatalog.load(
        rootBundle.loadString,
        includeDrafts: true,
      );
      final packs = [
        for (final p in catalog.packs)
          if (p.isPair || (p.isList && p.maxCountries >= 2)) p,
      ];
      final tee = teesForPair(
        packs,
        teeGroup('ZA', ['MZ']),
        trips: _trips,
      ).firstWhere((t) => t.pack.id == 'passport_stamps');
      final service = RenderService(createBundleAssetResolver());
      final out = Platform.environment['M255_OUT'];
      for (final years in [null, const PassportYears(2019, 2023)]) {
        final t =
            years == null
                ? tee
                : teesForPair(
                  packs,
                  teeGroup('ZA', ['MZ']),
                  trips: _trips,
                  years: years,
                ).firstWhere((t) => t.pack.id == 'passport_stamps');
        final r = await service.renderFull(t.recipe, 1200);
        if (out != null) {
          File(
            '$out/za_mz_${years ?? 'latest'}.png',
          ).writeAsBytesSync(r.pngBytes);
        }
      }
    });
  });

  group('choosing the years on the tee page', () {
    final pack = SignaturePackCodec.decode(
      File(
        '../../packages/design_studio/assets/signature/passport_stamps.pack.json',
      ).readAsStringSync(),
    );
    final group = teeGroup('ZA', ['MZ']);

    testWidgets('every trip by default; a range re-stamps the tee', (
      tester,
    ) async {
      final container = ProviderContainer(
        overrides: [
          pairPacksProvider.overrideWithValue([pack]),
          tripListProvider.overrideWith((ref) async => _trips),
        ],
      );
      addTearDown(container.dispose);
      await container.read(tripListProvider.future);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(body: PassportYearsPicker(group: group)),
          ),
        ),
      );
      await tester.pump();
      String code() =>
          container
              .read(signaturePairTeesProvider(group))
              .single
              .recipe
              .clip!
              .code!;

      expect(find.byKey(const Key('passport-years')), findsOneWidget);
      expect(
        code(),
        'za|01 MAR 19|10 MAR 19;mz|10 MAR 19|15 MAR 19;'
          'za|01 JUN 23|09 JUN 23;mz|09 JUN 23|14 JUN 23',
      );

      await tester.tap(find.byKey(const Key('passport-choose')));
      await tester.pump();
      expect(container.read(passportYearsProvider(group)), isNotNull);
      expect(find.byKey(const Key('passport-range')), findsOneWidget);
      expect(find.textContaining('2019–2023 · 4 trips'), findsOneWidget);
      expect(code().split(';'), hasLength(4));

      await tester.tap(find.byKey(const Key('passport-latest')));
      await tester.pump();
      expect(
        code(),
        'za|01 MAR 19|10 MAR 19;mz|10 MAR 19|15 MAR 19;'
          'za|01 JUN 23|09 JUN 23;mz|09 JUN 23|14 JUN 23',
      );
    });
  });
}
