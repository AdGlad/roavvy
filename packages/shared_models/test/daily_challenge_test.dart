// M371 — Heritage Daily fixes: reveals vs guesses (H3), local puzzle number (H6).

import 'package:shared_models/shared_models.dart';
import 'package:test/test.dart';

void main() {
  group('DailyChallengeProgress reveals (H3)', () {
    test('slotsUsed counts guesses and hand reveals', () {
      const p = DailyChallengeProgress(
        date: '2026-12-19',
        siteId: '1',
        cluesRevealed: 4,
        guesses: ['Petra', 'Taj Mahal'],
        solved: false,
        reveals: 1,
      );
      expect(p.slotsUsed, 3);
      expect(p.copyWith(reveals: 2).reveals, 2);
      expect(p.copyWith(cluesRevealed: 5).reveals, 1);
    });

    test('splitLegacyGuesses turns empty entries into reveals', () {
      final r = DailyChallengeProgress.splitLegacyGuesses([
        '',
        'Petra',
        '',
        'Taj Mahal',
      ]);
      expect(r.guesses, ['Petra', 'Taj Mahal']);
      expect(r.reveals, 2);
    });

    test('splitLegacyGuesses leaves modern rows unchanged', () {
      final r = DailyChallengeProgress.splitLegacyGuesses(['Petra']);
      expect(r.guesses, ['Petra']);
      expect(r.reveals, 0);
    });
  });

  group('heritagePuzzleNumber (H6)', () {
    test('day one is #1', () {
      expect(heritagePuzzleNumber(DateTime(2026, 5, 31)), 1);
      expect(heritagePuzzleNumber(DateTime(2026, 6, 1)), 2);
    });

    test('uses the local calendar day, not UTC', () {
      // 00:30 local on 1 June is still 31 May in UTC for anyone east of UTC;
      // the number must follow the local date the puzzle is fetched for.
      expect(heritagePuzzleNumber(DateTime(2026, 6, 1, 0, 30)), 2);
      expect(heritagePuzzleNumber(DateTime(2026, 6, 1, 23, 59)), 2);
    });

    test('a UTC instant is read by its own calendar fields', () {
      expect(heritagePuzzleNumber(DateTime.utc(2026, 12, 19, 23)), 203);
    });
  });
}
