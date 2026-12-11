// M267: every garment's print spots are its own standard spots, measured on
// Printful's templates, not the tee's scaled.

import 'dart:ui';

import 'package:design_studio/design_studio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  double offCentre(Rect r, Size area) => r.center.dx - area.width / 2;

  test('the tee keeps its zones', () {
    for (final z in PrintZone.values) {
      expect(GarmentKind.tee.zoneInches(z), z.inches, reason: z.name);
    }
  });

  test('chest crests sit either side of centre, inside the print area', () {
    for (final kind in [GarmentKind.tank, GarmentKind.rib]) {
      final area = kind.fileInches(front: true);
      final left = kind.zoneInches(PrintZone.leftChest);
      final right = kind.zoneInches(PrintZone.rightChest);
      // Wearer's left = viewer's right, mirrored.
      expect(offCentre(left, area), closeTo(-offCentre(right, area), 1e-9));
      expect(offCentre(left, area), greaterThan(1.5), reason: kind.name);
      for (final r in [left, right]) {
        expect(r.left, greaterThanOrEqualTo(0));
        expect(r.right, lessThanOrEqualTo(area.width));
      }
    }
    // Racerback: 3" crest, 3.1" out (the tee's 4" lands in the armhole).
    final tank = GarmentKind.tank.zoneInches(PrintZone.leftChest);
    expect(tank.width, 3);
    expect(offCentre(tank, const Size(12, 16)), closeTo(3.1, 1e-9));
    // Micro-rib: 2.25" crest, 2.1" out, 1" down the 7"x8" area.
    final rib = GarmentKind.rib.zoneInches(PrintZone.leftChest);
    expect(rib.width, 2.25);
    expect(offCentre(rib, const Size(7, 8)), closeTo(2.1, 1e-9));
    expect(rib.top, 1);
  });

  test('Main fills each garment\'s print area', () {
    for (final kind in GarmentKind.values) {
      for (final (zone, front) in [
        (PrintZone.fullFront, true),
        (PrintZone.fullBack, false),
      ]) {
        final a = kind.fileInches(front: front);
        expect(kind.zoneInches(zone), Offset.zero & a, reason: kind.name);
      }
    }
  });

  test('no collar print on the racerback; the rib\'s sits at the top', () {
    expect(GarmentKind.tank.placements.allowsZone(PrintZone.backNeck), false);
    final neck = GarmentKind.rib.zoneInches(PrintZone.backNeck);
    expect(neck.center.dx, 3.5);
    expect(neck.top, lessThan(0.5));
  });

  test('the layout, preview and size label use the garment\'s spot', () {
    final l = PrintLayoutPreset.crestAndBack.layout.withBrandMark(false);
    expect(
      l.fileInches(PrintSide.front, GarmentKind.rib),
      GarmentKind.rib.zoneInches(PrintZone.leftChest),
    );
    expect(l.sizeLabelFor(PrintSide.front, GarmentKind.rib), '2.5″ × 2.5″');
    expect(
      l.mockupRectFor(PrintSide.front, GarmentKind.rib),
      GarmentKind.rib.fileInchesToMockup(
        GarmentKind.rib.zoneInches(PrintZone.leftChest),
        front: true,
      ),
    );
    // A smaller print hangs from the same line, centred on the same spot.
    final small = l.withScale(PrintSide.front, 0.8);
    final r = small.fileInches(PrintSide.front, GarmentKind.rib)!;
    final full = GarmentKind.rib.zoneInches(PrintZone.leftChest);
    expect(r.top, full.top);
    expect(r.center.dx, closeTo(full.center.dx, 1e-9));
    expect(r.width, closeTo(full.width * 0.8, 1e-9));
  });

  test('the back print stays below the Roavvy mark on every garment', () {
    final l = PrintLayoutPreset.back.layout; // mark on
    for (final kind in GarmentKind.values) {
      final mark = kind.backFileRect(PrintLayout.markInches);
      final r = l.fileInches(PrintSide.back, kind)!;
      expect(r.top, greaterThan(mark.bottom), reason: kind.name);
    }
  });
}
