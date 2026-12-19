// M374 — Heritage Daily learning card words and stats v2 (pure).

import 'package:shared_models/shared_models.dart';
import 'package:test/test.dart';

void main() {
  group('criteria i–x', () {
    test('every criterion has a short plain sentence', () {
      const codes = ['i', 'ii', 'iii', 'iv', 'v', 'vi', 'vii', 'viii', 'ix', 'x'];
      for (final c in codes) {
        final s = HeritageLearning.criterionSentence(c);
        expect(s, isNotNull, reason: c);
        expect(s!.length, lessThanOrEqualTo(80), reason: c);
        expect(s.toLowerCase(), isNot(contains('criterion')));
      }
      expect(HeritageLearning.criteriaSentences, hasLength(10));
      expect(HeritageLearning.criterionSentence('vii'),
          'Exceptional natural beauty');
    });

    test('accepts "(vii)", " VII " and rejects unknown codes', () {
      expect(HeritageLearning.criterionSentence('(vii)'),
          'Exceptional natural beauty');
      expect(HeritageLearning.criterionSentence(' VII '),
          'Exceptional natural beauty');
      expect(HeritageLearning.criterionSentence('xi'), isNull);
      expect(HeritageLearning.criterionSentence(''), isNull);
    });

    test('whySentences: i–x order, no duplicates, unknown skipped', () {
      expect(
        HeritageLearning.whySentences(['x', 'iii', '(iii)', 'zz', 'i']),
        [
          HeritageLearning.criteriaSentences['i'],
          HeritageLearning.criteriaSentences['iii'],
          HeritageLearning.criteriaSentences['x'],
        ],
      );
      expect(HeritageLearning.whySentences(const []), isEmpty);
    });
  });

  group('memorable line', () {
    test('hook wins when present', () {
      expect(
        HeritageLearning.memorableLine(
          hook: '  Gray whales travel 10,000 km to calve here.  ',
          description: 'Something else. More.',
        ),
        'Gray whales travel 10,000 km to calve here.',
      );
    });

    test('blank hook falls back to the first sentence', () {
      expect(
        HeritageLearning.memorableLine(
          hook: '   ',
          description:
              'The 65m-tall Minaret of Jam is a graceful, soaring structure, '
              'dating back to the 12th century. Covered in elaborate brickwork.',
        ),
        'The 65m-tall Minaret of Jam is a graceful, soaring structure, '
        'dating back to the 12th century.',
      );
    });

    test('fallback strips HTML and skips abbreviations', () {
      expect(
        HeritageLearning.memorableLine(
          description: '<p>The church of St. Mary was built c. 1200 by '
              'J. Smith. It burned later.</p>',
        ),
        'The church of St. Mary was built c. 1200 by J. Smith.',
      );
    });

    test('long sentences are cut at a word to ≤ 140 chars with …', () {
      final long = List.filled(40, 'word').join(' ');
      final line = HeritageLearning.memorableLine(description: long)!;
      expect(line.length, lessThanOrEqualTo(140));
      expect(line, endsWith('…'));
      expect(line, isNot(contains('wor…')));
    });

    test('nothing to say → null', () {
      expect(HeritageLearning.memorableLine(), isNull);
      expect(HeritageLearning.memorableLine(hook: '', description: ' '),
          isNull);
    });
  });

  group('stats v2', () {
    HeritageDayRow row(String id, bool solved, int clues) =>
        (date: '2026-12-01', siteId: id, solved: solved, cluesUsed: clues);

    final rows = [
      row('a', true, 1), // 3★ Africa
      row('b', true, 2), // 3★ Europe
      row('c', true, 3), // 2★ Europe
      row('d', true, 5), // 1★ Africa
      row('e', false, 5), // miss Africa
      row('f', true, 4), // 2★ unknown region
    ];
    String? regionOf(String id) => switch (id) {
          'a' || 'd' || 'e' => 'Africa',
          'b' || 'c' => 'Europe and North America',
          _ => null,
        };

    test('star distribution counts', () {
      final d = HeritageStats.distribution(rows);
      expect(d.counts, [1, 1, 2, 2]);
      expect(d.days, 6);
    });

    test('best region has the most stars', () {
      expect(HeritageStats.bestRegion(rows, regionOf),
          'Europe and North America');
      expect(HeritageStats.bestRegion([row('e', false, 5)], regionOf), isNull);
    });

    test('ties: more solved days, then alphabetical', () {
      expect(
        HeritageStats.bestRegion(
          [row('a', true, 1), row('b', true, 3), row('c', true, 5)],
          regionOf,
        ),
        'Europe and North America', // 3 stars each; Europe solved 2 days
      );
      expect(
        HeritageStats.bestRegion([row('a', true, 1), row('b', true, 1)],
            regionOf),
        'Africa',
      );
    });

    test('average clue solved', () {
      expect(HeritageStats.averageClueSolved(rows), (1 + 2 + 3 + 5 + 4) / 5);
      expect(HeritageStats.averageClueSolved([row('e', false, 5)]), isNull);
    });

    test('bar labels', () {
      expect(HeritageStats.barSemanticsLabel(3, 4), '3 stars: 4 days');
      expect(HeritageStats.barSemanticsLabel(1, 1), '1 star: 1 day');
      expect(HeritageStats.barSemanticsLabel(0, 2), 'Missed: 2 days');
    });
  });
}
