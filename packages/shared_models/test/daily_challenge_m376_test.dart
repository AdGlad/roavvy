import 'package:shared_models/shared_models.dart';
import 'package:test/test.dart';

void main() {
  group('DailyChallenge.fromFirestore', () {
    final clues = <Object>[
      {'type': 'geography', 'text': 'One'},
      'Two',
    ];

    test('parses a pre-M376 document (new fields null)', () {
      final c = DailyChallenge.fromFirestore({'siteId': '86', 'clues': clues});
      expect(c.siteId, '86');
      expect(c.clues, hasLength(2));
      expect(c.clues[1].type, 'general');
      expect(c.difficulty, 'medium');
      expect(c.difficultyLevel, isNull);
      expect(c.hook, isNull);
      expect(c.nextRegion, isNull);
    });

    test('parses M376 fields', () {
      final c = DailyChallenge.fromFirestore({
        'siteId': '668',
        'clues': clues,
        'difficulty': 'easy',
        'difficultyLevel': 1,
        'hook': 'A god-king built it.',
        'nextRegion': 'Africa',
        'clueAudit': {'passed': true, 'attempts': 1, 'reasons': <String>[]},
      });
      expect(c.difficulty, 'easy');
      expect(c.difficultyLevel, 1);
      expect(c.hook, 'A god-king built it.');
      expect(c.nextRegion, 'Africa');
    });

    test('tolerates an int difficulty and bad values', () {
      final c = DailyChallenge.fromFirestore({
        'siteId': '1',
        'clues': clues,
        'difficulty': 5,
        'hook': '  ',
        'nextRegion': 3,
      });
      expect(c.difficulty, 'hard');
      expect(c.difficultyLevel, 5);
      expect(c.hook, isNull);
      expect(c.nextRegion, isNull);
      expect(
        DailyChallenge.fromFirestore(
          {'siteId': '1', 'clues': clues, 'difficultyLevel': 9},
        ).difficultyLevel,
        isNull,
      );
    });
  });
}
