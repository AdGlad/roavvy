import 'package:shared_models/shared_models.dart';
import 'package:test/test.dart';

void main() {
  group('"{year} in Travel" badge (M350)', () {
    test('ids are keyed by year and parse back', () {
      expect(
        SurpriseBadgeIds.yearInTravel(2026),
        'surprise_year_in_travel_2026',
      );
      expect(
        SurpriseBadgeIds.yearOfYearInTravel(
          SurpriseBadgeIds.yearInTravel(2026),
        ),
        2026,
      );
      expect(
        SurpriseBadgeIds.yearOfYearInTravel(SurpriseBadgeIds.islandHopper),
        isNull,
      );
    });

    test('the badge is hidden and titled with the year', () {
      final b = yearInTravelBadge(2025);
      expect(b.id, SurpriseBadgeIds.yearInTravel(2025));
      expect(b.title, '2025 in Travel');
      expect(b.hidden, isTrue);
      expect(kSurpriseBadges.map((a) => a.id), isNot(contains(b.id)));
    });

    test('one unlock per shared year', () {
      final at = DateTime.utc(2026, 12, 20);
      final u = SurpriseBadgeEngine.recapShareUnlocks({
        2025: DateTime.utc(2026, 1, 3),
        2026: at,
      });
      expect(u.keys, {
        SurpriseBadgeIds.yearInTravel(2025),
        SurpriseBadgeIds.yearInTravel(2026),
      });
      expect(u[SurpriseBadgeIds.yearInTravel(2026)]!.unlockedAt, at);
      expect(u[SurpriseBadgeIds.yearInTravel(2026)]!.tripIds, isEmpty);
      expect(SurpriseBadgeEngine.recapShareUnlocks({}), isEmpty);
    });
  });
}
