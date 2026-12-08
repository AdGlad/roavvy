import 'dart:ui' show Rect, Size;

import 'garment/garment_mockup_spec.dart';

/// The garments a design can be ordered on (M252, M253).
///
/// Every print zone is defined in inches on the tee's 12"×16" print file
/// ([PrintZone.inches]). Another garment's file for a face is that layout
/// scaled by the face's scale and centred across ([fileRect]): the racerback
/// tank's front is the tee's own 12"×16"; its back is 10"×12" (×0.75); the
/// micro-rib tank prints 7"×8" on both faces (×0.5). A design keeps its
/// composition on every garment, just smaller.
enum GarmentKind {
  tee(
    label: 'T-shirt',
    sizes: ['S', 'M', 'L', 'XL', '2XL'],
    frontFileInches: Size(12, 16),
    frontScale: 1,
    backFileInches: Size(12, 16),
    backScale: 1,
    productType: 'tshirt',
    markInside: false,
  ),

  /// Women's racerback tank — Next Level 1533, Printful 857 (M252).
  tank(
    label: 'Racerback tank',
    sizes: ['XS', 'S', 'M', 'L', 'XL', '2XL'],
    frontFileInches: Size(12, 16),
    frontScale: 1,
    backFileInches: Size(10, 12),
    backScale: 0.75,
    productType: 'tank',
    markInside: true,
  ),

  /// Women's micro-rib tank — Bella+Canvas 1012, Printful 780 (M253).
  rib(
    label: 'Micro-rib tank',
    sizes: ['XS', 'S', 'M', 'L', 'XL', '2XL'],
    frontFileInches: Size(7, 8),
    frontScale: 0.5,
    backFileInches: Size(7, 8),
    backScale: 0.5,
    productType: 'rib_tank',
    markInside: false,
  );

  const GarmentKind({
    required this.label,
    required this.sizes,
    required this.frontFileInches,
    required this.frontScale,
    required this.backFileInches,
    required this.backScale,
    required this.productType,
    required this.markInside,
  });

  /// e.g. 'Racerback tank'.
  final String label;

  /// Sizes in the store, smallest first.
  final List<String> sizes;

  /// The print files, in inches.
  final Size frontFileInches;
  final Size backFileInches;

  /// Tee inches → this garment's inches, per face.
  final double frontScale;
  final double backScale;

  /// The cart's product type.
  final String productType;

  /// Whether a front-only print's Roavvy mark is the INSIDE label (the
  /// racerback has no outside label); otherwise the outside label, as the tee.
  final bool markInside;

  static GarmentKind? byName(Object? name) {
    for (final k in values) {
      if (k.name == name) return k;
    }
    return null;
  }

  Size fileInches({required bool front}) =>
      front ? frontFileInches : backFileInches;

  double scale({required bool front}) => front ? frontScale : backScale;

  /// A rect in tee inches, on this garment's [front] or back file: scaled
  /// and centred across.
  Rect fileRect(Rect teeInches, {required bool front}) {
    final s = scale(front: front);
    if (s == 1) return teeInches;
    final dx = (fileInches(front: front).width - 12 * s) / 2;
    return Rect.fromLTWH(
      teeInches.left * s + dx,
      teeInches.top * s,
      teeInches.width * s,
      teeInches.height * s,
    );
  }

  /// The back file's rect for tee back inches (M252 name).
  Rect backFileRect(Rect teeInches) => fileRect(teeInches, front: false);

  /// This garment's photographs and their print areas (the whole file).
  String photo({required bool front}) => switch (this) {
    tee => front ? BundledGarments.tintBaseFront : BundledGarments.tintBaseBack,
    tank =>
      front
          ? BundledGarments.tankTintBaseFront
          : BundledGarments.tankTintBaseBack,
    rib =>
      front
          ? BundledGarments.ribTintBaseFront
          : BundledGarments.ribTintBaseBack,
  };

  Size photoSize({required bool front}) => switch (this) {
    tee =>
      front
          ? BundledGarments.tintBaseFrontSize
          : BundledGarments.tintBaseBackSize,
    tank || rib => BundledGarments.tankPhotoSize,
  };

  Rect _photoArea({required bool front}) => switch (this) {
    tee =>
      front ? BundledGarments.frontCenterArea : BundledGarments.backPrintArea,
    tank =>
      front
          ? BundledGarments.tankFrontPrintArea
          : BundledGarments.tankBackPrintArea,
    rib =>
      front
          ? BundledGarments.ribFrontPrintArea
          : BundledGarments.ribBackPrintArea,
  };

  /// A rect in tee inches on [front] or back, on this garment's photo.
  /// Not for the [tee]: its zones have hand-calibrated photo rects
  /// ([PrintZone.mockupRect]).
  Rect inchesToMockup(Rect teeInches, {required bool front}) {
    assert(this != tee, 'the tee uses its calibrated zone rects');
    final area = _photoArea(front: front);
    final file = fileInches(front: front);
    final r = fileRect(teeInches, front: front);
    final sx = area.width / file.width, sy = area.height / file.height;
    return Rect.fromLTWH(
      area.left + r.left * sx,
      area.top + r.top * sy,
      r.width * sx,
      r.height * sy,
    );
  }
}
