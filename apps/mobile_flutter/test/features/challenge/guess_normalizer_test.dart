import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/challenge/guess_normalizer.dart';
import 'package:shared_models/shared_models.dart';

void main() {
  group('normalizeForGuess', () {
    test('lowercases input', () {
      expect(normalizeForGuess('PETRA'), 'petra');
    });

    test('strips diacritics', () {
      expect(normalizeForGuess('Angkor Vat'), 'angkor vat');
      expect(normalizeForGuess('Vézelay'), 'vezelay');
      expect(normalizeForGuess('Göreme'), 'goreme');
      expect(normalizeForGuess('Łódź'), 'lodz');
    });

    test('removes parenthetical suffixes', () {
      expect(normalizeForGuess('Timbuktu (extension)'), 'timbuktu');
      expect(normalizeForGuess('Danger Site (– Danger List)'), 'danger site');
    });

    test('removes non-alphanumeric characters', () {
      expect(normalizeForGuess("Rub' al Khali"), 'rub al khali');
      expect(normalizeForGuess('Rock-Hewn Churches'), 'rockhewn churches');
    });

    test('collapses multiple spaces', () {
      expect(normalizeForGuess('Abu   Simbel'), 'abu simbel');
    });

    test('trims leading and trailing whitespace', () {
      expect(normalizeForGuess('  Pompeii  '), 'pompeii');
    });

    test('handles empty string', () {
      expect(normalizeForGuess(''), '');
    });

    test('handles ß → ss', () {
      expect(normalizeForGuess('Straße'), 'strasse');
    });

    test('handles æ → ae and œ → oe', () {
      expect(normalizeForGuess('Ærø'), 'aero');
      expect(normalizeForGuess('Cœur'), 'coeur');
    });
  });

  group('guessMatches', () {
    test('exact match after normalization', () {
      expect(guessMatches('Petra', 'Petra'), isTrue);
      expect(guessMatches('petra', 'Petra'), isTrue);
      expect(guessMatches('PETRA', 'Petra'), isTrue);
    });

    test('diacritic-insensitive match', () {
      expect(guessMatches('Vezelay', 'Vézelay'), isTrue);
      expect(guessMatches('Goreme', 'Göreme'), isTrue);
    });

    test('M371 H1: no partial (containment) match any more', () {
      expect(guessMatches('Angkor', 'Angkor Wat'), isFalse);
      expect(guessMatches('Machu', 'Machu Picchu'), isFalse);
      expect(guessMatches('Anjar', 'Kilimanjaro National Park'), isFalse);
    });

    test('no partial match when input length < 4', () {
      expect(guessMatches('Taj', 'Taj Mahal'), isFalse);
      expect(guessMatches('Abu', 'Abu Simbel'), isFalse);
    });

    test('returns false for empty input', () {
      expect(guessMatches('', 'Petra'), isFalse);
    });

    test('returns false for wrong guess', () {
      expect(guessMatches('Colosseum', 'Petra'), isFalse);
    });

    test('parenthetical stripping helps matching', () {
      expect(guessMatches('Timbuktu', 'Timbuktu (extension)'), isTrue);
    });

    test('no false positive on short partial that is not contained', () {
      expect(guessMatches('Rome', 'Petra'), isFalse);
    });
  });

  group('isCorrectGuess (M371 H1)', () {
    test('the pick is correct only when its id is the answer id', () {
      expect(
        isCorrectGuess(
          input: 'Anjar',
          pickedSiteId: '293',
          answerSiteId: '403',
          answerName: 'Kilimanjaro National Park',
        ),
        isFalse,
      );
      expect(
        isCorrectGuess(
          input: 'Kilimanjaro National Park',
          pickedSiteId: '403',
          answerSiteId: '403',
          answerName: 'Kilimanjaro National Park',
        ),
        isTrue,
      );
    });

    test('an id beats the name: same name, other id is wrong', () {
      expect(
        isCorrectGuess(
          input: 'Petra',
          pickedSiteId: '1',
          answerSiteId: '2',
          answerName: 'Petra',
        ),
        isFalse,
      );
    });

    test('without an id only an exact name counts', () {
      expect(
        isCorrectGuess(
          input: 'petra',
          pickedSiteId: null,
          answerSiteId: '326',
          answerName: 'Petra',
        ),
        isTrue,
      );
      expect(
        isCorrectGuess(
          input: 'Tiya',
          pickedSiteId: null,
          answerSiteId: '1570',
          answerName: 'Kakatiya Rudreshwara (Ramappa) Temple, Telangana',
        ),
        isFalse,
      );
    });

    test('no containment pair in whs_sites.json is ever correct', () {
      final sites = parseWhsSitesJson(
        File('assets/geodata/whs_sites.json').readAsStringSync(),
      );
      // Every pair where one site's name is contained in another's: the old
      // rule marked these correct (e.g. "Anjar" for Kilimanjaro).
      final pairs = <(WorldHeritageSite, WorldHeritageSite)>[];
      for (final a in sites) {
        final an = normalizeForGuess(a.name);
        if (an.length < 4) continue;
        for (final b in sites) {
          if (a.siteId == b.siteId) continue;
          if (normalizeForGuess(b.name).contains(an)) pairs.add((a, b));
        }
      }
      final names = {for (final (a, b) in pairs) '${a.name} -> ${b.name}'};
      // The known false-correct pairs are all found.
      expect(pairs.length, greaterThanOrEqualTo(8));
      expect(names, contains('Anjar -> Kilimanjaro National Park'));
      expect(
        names.any((n) => n.startsWith('Tiya -> Kakatiya Rudreshwara')),
        isTrue,
      );
      expect(
        names.where((n) => n.startsWith('Santiago de Compostela')).length,
        greaterThanOrEqualTo(2),
      );
      expect(
        names
            .where((n) => n.startsWith('Frontiers of the Roman Empire ->'))
            .length,
        greaterThanOrEqualTo(3),
      );
      for (final (guess, answer) in pairs) {
        final reason = '${guess.name} must not solve ${answer.name}';
        expect(
          isCorrectGuess(
            input: guess.name,
            pickedSiteId: guess.siteId,
            answerSiteId: answer.siteId,
            answerName: answer.name,
          ),
          isFalse,
          reason: reason,
        );
        expect(
          isCorrectGuess(
            input: guess.name,
            pickedSiteId: null,
            answerSiteId: answer.siteId,
            answerName: answer.name,
          ),
          isFalse,
          reason: reason,
        );
      }
    });

    test('every site still solves itself, by id and by name', () {
      final sites = parseWhsSitesJson(
        File('assets/geodata/whs_sites.json').readAsStringSync(),
      );
      for (final s in sites) {
        expect(
          isCorrectGuess(
            input: s.name,
            pickedSiteId: s.siteId,
            answerSiteId: s.siteId,
            answerName: s.name,
          ),
          isTrue,
        );
        expect(guessMatches(s.name, s.name), isTrue);
      }
    });
  });
}
