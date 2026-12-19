// M372 — Heritage Daily fair guessing: accent/typo-tolerant alias search,
// right-country credit, free reveals.

import 'package:shared_models/shared_models.dart';
import 'package:test/test.dart';

WorldHeritageSite _site(
  String id,
  String name, {
  String cc = 'XX',
  String region = 'Europe and North America',
}) =>
    WorldHeritageSite(
      siteId: id,
      name: name,
      countryCode: cc,
      latitude: 0,
      longitude: 0,
      category: 'cultural',
      region: region,
      inscriptionYear: 2000,
    );

final _machu = _site(
  '274',
  'Historic Sanctuary of Machu Picchu',
  cc: 'PE',
  region: 'Latin America and the Caribbean',
);
final _cuzco = _site(
  '273',
  'City of Cuzco',
  cc: 'PE',
  region: 'Latin America and the Caribbean',
);
final _goreme = _site(
    '357', 'Göreme National Park and the Rock Sites of Cappadocia',
    cc: 'TR');
final _petra = _site('326', 'Petra', cc: 'JO', region: 'Arab States');
final _peterhof = _site('540', 'Historic Centre of Saint Petersburg', cc: 'RU');
final _uluru =
    _site('447', 'Ulu<U>r</U>u-Kata Tju<U>t</U>a National Park', cc: 'AU');
final _hal = _site('130', 'Ħal Saflieni Hypogeum', cc: 'MT');
final _sites = [_machu, _cuzco, _goreme, _petra, _peterhof, _uluru, _hal];

