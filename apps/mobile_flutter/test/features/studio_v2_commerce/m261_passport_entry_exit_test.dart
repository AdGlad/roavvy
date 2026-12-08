import 'dart:io';

import 'package:design_forge/design_forge.dart';
import 'package:design_forge_render/design_forge_render.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/studio_v2_commerce/signature_tees/signature_tees.dart';
import 'package:shared_models/shared_models.dart';

/// M261 — a group passport stamps every trip, an entry and an exit each.
TripRecord _trip(String cc, DateTime start, DateTime end) => TripRecord(
  id: '$cc-${start.toIso8601String()}',
  countryCode: cc,
  startedOn: start,
  endedOn: end,
  photoCount: 3,
  isManual: false,
);

final _zaMzZa = [
  _trip('ZA', DateTime(2024, 3, 1), DateTime(2024, 3, 5)),
  _trip('MZ', DateTime(2024, 3, 5), DateTime(2024, 3, 12)),
  _trip('ZA', DateTime(2024, 3, 12), DateTime(2024, 3, 15)),
];

SignatureRecipe _pack(String file) => SignaturePackCodec.decode(
  File(
    '../../packages/design_studio/assets/signature/$file',
  ).readAsStringSync(),
);

void main() {
  test('ZA→MZ→ZA: 6 stamps, 3 entry and 3 exit, in date order', () {
    final tee =
        teesForPair(
          [_pack('passport_stamps.pack.json')],
          teeGroup('ZA', ['MZ']),
          trips: _zaMzZa,
        ).single;
    final clip = tee.recipe.clip!;
    final refs = PassportLayout.parseTrips(clip.code!, clip.stampMode);
    expect(
      [for (final r in refs) r.slug],
      ['za_entry', 'za_exit', 'mz_entry', 'mz_exit', 'za_entry', 'za_exit'],
    );
    expect(refs.where((r) => r.slug.endsWith('_entry')), hasLength(3));
    expect(refs.where((r) => r.slug.endsWith('_exit')), hasLength(3));
    expect(
      [for (final r in refs) r.date],
      [
        '01 MAR 24',
        '05 MAR 24',
        '05 MAR 24',
        '12 MAR 24',
        '12 MAR 24',
        '15 MAR 24',
      ],
    );
  });

  test('the same country on the same start day is stamped once', () {
    final code = groupPassportTrips(
      ['za', 'mz'],
      [..._zaMzZa, _trip('ZA', DateTime(2024, 3, 1), DateTime(2024, 3, 4))],
    );
    expect(code.split(';'), hasLength(3));
  });

  test('a chosen country with no trip gets one undated entry stamp', () {
    final refs = PassportLayout.parseTrips(
      groupPassportTrips(['za', 'mz', 'sz'], _zaMzZa),
    );
    expect(refs, hasLength(7));
    expect(refs.last.slug, 'sz_entry');
    expect(refs.last.date, isNull);
  });

  test('many trips: no silent cap in the trip list', () {
    final many = [
      for (var y = 1990; y < 2025; y++)
        _trip('ZA', DateTime(y, 1, 1), DateTime(y, 1, 5)),
    ];
    final code = groupPassportTrips(['za', 'mz'], many);
    expect(code.split(';').where((s) => s.startsWith('za|')), hasLength(35));
  });

  test('the passport packs never yield entry-only or uneven scale', () {
    for (final file in [
      'passport_stamps.pack.json',
      'passport_stamp.pack.json',
    ]) {
      final pack = _pack(file);
      for (var i = 0; i < 40; i++) {
        final r =
            pack.isList
                ? SignatureResolver.variationList(pack, ['za', 'mz'], i)
                : SignatureResolver.variation(
                  pack,
                  'za',
                  i,
                  tokens: const {'entry': '01 MAR 24', 'exit': '05 MAR 24'},
                );
        expect(r.clip!.stampMode, 'entryExit', reason: '$file #$i');
        expect(r.clip!.scale, 1.0, reason: '$file #$i');
      }
    }
  });
}
