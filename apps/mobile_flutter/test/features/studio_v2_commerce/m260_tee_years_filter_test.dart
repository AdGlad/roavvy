import 'dart:io';

import 'package:design_forge/design_forge.dart';
import 'package:design_studio/design_studio.dart' show SignatureCatalog;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/my_tees_screen.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/pair_tees_screen.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tee_screen.dart'
    show TeeYearsNote;
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tees.dart';
import 'package:shared_models/shared_models.dart';

/// M260 — the Tees tab's year range greys out countries outside it (never
/// hides them) and shapes every design: two-country designs need both
/// countries in range, group designs show only those in range, and passports
/// stamp only trips in range.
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

/// A test-only two-country pack (no two-country pack ships): the torn-flag
/// recipe with a second flag.
SignatureRecipe _pairPack() {
  final single = _pack('torn_flag');
  final json = deepCopyJson(single.base) as Map<String, Object?>;
  (json['content']! as Map<String, Object?>)['flags'] = [
    {'code': '{{countryA}}', 'weight': 1.0},
    {'code': '{{countryB}}', 'weight': 1.0},
  ];
  return SignatureRecipe(
    id: 'test_pair',
    title: 'Test Pair',
    version: 1,
    status: SignatureStatus.draft,
    base: json,
    countries: 2,
    samplePairs: const ['us+co'],
  );
}

List<Override> _overrides({List<TripRecord>? trips}) => [
  tripListProvider.overrideWith((ref) async => trips ?? _trips),
  effectiveVisitsProvider.overrideWith((ref) async => _visits),
  signatureCatalogProvider.overrideWith(
    (ref) async => SignatureCatalog([
      _pack('passport_stamp'),
      _pack('passport_stamps'),
      _pack('flag_grid'),
    ]),
  ),
  showDraftDesignsProvider.overrideWithValue(true),
  // No rendering: previews show their placeholder.
  signatureTeeRenderServiceProvider.overrideWithValue(null),
];

Future<ProviderContainer> _container({List<TripRecord>? trips}) async {
  final c = ProviderContainer(overrides: _overrides(trips: trips));
  addTearDown(c.dispose);
  await c.read(tripListProvider.future);
  await c.read(effectiveVisitsProvider.future);
  await c.read(signatureCatalogProvider.future);
  return c;
}

