import 'dart:io';

import 'package:design_forge/design_forge.dart';
import 'package:test/test.dart';

/// M237 — the two-country designs as group packs: list packs of two or more
/// countries, capped per design.
SignatureRecipe _load(String id) => SignaturePackCodec.decode(
    File('../design_studio/assets/signature/$id.pack.json').readAsStringSync());

const _groupIds = [
  'curtain_split',
  'diagonal_split',
  'shared_heart',
  'twin_hearts',
];

/// A minimal pair pack (test only).
SignatureRecipe _pair() {
  final json = DesignRecipe(
    seed: 1,
    content: RecipeContent(flags: [FlagRef('us'), FlagRef('co')]),
    composition: const Composition(
      family: DesignFamily.duoBlend,
      orientation: Orientation.portrait,
    ),
  ).toJson()
    ..remove('recipeId')
    ..remove('provenance');
  RecipePath('content.flags.0.code').write(json, '{{countryA}}');
  RecipePath('content.flags.1.code').write(json, '{{countryB}}');
  return SignatureRecipe(
    id: 'test_pair',
    title: 'Test Pair',
    version: 1,
    status: SignatureStatus.draft,
    base: json,
    countries: 2,
    samplePairs: const ['us+co', 'fr+it'],
    envelope: VariationEnvelope({
      'seed': const NumRange(1, 1000000, integer: true),
    }),
  );
}

void main() {
  group('asGroupPack', () {
    test('the same design: its two-country hero is the pair hero', () {
      final pair = _pair();
      final group = pair.asGroupPack(maxCountries: 4);
      expect(group.isList, isTrue);
      expect(group.minCountries, 2);
      expect(group.maxCountries, 4);
      expect(group.sampleLists, ['us,co', 'fr,it']);
      expect(
        SignatureResolver.heroList(group, ['fr', 'it']).recipeId,
        SignatureResolver.heroPair(pair, 'fr', 'it').recipeId,
      );
      // More countries: one flag each, in order.
      final four = group.instantiateList(['fr', 'it', 'es', 'pt']);
      expect(
        [for (final f in (four['content']! as Map)['flags'] as List) f['code']],
        ['fr', 'it', 'es', 'pt'],
      );
    });

    test('only pair packs convert', () {
      final group = _pair().asGroupPack(maxCountries: 3);
      expect(() => group.asGroupPack(maxCountries: 3), throwsStateError);
    });

    test(
        'group lock keys: the pairs as lists, then 3..max of the sample '
        'order', () {
      final group = _pair().asGroupPack(maxCountries: 4);
      expect(group.groupLockKeys(const ['us+co']), [
        'us,co',
        SignatureList(SignatureList.sampleOrder.take(3)).key,
        SignatureList(SignatureList.sampleOrder.take(4)).key,
      ]);
    });
  });

  group('count bounds', () {
    test('accepts: exactly 1 or 2 for single/pair packs, min..max for lists',
        () {
      final pair = _pair();
      expect(pair.accepts(2), isTrue);
      expect(pair.accepts(3), isFalse);
      final group = pair.asGroupPack(maxCountries: 5);
      expect([for (var n = 1; n <= 6; n++) group.accepts(n)],
          [false, true, true, true, true, false]);
    });

    test('refuses bad bounds, out-of-bounds keys and sample lists', () {
      final group = _pair().asGroupPack(maxCountries: 3);
      expect(() => group.copyWith(minCountries: 4), throwsFormatException);
      expect(() => group.copyWith(maxCountries: 61), throwsFormatException);
      expect(() => group.copyWith(minCountries: 0), throwsFormatException);
      expect(() => group.copyWith(locks: {'us,co,fr,it': 'x'}),
          throwsFormatException);
      expect(() => group.copyWith(sampleLists: ['us']), throwsFormatException);
      // Bounds and sample lists are list-pack fields only.
      expect(() => _pair().copyWith(maxCountries: 3), throwsFormatException);
      expect(() => _pair().copyWith(sampleLists: ['us,co']),
          throwsFormatException);
    });

    test('validated and opened with a list that fits its bounds', () {
      final group = _pair().asGroupPack(maxCountries: 2, sampleLists: []);
      expect(group.firstList.length, 2);
      expect(group.sampleListsOrDefault.every((l) => l.length == 2), isTrue);
    });

    test('round-trips through the pack file', () {
      final group = _pair().asGroupPack(maxCountries: 5);
      final back = SignaturePackCodec.decode(SignaturePackCodec.encode(group));
      expect(back.minCountries, 2);
      expect(back.maxCountries, 5);
      expect(back.sampleLists, group.sampleLists);
      expect(SignaturePackCodec.encode(back), SignaturePackCodec.encode(group));
    });
  });

  group('the bundled two-country designs', () {
    for (final id in _groupIds) {
      test('$id is a group pack of 2+ countries, locked at its lock lists', () {
        final p = _load(id);
        expect(p.isList, isTrue);
        expect(p.minCountries, 2);
        expect(p.maxCountries, greaterThanOrEqualTo(2));
        expect(p.accepts(2), isTrue);
        for (final e in p.locks.entries) {
          expect(SignatureResolver.heroFor(p, e.key).recipeId, e.value,
              reason: '$id lock ${e.key}');
        }
      });
    }

    test('Heart Wall starts at three countries (two is Twin Hearts)', () {
      final p = _load('heart_wall');
      expect(p.minCountries, 3);
      expect(p.accepts(2), isFalse);
    });
  });
}
