import 'dart:io';

import 'package:design_forge/design_forge.dart';
import 'package:design_studio/design_studio.dart' show SignatureCatalog;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/my_tees_screen.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tees.dart';
import 'package:shared_models/shared_models.dart';

/// M257 — one year range, at the top of the Tees tab, for every design: it
/// keeps only the countries visited in those years and dates the passport
/// stamps from those years' trips.
TripRecord _trip(String cc, int year) => TripRecord(
  id: '$cc-$year',
  countryCode: cc,
  startedOn: DateTime(year, 5, 1),
  endedOn: DateTime(year, 5, 9),
  photoCount: 3,
  isManual: false,
);

EffectiveVisitedCountry _visit(String cc, int year) => EffectiveVisitedCountry(
  countryCode: cc,
  hasPhotoEvidence: true,
  firstSeen: DateTime(year, 5, 1),
  lastSeen: DateTime(year, 5, 9),
);

final _trips = [
  _trip('FR', 2015),
  _trip('JP', 2019),
  _trip('ZA', 2023),
  _trip('MZ', 2023),
  _trip('FR', 2023),
];
final _visits = [
  _visit('FR', 2015),
  _visit('JP', 2019),
  _visit('ZA', 2023),
  _visit('MZ', 2023),
  _visit('IS', 2010), // added by hand: no dated trip
];

SignatureRecipe _pack(String id) => SignaturePackCodec.decode(
  File(
    '../../packages/design_studio/assets/signature/$id.pack.json',
  ).readAsStringSync(),
);

ProviderContainer _container() {
  final c = ProviderContainer(
    overrides: [
      tripListProvider.overrideWith((ref) async => _trips),
      effectiveVisitsProvider.overrideWith((ref) async => _visits),
      signatureCatalogProvider.overrideWith(
        (ref) async =>
            SignatureCatalog([_pack('passport_stamp'), _pack('flag_grid')]),
      ),
      showDraftDesignsProvider.overrideWithValue(true),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('trips and countries narrow to the years', () {
    const y = PassportYears(2019, 2023);
    expect(tripsInYears(_trips, y).map((t) => t.countryCode), [
      'JP',
      'ZA',
      'MZ',
      'FR',
    ]);
    // France's 2023 trip counts; Iceland (added by hand, no trip) doesn't.
    expect(visitsInYears(_visits, _trips, y).map((v) => v.countryCode), [
      'FR',
      'JP',
      'ZA',
      'MZ',
    ]);
    expect(visitsInYears(_visits, _trips, null), hasLength(5));
  });

  test(
    'the Tees grid, the chooser and the journeys follow the years',
    () async {
      final c = _container();
      await c.read(tripListProvider.future);
      await c.read(effectiveVisitsProvider.future);
      await c.read(signatureCatalogProvider.future);
      expect(await c.read(myTeesProvider.future), hasLength(5));

      c.read(teeYearsProvider.notifier).state = const PassportYears(2023, 2023);
      // M260: nothing is removed — out-of-range countries are greyed out.
      expect(await c.read(myTeesProvider.future), hasLength(5));
      expect(c.read(pairCountriesProvider), hasLength(5));
      expect(c.read(teeYearsScopeProvider).inRange, {'ZA', 'MZ', 'FR'});
      for (final g in c.read(pairSuggestionsProvider)) {
        expect({'ZA', 'MZ', 'FR'}.containsAll(g.codes), isTrue, reason: '$g');
      }
      expect(c.read(tripYearsProvider), [2015, 2019, 2023]);
    },
  );

  test("a country's passport stamps its latest trip in the years", () async {
    final c = _container();
    await c.read(tripListProvider.future);
    await c.read(signatureCatalogProvider.future);
    String code() =>
        c
            .read(signatureTeesProvider('FR'))
            .firstWhere((t) => t.pack.id == 'passport_stamp')
            .recipe
            .clip!
            .code!;
    expect(code(), contains('01 MAY 23')); // latest overall
    c.read(teeYearsProvider.notifier).state = const PassportYears(2010, 2016);
    expect(code(), contains('01 MAY 15')); // latest within 2010–2016
    // M260: no trip in the years, no passport (no fallback outside them).
    c.read(teeYearsProvider.notifier).state = const PassportYears(2019, 2019);
    expect(
      c.read(signatureTeesProvider('FR')).map((t) => t.pack.id),
      isNot(contains('passport_stamp')),
    );
  });

  testWidgets('the slider sets the years; "All years" clears them', (
    tester,
  ) async {
    final c = _container();
    await c.read(tripListProvider.future);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: const MaterialApp(home: Scaffold(body: TeeYearsBar())),
      ),
    );
    await tester.pump();
    expect(find.text('All years (2015–2023)'), findsOneWidget);
    expect(find.byKey(const Key('tee-years-slider')), findsOneWidget);

    c.read(teeYearsProvider.notifier).state = const PassportYears(2019, 2023);
    await tester.pump();
    expect(find.text('2019–2023'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tee-years-reset')));
    await tester.pump();
    expect(c.read(teeYearsProvider), isNull);
  });
}
