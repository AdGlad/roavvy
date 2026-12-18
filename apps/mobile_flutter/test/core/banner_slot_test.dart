import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/banner_slot.dart';
import 'package:mobile_flutter/features/map/map_banner_slot.dart';
import 'package:mobile_flutter/features/map/world_share_chip.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final now = DateTime(2026, 12, 19, 12);

  group('BannerSlot (map)', () {
    test('priority: scan nudge > memory > challenge > recap', () {
      expect(
        mapBannerSlot.pick(MapBanner.values.toSet(), now: now),
        MapBanner.scanNudge,
      );
      expect(
        mapBannerSlot.pick({
          MapBanner.recap,
          MapBanner.challenge,
          MapBanner.memory,
        }, now: now),
        MapBanner.memory,
      );
      expect(
        mapBannerSlot.pick({MapBanner.recap, MapBanner.challenge}, now: now),
        MapBanner.challenge,
      );
      expect(mapBannerSlot.pick({MapBanner.recap}, now: now), MapBanner.recap);
      expect(mapBannerSlot.pick({}, now: now), isNull);
    });

    test('every combination picks at most one, the highest eligible', () {
      for (var mask = 0; mask < 16; mask++) {
        final eligible = {
          for (final b in MapBanner.values)
            if (mask & (1 << b.index) != 0) b,
        };
        final picked = mapBannerSlot.pick(eligible, now: now);
        if (eligible.isEmpty) {
          expect(picked, isNull);
        } else {
          expect(eligible, contains(picked));
          final best = MapBanner.values.firstWhere(eligible.contains);
          expect(picked, best);
        }
      }
    });

    test('a dismissed scan nudge rests 7 days, then returns', () {
      final eligible = {MapBanner.scanNudge, MapBanner.memory};
      final dismissed = {MapBanner.scanNudge: now};
      expect(
        mapBannerSlot.pick(
          eligible,
          dismissedAt: dismissed,
          now: now.add(const Duration(days: 6, hours: 23)),
        ),
        MapBanner.memory,
      );
      expect(
        mapBannerSlot.pick(
          eligible,
          dismissedAt: dismissed,
          now: now.add(const Duration(days: 7)),
        ),
        MapBanner.scanNudge,
      );
    });

    test('a dismissed recap rests 3 days; challenge has no cooldown', () {
      expect(
        mapBannerSlot.pick(
          {MapBanner.recap},
          dismissedAt: {MapBanner.recap: now},
          now: now.add(const Duration(days: 2)),
        ),
        isNull,
      );
      expect(
        mapBannerSlot.isCoolingDown(MapBanner.challenge, now, now),
        isFalse,
      );
    });
  });

  group('BannerDismissalsNotifier', () {
    test('persists dismissals and reloads them', () async {
      SharedPreferences.setMockInitialValues({});
      final a = BannerDismissalsNotifier<MapBanner>(
        screen: 'map',
        values: MapBanner.values,
        clock: () => now,
      );
      await a.dismiss(MapBanner.recap);
      expect(a.state[MapBanner.recap], now);

      final b = BannerDismissalsNotifier<MapBanner>(
        screen: 'map',
        values: MapBanner.values,
      );
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(b.state[MapBanner.recap], now);
      a.dispose();
      b.dispose();
    });
  });

  test('mapRecapYear: December this year, January last year, else none', () {
    expect(mapRecapYear(DateTime(2026, 12, 1)), 2026);
    expect(mapRecapYear(DateTime(2027, 1, 31)), 2026);
    expect(mapRecapYear(DateTime(2026, 6, 1)), isNull);
  });

  test('worldShareLabel', () {
    expect(worldShareLabel(0), '0% of the world');
    expect(worldShareLabel(1), '1% of the world');
    expect(worldShareLabel(33), '17% of the world');
    expect(worldShareLabel(195), '100% of the world');
  });
}
