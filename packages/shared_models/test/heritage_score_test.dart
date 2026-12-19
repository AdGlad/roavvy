// M373 — HeritageScore: stars from solved + clues seen, history conversion.

import 'package:shared_models/shared_models.dart';
import 'package:test/test.dart';

DailyChallengeProgress _p({
  int clues = 1,
  bool solved = false,
  bool failed = false,
  int reveals = 0,
  List<String> guesses = const [],
}) => DailyChallengeProgress(
  date: '2026-12-19',
  siteId: '1',
  cluesRevealed: clues,
  guesses: guesses,
  solved: solved,
  solvedAtClue: solved ? clues : null,
  failed: failed,
  reveals: reveals,
);

void main() {
  group('HeritageScore.stars table', () {
    for (final (solved, seen, expected) in [
      (true, 1, 3),
      (true, 2, 3),
      (true, 3, 2),
      (true, 4, 2),
      (true, 5, 1),
      (false, 1, 0),
      (false, 3, 0),
      (false, 5, 0),
      // Out of range is clamped.
      (true, 0, 3),
      (true, 9, 1),
    ]) {
      test('solved=$solved, $seen clues seen → $expected', () {
        expect(HeritageScore.stars(solved: solved, cluesSeen: seen), expected);
      });
    }
  });

  group('clues seen', () {
    test('clue 1 plus reveals plus wrong guesses, capped at 5', () {
      expect(HeritageScore.cluesSeenFrom(reveals: 0, wrongGuesses: 0), 1);
      expect(HeritageScore.cluesSeenFrom(reveals: 1, wrongGuesses: 0), 2);
      expect(HeritageScore.cluesSeenFrom(reveals: 1, wrongGuesses: 2), 4);
      expect(HeritageScore.cluesSeenFrom(reveals: 3, wrongGuesses: 4), 5);
    });

    test('a free reveal lowers stars like a wrong guess', () {
      final byReveal = _p(clues: 3, solved: true, reveals: 2);
      final byGuess = _p(clues: 3, solved: true, guesses: ['a', 'b']);
      expect(HeritageScore.ofProgress(byReveal), 2);
      expect(HeritageScore.ofProgress(byGuess), 2);
    });

    test('progress uses the solving clue; unsolved and failed are 0', () {
      expect(HeritageScore.ofProgress(_p(clues: 2, solved: true)), 3);
      expect(HeritageScore.ofProgress(_p(clues: 5, solved: true)), 1);
      expect(HeritageScore.ofProgress(_p(clues: 2)), 0);
      expect(HeritageScore.ofProgress(_p(clues: 5, failed: true)), 0);
    });
  });

  group('history conversion', () {
    test('solved rows become stars by clues used; misses are 0', () {
      expect(HeritageScore.fromHistory(solved: true, cluesUsed: 1), 3);
      expect(HeritageScore.fromHistory(solved: true, cluesUsed: 4), 2);
      expect(HeritageScore.fromHistory(solved: true, cluesUsed: 5), 1);
      expect(HeritageScore.fromHistory(solved: false, cluesUsed: 5), 0);
    });

    test('distribution and total', () {
      final d = HeritageStarDistribution.fromHistory([
        (solved: true, cluesUsed: 1),
        (solved: true, cluesUsed: 2),
        (solved: true, cluesUsed: 3),
        (solved: true, cluesUsed: 5),
        (solved: false, cluesUsed: 5),
      ]);
      expect(d.counts, [1, 1, 1, 2]);
      expect(d.totalStars, 3 + 3 + 2 + 1);
      expect(d.days, 5);
      expect(HeritageStarDistribution.empty.totalStars, 0);
    });
  });

  test('star line uses shapes, and a spoken label', () {
    expect(HeritageScore.starLine(3), '★★★');
    expect(HeritageScore.starLine(1), '★☆☆');
    expect(HeritageScore.starLine(0), '☆☆☆');
    expect(HeritageScore.semanticsLabel(2), '2 of 3 stars');
  });
}
