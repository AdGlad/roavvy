import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/journey/model/year_in_travel.dart';
import 'package:mobile_flutter/features/journey/recap/recap_script.dart';
import 'package:mobile_flutter/features/journey/year_in_travel_screen.dart'
    show yearSlideKindOf;
import 'package:mobile_flutter/features/share_card/year_in_travel_style.dart';
import 'package:shared_models/shared_models.dart';

TripRecord _trip(String id, String cc, DateTime start, int nights) =>
    TripRecord(
      id: id,
      countryCode: cc,
      startedOn: start,
      endedOn: DateTime(start.year, start.month, start.day + nights),
      photoCount: 3,
      isManual: false,
    );

void main() {
  final travel = YearInTravelData.build([
    _trip('a', 'FR', DateTime(2025, 5, 1), 3),
    _trip('b', 'ES', DateTime(2026, 4, 1), 21),
  ], 2026);
  final home = YearInTravelData.build([
    _trip('a', 'FR', DateTime(2024, 5, 1), 3),
  ], 2026);

  group('RecapScript', () {
    test('a travel year plays six slides in the M339 order', () {
      final s = RecapScript.build(travel);
      expect(
        [for (final x in s) x.kind],
        [
          RecapSlideKind.intro,
          RecapSlideKind.firstVisits,
          RecapSlideKind.biggestTrip,
          RecapSlideKind.records,
          RecapSlideKind.map,
          RecapSlideKind.persona,
        ],
      );
      // Same set as the slide renderer's own list.
      expect([
        for (final x in s) yearSlideKindOf(x.kind),
      ], YearInTravelSlideStyle.slidesFor(travel));
    });

    test('a home year gets its own four-slide script', () {
      final s = RecapScript.build(home);
      expect(
        [for (final x in s) x.kind],
        [
          RecapSlideKind.intro,
          RecapSlideKind.map,
          RecapSlideKind.persona,
          RecapSlideKind.nextYear,
        ],
      );
    });

    test('durations: 5 s by default, map 7 s', () {
      final s = RecapScript.build(travel);
      for (final x in s) {
        expect(
          x.duration,
          x.kind == RecapSlideKind.map
              ? const Duration(milliseconds: 7000)
              : const Duration(milliseconds: 5000),
        );
      }
    });

    test('durations come from recap_slide_ms', () {
      final s = RecapScript.build(travel, timing: RecapTiming.fromRemote(3000));
      expect(s.first.duration, const Duration(milliseconds: 3000));
      expect(
        s.firstWhere((x) => x.kind == RecapSlideKind.map).duration,
        const Duration(milliseconds: 5000),
      );
    });

    test('out-of-range remote values fall back to the default', () {
      expect(RecapTiming.fromRemote(0).slideMs, 5000);
      expect(RecapTiming.fromRemote(100).slideMs, 5000);
      expect(RecapTiming.fromRemote(60000).slideMs, 5000);
      expect(RecapTiming.fromRemote(8000).slideMs, 8000);
    });

    test('kinds without a renderer are skipped; only interactive wait', () {
      final s = RecapScript.scriptOf(RecapSlideKind.values);
      expect(
        [for (final x in s) x.kind],
        [
          for (final k in RecapSlideKind.values)
            if (k.hasRenderer) k,
        ],
      );
      expect(s.map((x) => x.kind), isNot(contains(RecapSlideKind.guess)));
      expect(s.every((x) => !x.waitsForInput), isTrue);
      expect(RecapSlideKind.guess.interactive, isTrue);
      expect(RecapSlideKind.tripOfYear.interactive, isTrue);
      expect(RecapSlideKind.map.interactive, isFalse);
      // Every emitted kind has an M339 renderer.
      for (final x in s) {
        expect(yearSlideKindOf(x.kind), isNotNull);
      }
    });

    test('choices are accepted (empty until M349)', () {
      expect(
        RecapScript.build(travel, choices: RecapChoices.empty),
        RecapScript.build(travel),
      );
    });
  });
}