void main() {
  group('normalizeForSearch', () {
    test('folds accents, strips tags and punctuation', () {
      expect(normalizeForSearch('Göreme'), 'goreme');
      expect(normalizeForSearch('Ħal Saflieni'), 'hal saflieni');
      expect(normalizeForSearch('Masjed-e Jāmé'), 'masjed e jame');
      expect(normalizeForSearch('Þingvellir'), 'thingvellir');
      expect(normalizeForSearch('Ulu<U>r</U>u-Kata'), 'uluru kata');
      expect(normalizeForSearch("Giant's Causeway"), 'giants causeway');
    });
  });

  group('boundedEditDistance / fuzzyTokenMatch', () {
    test('counts edits and swaps', () {
      expect(boundedEditDistance('picchu', 'pichu', 2), 1);
      expect(boundedEditDistance('petra', 'ptera', 2), 1); // swap
      expect(boundedEditDistance('abc', 'xyz12', 1), 2);
    });

    test('short tokens need an exact prefix; longer allow typos', () {
      expect(fuzzyTokenMatch('pet', 'petra'), isTrue);
      expect(fuzzyTokenMatch('pex', 'petra'), isFalse);
      expect(fuzzyTokenMatch('pichu', 'picchu'), isTrue);
      expect(fuzzyTokenMatch('colloseum', 'colosseum'), isTrue);
      // A typo while still typing: "machp" vs "machu…".
      expect(fuzzyTokenMatch('machp', 'machupicchu'), isTrue);
      expect(fuzzyTokenMatch('zzzz', 'petra'), isFalse);
    });
  });

  group('parseWhsAliases', () {
    test('reads the wrapped or bare alias file', () {
      expect(
        parseWhsAliases(aliasesJson: '{"aliases":{"274":["Machu Picchu"]}}'),
        {
          '274': ['Machu Picchu'],
        },
      );
      expect(parseWhsAliases(aliasesJson: '{"274":["Machu Picchu"]}'), {
        '274': ['Machu Picchu'],
      });
    });

    test('tolerates sites with no, empty or filled aliases fields', () {
      const sites = '[{"siteId":"1","name":"A"},'
          '{"siteId":"2","name":"B","aliases":[]},'
          '{"siteId":"3","name":"C","aliases":["Cee", 5, null]},'
          '{"siteId":"4","name":"D","aliases":null}]';
      final r = parseWhsAliases(
        sitesJson: sites,
        aliasesJson: '{"aliases":{"3":["CEE","Sea"]}}',
      );
      expect(r, {
        '3': ['Cee', 'Sea'],
      });
    });

    test('bad JSON gives an empty table', () {
      expect(parseWhsAliases(aliasesJson: 'nope', sitesJson: '{'), isEmpty);
    });
  });

  group('HeritageSearchIndex', () {
    final index = HeritageSearchIndex(
      _sites,
      aliases: {
        '274': ['Machu Picchu'],
        '447': ['Uluru', 'Ayers Rock'],
        '273': ['Cusco'],
      },
    );
    List<String> ids(String q) =>
        [for (final h in index.search(q)) h.site.siteId];

    test('alias names find the site and say which alias matched', () {
      final hits = index.search('machu');
      expect(hits.first.site.siteId, '274');
      expect(hits.first.alias, 'Machu Picchu');
      expect(
        hits.first.label,
        'Machu Picchu · Historic Sanctuary of Machu Picchu',
      );
      expect(ids('ayers'), ['447']);
      expect(ids('cusco'), ['273']);
    });

    test('an official-name match carries no alias', () {
      final hit = index.search('Historic Sanctuary').first;
      expect(hit.site.siteId, '274');
      expect(hit.alias, isNull);
      expect(hit.label, 'Historic Sanctuary of Machu Picchu');
    });

    test('accents and typos are forgiven', () {
      expect(ids('goreme'), ['357']);
      expect(ids('machu pichu'), ['274']);
      expect(ids('cappadoccia'), ['357']);
      expect(ids('hal saflieni'), ['130']);
      expect(ids('uluru kata'), ['447']);
    });

    test('exact-start matches rank first', () {
      // "pet" starts Petra; it is only inside "Saint Petersburg".
      expect(ids('pet'), ['326', '540']);
    });

    test('an official name that starts with the query beats its alias', () {
      final taj = HeritageSearchIndex(
        [_site('252', 'Taj Mahal', cc: 'IN')],
        aliases: {
          '252': ['Taj'],
        },
      );
      expect(taj.search('taj').single.alias, isNull);
    });

    test('one hit per site id; short queries give nothing', () {
      final dup = HeritageSearchIndex([_petra, _petra]);
      expect(dup.search('petra'), hasLength(1));
      expect(index.search('p'), isEmpty);
    });

    test('where narrows the sites', () {
      expect(
        index
            .search('pet', where: (s) => s.region == 'Arab States')
            .map((h) => h.site.siteId),
        ['326'],
      );
    });
  });

  group('isRightCountryGuess', () {
    test('a different site in the same country', () {
      expect(
        isRightCountryGuess(
          guessSiteId: '273',
          guessCountryCodes: {'PE'},
          answerSiteId: '274',
          answerCountryCodes: {'PE'},
        ),
        isTrue,
      );
    });

    test('another country, or the answer itself, is not', () {
      expect(
        isRightCountryGuess(
          guessSiteId: '326',
          guessCountryCodes: {'JO'},
          answerSiteId: '274',
          answerCountryCodes: {'PE'},
        ),
        isFalse,
      );
      expect(
        isRightCountryGuess(
          guessSiteId: '274',
          guessCountryCodes: {'PE'},
          answerSiteId: '274',
          answerCountryCodes: {'PE'},
        ),
        isFalse,
      );
    });

    test('transboundary sites share any of their countries', () {
      final sites = [
        _site('509', 'Victoria Falls', cc: 'ZM'),
        _site('509', 'Victoria Falls', cc: 'ZW'),
        _site('364', 'Great Zimbabwe', cc: 'ZW'),
      ];
      expect(countryCodesOfSite('509', sites), {'ZM', 'ZW'});
      expect(
        isRightCountryGuess(
          guessSiteId: '364',
          guessCountryCodes: countryCodesOfSite('364', sites),
          answerSiteId: '509',
          answerCountryCodes: {'zm', ...countryCodesOfSite('509', sites)},
        ),
        isTrue,
      );
    });
  });

  group('free reveals (slotsUsedWith)', () {
    const p = DailyChallengeProgress(
      date: '2026-12-19',
      siteId: '1',
      cluesRevealed: 4,
      guesses: ['Petra'],
      solved: false,
      reveals: 2,
    );
    test('reveals use no slot when free; still recorded', () {
      expect(p.slotsUsedWith(freeReveals: true), 1);
      expect(p.slotsUsedWith(freeReveals: false), 3);
      expect(p.reveals, 2);
    });
  });
}