List<String> _flags(SignatureTee t) => [
  for (final f in t.recipe.content.flags) f.code.toUpperCase(),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the scope', () {
    test('out-of-range countries are flagged, not removed', () async {
      final c = await _container();
      c.read(teeYearsProvider.notifier).state = const PassportYears(2023, 2023);
      final scope = c.read(teeYearsScopeProvider);
      expect(scope.inRange, {'ZA', 'MZ', 'FR'});
      expect(scope.trips.map((t) => t.id), ['ZA-2023', 'MZ-2023', 'FR-2023']);
      expect(scope.contains('za'), isTrue);
      expect(scope.greyedCaption('ZA'), isNull);
      expect(scope.greyedCaption('JP'), 'No trips in 2023');
      expect(scope.greyedCaption('IS'), 'No trip dates');

      // Nothing removed: every grid and the chooser still list all five.
      expect(await c.read(myTeesProvider.future), hasLength(5));
      expect(c.read(pairCountriesProvider), hasLength(5));
      // Suggested journeys only use countries in range.
      for (final g in c.read(pairSuggestionsProvider)) {
        expect(g.codes.every(scope.contains), isTrue, reason: '$g');
      }
    });

    test('every country is in range for all years', () {
      final scope = teeYearsScope(_trips, null);
      expect(scope.contains('IS'), isTrue);
      expect(scope.greyedCaption('JP'), isNull);
      expect(scope.trips, hasLength(5));
    });

    test('picks are pruned when the range narrows', () {
      final scope = teeYearsScope(_trips, const PassportYears(2023, 2023));
      expect(prunePicks(['JP', 'ZA', 'IS', 'MZ'], scope), ['ZA', 'MZ']);
      expect(prunePicks(['JP', 'ZA'], teeYearsScope(_trips, null)), [
        'JP',
        'ZA',
      ]);
    });
  });

  group('designs follow the years', () {
    test('a two-country design only when both are in range', () {
      final pair = _pairPack();
      final narrow = teeYearsScope(_trips, const PassportYears(2023, 2023));
      expect(
        teesForPair([pair], teePair('ZA', 'MZ'), scope: narrow),
        hasLength(1),
      );
      expect(teesForPair([pair], teePair('ZA', 'JP'), scope: narrow), isEmpty);
      expect(teesForPair([pair], teePair('ZA', 'JP')), hasLength(1));
    });

    test('a group list design shows only the countries in range', () {
      final grid = _pack('flag_grid');
      final narrow = teeYearsScope(_trips, const PassportYears(2023, 2023));
      final group = TeeGroup(['ZA', 'JP', 'MZ']);
      expect(_flags(teesForPair([grid], group).single), ['ZA', 'JP', 'MZ']);
      expect(_flags(teesForPair([grid], group, scope: narrow).single), [
        'ZA',
        'MZ',
      ]);
      // Fewer than two in range: no group design at all.
      expect(
        teesForPair([grid], TeeGroup(['ZA', 'JP', 'IS']), scope: narrow),
        isEmpty,
      );
    });

    test('the group passport gets only in-range countries and trips', () async {
      final c = await _container();
      final group = TeeGroup(['FR', 'JP', 'ZA']);
      String code() =>
          c
              .read(signaturePairTeesProvider(group))
              .firstWhere((t) => t.pack.id == 'passport_stamps')
              .recipe
              .clip!
              .code!;
      c.read(teeYearsProvider.notifier).state = const PassportYears(2020, 2023);
      final stamps = code();
      expect(stamps, isNot(contains('jp')));
      expect(stamps, isNot(contains('15'))); // France's 2015 trip
      expect(stamps.split(';').map((s) => s.split('|').first).toSet(), {
        'fr',
        'za',
      });
      for (final s in stamps.split(';')) {
        expect(s.split('|')[1], endsWith('23'), reason: s);
      }
    });

    test(
      'a single-country passport has no fallback outside the range',
      () async {
        final c = await _container();
        List<String> ids(String cc) => [
          for (final t in c.read(signatureTeesProvider(cc))) t.pack.id,
        ];
        expect(ids('JP'), contains('passport_stamp'));
        c.read(teeYearsProvider.notifier).state = const PassportYears(
          2023,
          2023,
        );
        expect(ids('JP'), isNot(contains('passport_stamp')));
        expect(ids('FR'), contains('passport_stamp'));
        final fr =
            c
                .read(signatureTeesProvider('FR'))
                .firstWhere((t) => t.pack.id == 'passport_stamp')
                .recipe
                .clip!
                .code!;
        expect(fr, contains('01 MAY 23'));
      },
    );
  });

  test('a single-country passport stamps every trip, oldest first', () async {
    final c = await _container();
    String code() =>
        c
            .read(signatureTeesProvider('FR'))
            .firstWhere((t) => t.pack.id == 'passport_stamp')
            .recipe
            .clip!
            .code!;
    expect(code(), 'fr|01 MAY 15|09 MAY 15;fr|01 MAY 23|09 MAY 23');
    c.read(teeYearsProvider.notifier).state = const PassportYears(2010, 2016);
    expect(code(), 'fr|01 MAY 15|09 MAY 15');
  });

  group('widgets', () {
    testWidgets('the passport note says every trip, then every trip in range', (
      tester,
    ) async {
      final c = await tester.runAsync(_container);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c!,
          child: const MaterialApp(home: Scaffold(body: TeeYearsNote())),
        ),
      );
      expect(find.text('Stamps every trip'), findsOneWidget);
      expect(find.byKey(const Key('tee-years-all')), findsNothing);
      c.read(teeYearsProvider.notifier).state = const PassportYears(2019, 2023);
      await tester.pump();
      expect(find.text('Stamps every trip in 2019–2023'), findsOneWidget);
      await tester.tap(find.byKey(const Key('tee-years-all')));
      await tester.pump();
      expect(c.read(teeYearsProvider), isNull);
    });

    testWidgets('a greyed tile is not tappable and shows its caption', (
      tester,
    ) async {
      final c = await tester.runAsync(() async {
        final c = await _container();
        await c.read(myTeesProvider.future);
        return c;
      });
      c!.read(teeYearsProvider.notifier).state = const PassportYears(
        2023,
        2023,
      );
      final opened = <String>[];
      await tester.binding.setSurfaceSize(const Size(430, 2000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp(
            home: MyTeesScreen(onOpenTee: (_, cc) => opened.add(cc)),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.byKey(const Key('my-tee-JP')), findsOneWidget);
      expect(find.byKey(const Key('my-tee-greyed-JP')), findsOneWidget);
      expect(find.text('No trips in 2023'), findsOneWidget);
      expect(find.text('No trip dates'), findsOneWidget); // Iceland
      expect(find.byKey(const Key('my-tee-greyed-ZA')), findsNothing);

      await tester.tap(find.byKey(const Key('my-tee-JP')));
      await tester.pump();
      expect(opened, isEmpty);
      await tester.tap(find.byKey(const Key('my-tee-ZA')));
      await tester.pump();
      expect(opened, ['ZA']);
    });

    testWidgets('the chooser greys out chips and drops picks out of range', (
      tester,
    ) async {
      final c = await tester.runAsync(_container);
      await tester.binding.setSurfaceSize(const Size(430, 2000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c!,
          child: MaterialApp(home: PairTeesScreen(onOpenPair: (_, __) {})),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('tee-years')), findsOneWidget);

      await tester.tap(find.byKey(const Key('pair-pick-JP')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('pair-pick-ZA')));
      await tester.pump();
      expect(find.text('Japan & South Africa'), findsOneWidget);

      c.read(teeYearsProvider.notifier).state = const PassportYears(2023, 2023);
      await tester.pump();
      expect(find.text('South Africa & …'), findsOneWidget);
      expect(
        tester
            .widget<FilterChip>(find.byKey(const Key('pair-pick-JP')))
            .onSelected,
        isNull,
      );
      expect(
        tester
            .widget<FilterChip>(find.byKey(const Key('pair-pick-MZ')))
            .onSelected,
        isNotNull,
      );
    });

    testWidgets('the bar shows with one dated year, without handles', (
      tester,
    ) async {
      final c = await tester.runAsync(
        () => _container(trips: [_trip('ZA', 2023), _trip('MZ', 2023)]),
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c!,
          child: const MaterialApp(home: Scaffold(body: TeeYearsBar())),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('tee-years')), findsOneWidget);
      expect(find.text('2023'), findsOneWidget);
      expect(find.byKey(const Key('tee-years-slider')), findsNothing);
    });
  });
}
