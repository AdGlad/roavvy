import 'dart:math' as math;

import 'package:shared_models/shared_models.dart';
import 'package:test/test.dart';

double _luminance(int argb) {
  double c(int v) {
    final s = v / 255.0;
    return s <= 0.03928
        ? s / 12.92
        : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * c((argb >> 16) & 0xFF) +
      0.7152 * c((argb >> 8) & 0xFF) +
      0.0722 * c(argb & 0xFF);
}

void main() {
  group('LevelTable (M362)', () {
    test('eight levels, 1-indexed, thresholds rise from 0', () {
      expect(LevelTable.count, 8);
      expect(LevelTable.levels.first.xpRequired, 0);
      for (var i = 0; i < LevelTable.count; i++) {
        expect(LevelTable.levels[i].level, i + 1);
        if (i > 0) {
          expect(
            LevelTable.levels[i].xpRequired,
            greaterThan(LevelTable.levels[i - 1].xpRequired),
          );
        }
      }
    });

    test('names and emoji are unique', () {
      expect(LevelTable.names.toSet(), hasLength(LevelTable.count));
      expect(LevelTable.emojis.toSet(), hasLength(LevelTable.count));
    });

    test('forXp picks the highest level reached', () {
      expect(LevelTable.forXp(0).name, 'Traveller');
      expect(LevelTable.forXp(99).level, 1);
      expect(LevelTable.forXp(100).level, 2);
      expect(LevelTable.forXp(7999).level, 7);
      expect(LevelTable.forXp(1 << 30).level, 8);
      expect(LevelTable.forXp(-5).level, 1);
    });

    test('forLevel clamps; next is null at the top', () {
      expect(LevelTable.forLevel(0).level, 1);
      expect(LevelTable.forLevel(99).level, 8);
      expect(LevelTable.next(3)!.name, 'Globetrotter');
      expect(LevelTable.next(8), isNull);
    });

    test('byName round-trips; unknown is null', () {
      for (final l in LevelTable.levels) {
        expect(LevelTable.byName(l.name), same(l));
      }
      expect(LevelTable.byName('World Conqueror'), isNull);
    });

    test('white text on every level colour is at least 4.5:1', () {
      for (final l in LevelTable.levels) {
        final ratio = 1.05 / (_luminance(l.colorValue) + 0.05);
        expect(ratio, greaterThanOrEqualTo(4.5), reason: l.name);
        expect(l.colorValue >> 24, 0xFF, reason: '${l.name} is opaque');
      }
    });
  });
}
