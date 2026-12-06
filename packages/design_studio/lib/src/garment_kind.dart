import 'dart:ui' show Rect, Size;

import 'garment/garment_mockup_spec.dart';

/// The garments a design can be ordered on (M252).
///
/// Every print zone is defined in inches on the tee's 12"×16" print file
/// ([PrintZone.inches]). The tank's FRONT file is the same 12"×16", so a
/// front zone prints identically. Its BACK file is 10"×12": a back zone is
/// the tee's, scaled by [backScale] and centred ([backFileRect]), so a back
/// design keeps its composition, just smaller.
enum GarmentKind {
  tee(
    label: 'T-shirt',
    sizes: ['S', 'M', 'L', 'XL', '2XL'],
    backFileInches: Size(12, 16),
    backScale: 1,
    productType: 'tshirt',
  ),
  tank(
    label: 'Tank top',
    sizes: ['XS', 'S', 'M', 'L', 'XL', '2XL'],
    backFileInches: Size(10, 12),
    backScale: 0.75,
    productType: 'tank',
  );

  const GarmentKind({
    required this.label,
    required this.sizes,
    required this.backFileInches,
    required this.backScale,
    required this.productType,
  });

  /// e.g. 'Tank top'.
  final String label;

  /// Sizes in the store, smallest first.
  final List<String> sizes;

  /// The back print file, in inches.
  final Size backFileInches;

  /// Tee back inches → this garment's back inches.
  final double backScale;

  /// The cart's product type.
  final String productType;

  /// The front print file, in inches (both garments: 12"×16").
  static const Size frontFileInches = Size(12, 16);

  static GarmentKind? byName(Object? name) {
    for (final k in values) {
      if (k.name == name) return k;
    }
    return null;
  }

  /// A rect in tee back inches, on this garment's back file: scaled by
  /// [backScale] and centred across.
  Rect backFileRect(Rect teeInches) {
    if (backScale == 1) return teeInches;
    final dx = (backFileInches.width - 12 * backScale) / 2;
    return Rect.fromLTWH(
      teeInches.left * backScale + dx,
      teeInches.top * backScale,
      teeInches.width * backScale,
      teeInches.height * backScale,
    );
  }

  /// A rect in tee inches on [front] or back, on this garment's photo.
  /// Only for [tank]: the tee's zones have hand-calibrated photo rects
  /// ([PrintZone.mockupRect]).
  Rect inchesToMockup(Rect teeInches, {required bool front}) {
    assert(this == tank, 'the tee uses its calibrated zone rects');
    final area =
        front
            ? BundledGarments.tankFrontPrintArea
            : BundledGarments.tankBackPrintArea;
    final file = front ? frontFileInches : backFileInches;
    final r = front ? teeInches : backFileRect(teeInches);
    final sx = area.width / file.width, sy = area.height / file.height;
    return Rect.fromLTWH(
      area.left + r.left * sx,
      area.top + r.top * sy,
      r.width * sx,
      r.height * sy,
    );
  }
}
