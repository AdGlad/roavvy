import 'dart:convert';
import 'dart:io';

import 'package:design_forge/design_forge.dart';
import 'package:test/test.dart';

/// M251 — Passport Stamps for several countries: one passport page with each
/// country's own entry/exit stamps and its own trip dates.
void main() {
  final pack = SignaturePackCodec.decode(
      File('../design_studio/assets/signature/passport_stamps.pack.json')
          .readAsStringSync());

  String code(Map<String, Object?> recipe) =>
      ((recipe['clip'] as Map)['code']) as String;

  // Owner 2026-12-16: no upper limit; the page shrinks the stamps instead.
  test('a group pack of 2 countries or more, no upper limit', () {
    expect(pack.isList, isTrue);
    expect(pack.accepts(1), isFalse);
    expect(pack.accepts(3), isTrue);
    expect(pack.accepts(17), isTrue);
    expect(pack.accepts(SignatureList.maxLength), isTrue);
  });

  test('the Lab fills every country with the sample dates', () {
    final r = pack.instantiateList(['za', 'mz', 'sz']);
    expect(code(r),
        'za|12 MAR 24|26 MAR 24;mz|12 MAR 24|26 MAR 24;sz|12 MAR 24|26 MAR 24');
    expect(r['content'], {
      'flags': [
        {'code': 'za', 'weight': 1.0},
        {'code': 'mz', 'weight': 1.0},
        {'code': 'sz', 'weight': 1.0},
      ],
    });
  });

  test("the app's trips give each country its own dates", () {
    final trips = SignatureRecipe.passportTrips([
      'ZA',
      'mz',
      'sz'
    ], {
      'za': ('01 JUN 25', '09 JUN 25'),
      'sz': ('10 JUN 25', '12 JUN 25'),
    });
    expect(trips, 'za|01 JUN 25|09 JUN 25;mz||;sz|10 JUN 25|12 JUN 25');
    final r = pack
        .instantiateList(['za', 'mz', 'sz'], tokens: {'passportTrips': trips});
    expect(code(r), trips);
  });

  test('the hero is a real recipe, and the dates change only the stamps', () {
    final a = SignatureResolver.heroList(pack, ['za', 'mz', 'sz']);
    final b = SignatureResolver.heroList(pack, [
      'za',
      'mz',
      'sz'
    ], tokens: {
      'passportTrips': 'za|01 JUN 25|09 JUN 25;mz||;sz||',
    });
    expect(a.clip!.shapeId, 'passportPage');
    expect(jsonEncode(a.clip!.toJson()), isNot(jsonEncode(b.clip!.toJson())));
    expect(a.seed, b.seed);
  });

  test('other list packs ignore the token', () {
    final grid = SignaturePackCodec.decode(
        File('../design_studio/assets/signature/flag_grid.pack.json')
            .readAsStringSync());
    expect(
        jsonEncode(grid.instantiateList(['fr', 'jp'])), isNot(contains('|')));
  });
}
