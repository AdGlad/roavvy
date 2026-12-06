import 'package:design_studio/design_studio.dart';
import 'package:design_studio/garment_mockup.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

/// M252 — the women's tank: the tee's inch zones, its own back file and
/// photographs.
void main() {
  test('the tee is unchanged', () {
    expect(GarmentKind.tee.backFileRect(const Rect.fromLTWH(1, 2, 3, 4)),
        const Rect.fromLTWH(1, 2, 3, 4));
    final l = PrintLayoutPreset.crestAndBack.layout;
    for (final side in PrintSide.values) {
      expect(l.mockupRectFor(side, GarmentKind.tee), l.mockupRect(side));
    }
    expect(PrintLayout.markMockupRectFor(GarmentKind.tee),
        PrintLayout.markMockupRect);
  });

  test('a full tee back fills the tank back file\'s height, centred', () {
    final r = GarmentKind.tank.backFileRect(const Rect.fromLTWH(0, 0, 12, 16));
    expect(r, const Rect.fromLTWH(0.5, 0, 9, 12));
  });

  test('tank sizes run XS to 2XL; the tee S to 2XL', () {
    expect(GarmentKind.tank.sizes, ['XS', 'S', 'M', 'L', 'XL', '2XL']);
    expect(GarmentKind.tee.sizes.first, 'S');
    expect(GarmentKind.byName('tank'), GarmentKind.tank);
  });

  test("the tank's zones land inside its photo's print areas", () {
    final front = GarmentKind.tank
        .inchesToMockup(const Rect.fromLTWH(0, 0, 12, 16), front: true);
    expect(front.left, closeTo(BundledGarments.tankFrontPrintArea.left, 1e-9));
    expect(front.width, closeTo(BundledGarments.tankFrontPrintArea.width, 1e-9));
    final chest = PrintLayoutPreset.crest.layout
        .mockupRectFor(PrintSide.front, GarmentKind.tank)!;
    // The wearer's left chest: right of centre, upper half of the area.
    expect(chest.center.dx, greaterThan(0.5));
    expect(chest.top, lessThan(BundledGarments.tankFrontPrintArea.center.dy));
    final back = PrintLayoutPreset.back.layout
        .mockupRectFor(PrintSide.back, GarmentKind.tank)!;
    expect(BundledGarments.tankBackPrintArea.inflate(1e-9).contains(back.topLeft),
        isTrue);
    expect(back.center.dx,
        closeTo(BundledGarments.tankBackPrintArea.center.dx, 1e-9));
  });

  test('the spec picks the tank photographs', () {
    final s = StudioGarments.specFor(
        garmentColour: '#FF7289', front: false, kind: GarmentKind.tank);
    expect(s.assetPath, BundledGarments.tankTintBaseBack);
    expect(s.printAreaNorm, BundledGarments.tankBackPrintArea);
  });
}
