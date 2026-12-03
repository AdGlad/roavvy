import 'dart:io';

import 'package:design_forge/design_forge.dart';
import 'package:design_studio/design_studio.dart'
    show PrintSide, PrintZone, SignatureCatalog;
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/commerce/commerce_flag.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/pair_tees_screen.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tees.dart';
import 'package:shared_models/shared_models.dart';

/// M245 — Service Ribbons: a rack of all (or chosen) countries, on the chest
/// by default, any zone allowed.
SignatureRecipe _pack(String id) => SignaturePackCodec.decode(
  File(
    '../../packages/design_studio/assets/signature/$id.pack.json',
  ).readAsStringSync(),
);

final _ribbons = _pack('service_ribbons');
final _single = _pack('torn_flag');

EffectiveVisitedCountry _visit(String cc, DateTime first) =>
    EffectiveVisitedCountry(
      countryCode: cc,
      hasPhotoEvidence: true,
      firstSeen: first,
      lastSeen: first,
    );

/// First visited: ES (2021), JP (2022), FR, IT, CH (2024).
final _visits = [
  _visit('FR', DateTime(2024, 6, 1)),
  _visit('IT', DateTime(2024, 6, 6)),
  _visit('CH', DateTime(2024, 6, 11)),
  _visit('JP', DateTime(2022, 3, 1)),
  _visit('ES', DateTime(2021, 8, 1)),
];

const _oldestFirst = ['ES', 'JP', 'FR', 'IT', 'CH'];

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  test(
    'every country, oldest first, is suggested (first with no journeys)',
    () {
      final s = pairSuggestions(
        trips: const [],
        visits: _visits,
        maxGroup: _ribbons.maxCountries,
      );
      expect(s.first.codes, _oldestFirst);
    },
  );

  test('after the journeys, before the pairs', () {
    final s = pairSuggestions(
      trips: [
        for (final (id, cc, d) in [
          ('fr', 'FR', DateTime(2024, 6, 1)),
          ('it', 'IT', DateTime(2024, 6, 6)),
          ('ch', 'CH', DateTime(2024, 6, 11)),
        ])
          TripRecord(
            id: id,
            countryCode: cc,
            startedOn: d,
            endedOn: d.add(const Duration(days: 3)),
            photoCount: 5,
            isManual: false,
          ),
      ],
      visits: _visits,
      maxGroup: 60,
    );
    expect(s[0].codes, ['FR', 'IT', 'CH']);
    expect(s[1].codes, _oldestFirst);
    expect(s.skip(2).every((g) => g.length == 2), isTrue);
  });

  test('more countries than a design takes: the first ones', () {
    final s = pairSuggestions(trips: const [], visits: _visits, maxGroup: 3);
    expect(s.first.codes, ['ES', 'JP', 'FR']);
  });

  test('a big group names its first three', () {
    expect(groupTitle(['FR', 'IT', 'ES']), 'France, Italy & Spain');
    expect(
      groupTitle(['FR', 'IT', 'ES', 'PT', 'DE', 'AT', 'CH']),
      'France, Italy, Spain & 4 more',
    );
  });

  test('the rack is offered for the group, on the left chest', () {
    final tees = teesForPair([_single, _ribbons], TeeGroup(_oldestFirst));
    final tee = tees.singleWhere((t) => t.pack.id == 'service_ribbons');
    expect(tee.recipe.flagGrid!.isRibbon, isTrue);
    expect(
      [for (final f in tee.recipe.content.flags) f.code],
      [for (final c in _oldestFirst) c.toLowerCase()],
    );
    final layout = teeLayout(tee);
    expect(layout.front?.zone, PrintZone.leftChest);
    expect(layout.back, isNull);
    // Any zone can be chosen instead (the tee page's placement control).
    expect(
      layout.withZone(PrintSide.back, PrintZone.fullBack).back?.zone,
      PrintZone.fullBack,
    );
  });

  testWidgets('All my countries picks every one, oldest first; Clear empties', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final opened = <TeeGroup>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          commerceBuildProvider.overrideWithValue(true),
          commerceRemoteSwitchProvider.overrideWithValue(true),
          signatureCatalogProvider.overrideWith(
            (ref) async => SignatureCatalog([_single, _ribbons]),
          ),
          effectiveVisitsProvider.overrideWith((ref) async => _visits),
          tripListProvider.overrideWith((ref) async => const <TripRecord>[]),
        ],
        child: MaterialApp(
          home: PairTeesScreen(onOpenPair: (_, g) => opened.add(g)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('All my countries'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pair-pick-all')));
    await tester.pump();
    expect(
      find.text('Spain, Japan, France, Italy & Switzerland'),
      findsWidgets,
    );
    await tester.tap(find.byKey(const Key('pair-open')));
    await tester.pump();
    expect(opened.single.codes, _oldestFirst);

    await tester.tap(find.byKey(const Key('pair-clear')));
    await tester.pump();
    expect(
      tester.widget<FilledButton>(find.byKey(const Key('pair-open'))).onPressed,
      isNull,
    );
  });
}
