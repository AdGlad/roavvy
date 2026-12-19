import 'package:shared_models/shared_models.dart';
import 'package:test/test.dart';

TripRecord _trip(
  String id,
  String country,
  DateTime start, [
  DateTime? end,
  bool manual = false,
]) => TripRecord(
  id: id,
  countryCode: country,
  startedOn: start,
  endedOn: end ?? start.add(const Duration(days: 3)),
  photoCount: 5,
  isManual: manual,
);

RegionVisit _region(String tripId, String country, String code, DateTime at) =>
    RegionVisit(
      tripId: tripId,
      countryCode: country,
      regionCode: code,
      firstSeen: at,
      lastSeen: at,
      photoCount: 1,
    );

DateTime _d(int y, int m, int d) => DateTime.utc(y, m, d);

final _now = _d(2026, 6, 1);

TravelSeasons _compute(
  List<TripRecord> trips, {
  List<RegionVisit> regions = const [],
  DateTime? now,
  int? window,
}) => TravelSeasonsEngine.compute(
  trips,
  regionVisits: regions,
  now: now ?? _now,
  window: window ?? TravelSeasonsEngine.defaultWindow,
);

List<bool> _hits(TravelSeasons s) => [for (final y in s.years) y.hasNewPlace];

void main() {
  group('TravelSeasonsEngine', () {
    test('no trips → empty', () {
      final s = _compute([]);
      expect(s.isEmpty, isTrue);
      expect(s.currentRun, 0);
      expect(s.bestRun, 0);
      expect(s.lastYears, const SeasonWindow(yearsWithNewPlace: 0, years: 0));
    });

    test('first year is always a new-place year', () {
      final s = _compute([_trip('a', 'FR', _d(2026, 2, 1))]);
      expect(s.years.single.year, 2026);
      expect(s.years.single.newCountryCodes, ['FR']);
      expect(s.years.single.isOpen, isTrue);
      expect(s.currentRun, 1);
      expect(s.bestRun, 1);
      expect(s.lastYears, const SeasonWindow(yearsWithNewPlace: 1, years: 1));
    });

    test('consecutive years build a run', () {
      final s = _compute([
        _trip('a', 'FR', _d(2022, 5, 1)),
        _trip('b', 'ES', _d(2023, 5, 1)),
        _trip('c', 'IT', _d(2024, 5, 1)),
        _trip('d', 'PT', _d(2025, 5, 1)),
        _trip('e', 'DE', _d(2026, 5, 1)),
      ]);
      expect(_hits(s), [true, true, true, true, true]);
      expect(s.currentRun, 5);
      expect(s.bestRun, 5);
      expect(SeasonsCopy.lastYears(s.lastYears), '5 of the last 5 years');
    });

    test('a gap year is marked ○ and the run counts again afterwards', () {
      final s = _compute([
        _trip('a', 'FR', _d(2021, 5, 1)),
        _trip('b', 'ES', _d(2022, 5, 1)),
        _trip('c', 'IT', _d(2023, 5, 1)),
        // 2024: no travel at all
        _trip('d', 'PT', _d(2025, 5, 1)),
        _trip('e', 'DE', _d(2026, 5, 1)),
      ]);
      expect(
        [for (final y in s.years) y.year],
        [2021, 2022, 2023, 2024, 2025, 2026],
      );
      expect(_hits(s), [true, true, true, false, true, true]);
      expect(s.yearOf(2024)!.marker, '○');
      expect(s.yearOf(2025)!.marker, '●');
      expect(s.currentRun, 2);
      expect(s.bestRun, 3);
      expect(s.lastYears, const SeasonWindow(yearsWithNewPlace: 4, years: 5));
      expect(SeasonsCopy.lastYears(s.lastYears), '4 of the last 5 years');
    });

    test('several gaps: best run kept, window counts hits only', () {
      final s = _compute([
        _trip('a', 'FR', _d(2016, 1, 1)),
        _trip('b', 'ES', _d(2017, 1, 1)),
        _trip('c', 'IT', _d(2019, 1, 1)),
        _trip('d', 'GR', _d(2022, 1, 1)),
        _trip('e', 'TR', _d(2024, 1, 1)),
      ]);
      expect(s.bestRun, 2);
      expect(s.currentRun, 0); // 2025 had none, 2026 not yet
      expect(s.lastYears, const SeasonWindow(yearsWithNewPlace: 2, years: 5));
      expect(s.years.length, 11);
    });

    test('years with only repeat (home) trips are ○', () {
      final s = _compute([
        _trip('a', 'GB', _d(2023, 1, 1)),
        _trip('b', 'GB', _d(2024, 1, 1)),
        _trip('c', 'GB', _d(2025, 3, 1)),
        _trip('d', 'GB', _d(2025, 8, 1)),
        _trip('e', 'FR', _d(2026, 4, 1)),
      ]);
      expect(_hits(s), [true, false, false, true]);
      expect(s.yearOf(2023)!.newCountryCodes, ['GB']);
      expect(s.currentRun, 1);
      expect(s.bestRun, 1);
    });

    test('open current year without a new place is not counted yet', () {
      final s = _compute([
        _trip('a', 'FR', _d(2024, 1, 1)),
        _trip('b', 'ES', _d(2025, 1, 1)),
        _trip('c', 'FR', _d(2026, 2, 1)), // repeat
      ]);
      expect(s.yearOf(2026)!.isOpen, isTrue);
      expect(s.yearOf(2026)!.hasNewPlace, isFalse);
      expect(s.currentRun, 2);
      expect(s.lastYears, const SeasonWindow(yearsWithNewPlace: 2, years: 2));
      expect(SeasonsCopy.yearHeader(s.yearOf(2026)!), '2026 · still to come');
    });

    test('current year is included through now.year even with no trips', () {
      final s = _compute([_trip('a', 'FR', _d(2024, 1, 1))]);
      expect([for (final y in s.years) y.year], [2024, 2025, 2026]);
      expect(s.currentRun, 0);
      expect(s.bestRun, 1);
    });

    test('future-dated trips are ignored', () {
      final s = _compute([
        _trip('a', 'FR', _d(2025, 1, 1)),
        _trip('b', 'JP', _d(2026, 6, 2)), // after now
        _trip('c', 'US', _d(2027, 1, 1)),
      ]);
      expect([for (final y in s.years) y.year], [2025, 2026]);
      expect(s.yearOf(2026)!.newCountryCodes, isEmpty);
    });

    test('a trip on the same day as now counts', () {
      final s = _compute([_trip('a', 'JP', _now)]);
      expect(s.yearOf(2026)!.newCountryCodes, ['JP']);
    });

    test('dateless trips are ignored', () {
      final s = _compute([
        _trip('a', 'FR', DateTime.utc(1970), DateTime.utc(1970)),
        _trip('b', 'ES', _d(2025, 1, 1)),
      ]);
      expect(s.years.first.year, 2025);
      expect(s.yearOf(2025)!.newCountryCodes, ['ES']);
    });

    test('manual trips count like inferred trips', () {
      final s = _compute([
        _trip('manual_1', 'NZ', _d(2024, 3, 1), _d(2024, 3, 9), true),
        _trip('b', 'AU', _d(2025, 3, 1)),
      ]);
      expect(s.yearOf(2024)!.newCountryCodes, ['NZ']);
      expect(s.bestRun, 2);
    });

    test(
      'year boundary uses startedOn: New Year trip counts in start year',
      () {
        final s = _compute([
          _trip('a', 'FR', _d(2023, 6, 1)),
          _trip('b', 'IS', _d(2024, 12, 30), _d(2025, 1, 4)),
          _trip('c', 'IS', _d(2025, 2, 1)),
        ]);
        expect(s.yearOf(2024)!.newCountryCodes, ['IS']);
        expect(s.yearOf(2025)!.hasNewPlace, isFalse);
      },
    );

    test('Dec 31 vs Jan 1 land in different years', () {
      final s = _compute([
        _trip('a', 'FR', _d(2024, 12, 31)),
        _trip('b', 'ES', _d(2025, 1, 1)),
      ]);
      expect(s.yearOf(2024)!.newCountryCodes, ['FR']);
      expect(s.yearOf(2025)!.newCountryCodes, ['ES']);
    });

    test(
      'a country is new only in its earliest year (input order ignored)',
      () {
        final s = _compute([
          _trip('late', 'FR', _d(2025, 1, 1)),
          _trip('early', 'FR', _d(2023, 1, 1)),
        ]);
        expect(s.yearOf(2023)!.newCountryCodes, ['FR']);
        expect(s.yearOf(2025)!.newCountryCodes, isEmpty);
      },
    );

    test('first-time region makes a year with only repeat countries a hit', () {
      final trips = [
        _trip('a', 'US', _d(2024, 1, 1)),
        _trip('b', 'US', _d(2025, 1, 1)),
        _trip('c', 'US', _d(2026, 1, 1)),
      ];
      final s = _compute(
        trips,
        regions: [
          _region('a', 'US', 'US-CA', _d(2024, 1, 1)),
          _region('b', 'US', 'US-CA', _d(2025, 1, 1)), // repeat region
          _region('c', 'US', 'US-NV', _d(2026, 1, 1)),
          _region('c', 'US', 'US-AZ', _d(2026, 1, 2)),
          _region('ghost', 'US', 'US-TX', _d(2025, 1, 1)), // unknown trip
        ],
      );
      expect(_hits(s), [true, false, true]);
      expect(s.yearOf(2026)!.newRegionCodes, ['US-AZ', 'US-NV']);
      expect(s.yearOf(2025)!.newRegionCodes, isEmpty);
      expect(SeasonsCopy.yearHeader(s.yearOf(2026)!), '2026 ● 2 new places');
    });

    test('custom window size', () {
      final s = _compute([
        _trip('a', 'FR', _d(2020, 1, 1)),
        _trip('b', 'ES', _d(2025, 1, 1)),
        _trip('c', 'IT', _d(2026, 1, 1)),
      ], window: 3);
      expect(s.lastYears, const SeasonWindow(yearsWithNewPlace: 2, years: 3));
      expect(SeasonsCopy.lastYears(s.lastYears), '2 of the last 3 years');
    });
  });

  group('SeasonGoal', () {
    final trips = [
      _trip('a', 'FR', _d(2025, 1, 1)),
      _trip('b', 'JP', _d(2026, 2, 1)),
      _trip('c', 'KR', _d(2026, 3, 1)),
      _trip('d', 'FR', _d(2026, 4, 1)),
    ];

    test('progress counts new countries in the goal year', () {
      final s = _compute(trips);
      final p = SeasonGoalProgress.of(
        const SeasonGoal(year: 2026, targetNewCountries: 3),
        s,
        now: _now,
      );
      expect(p.newCountries, 2);
      expect(p.isReached, isFalse);
      expect(p.isYearOver, isFalse);
      expect(p.fraction, closeTo(2 / 3, 1e-9));
      expect(SeasonsCopy.goalProgress(p), '2 of 3 new countries in 2026');
    });

    test('year-end result has no penalty, offers a new goal', () {
      final s = _compute(trips, now: _d(2027, 1, 2));
      final p = SeasonGoalProgress.of(
        const SeasonGoal(year: 2026, targetNewCountries: 3),
        s,
        now: _d(2027, 1, 2),
      );
      expect(p.isYearOver, isTrue);
      expect(SeasonsCopy.goalResult(p), 'You reached 2 of 3. Set a new goal?');
    });

    test('reached goal clamps the arc at 1', () {
      final s = _compute(trips);
      final p = SeasonGoalProgress.of(
        const SeasonGoal(year: 2026, targetNewCountries: 1),
        s,
        now: _now,
      );
      expect(p.isReached, isTrue);
      expect(p.fraction, 1);
    });

    test('goal for a future year starts at zero', () {
      final p = SeasonGoalProgress.of(
        const SeasonGoal(year: 2027, targetNewCountries: 3),
        _compute(trips),
        now: _now,
      );
      expect(p.newCountries, 0);
      expect(p.fraction, 0);
    });
  });

  group('copy review (ADR-197 principle 4: no loss framing)', () {
    test('no copy speaks of losing, breaking or streaks', () {
      const banned = ['lose', 'lost', 'losing', 'break', 'broke', 'streak'];
      const goal3 = SeasonGoal(year: 2026, targetNewCountries: 3);
      const goal1 = SeasonGoal(year: 2026, targetNewCountries: 1);
      final strings = <String>[
        for (final n in [0, 1, 2, 5])
          for (final m in [0, 1, 2, 5])
            if (n <= m)
              SeasonsCopy.lastYears(
                SeasonWindow(yearsWithNewPlace: n, years: m),
              ),
        for (final n in [0, 1, 2, 7]) SeasonsCopy.run(n),
        for (final n in [0, 1, 2, 7]) SeasonsCopy.bestRun(n),
        for (final open in [true, false])
          for (final c in [
            <String>[],
            ['FR'],
            ['FR', 'ES'],
          ])
            SeasonsCopy.yearHeader(
              SeasonYear(year: 2026, newCountryCodes: c, isOpen: open),
            ),
        for (final g in [goal1, goal3])
          for (final n in [0, 1, 3])
            for (final over in [true, false]) ...[
              SeasonsCopy.goalProgress(
                SeasonGoalProgress(goal: g, newCountries: n, isYearOver: over),
              ),
              SeasonsCopy.goalResult(
                SeasonGoalProgress(goal: g, newCountries: n, isYearOver: over),
              ),
            ],
      ];
      expect(strings, isNotEmpty);
      for (final s in strings) {
        for (final word in banned) {
          expect(s.toLowerCase(), isNot(contains(word)), reason: s);
        }
      }
    });

    test('public API exposes no broken/lost concept', () {
      // Fields are only these; a regression adding e.g. `isBroken` or
      // `lostYears` would need to change this test deliberately.
      final s = _compute([_trip('a', 'FR', _d(2024, 1, 1))]);
      final text = s.toString().toLowerCase();
      for (final word in ['broken', 'lost', 'streak']) {
        expect(text, isNot(contains(word)));
      }
    });
  });
}
