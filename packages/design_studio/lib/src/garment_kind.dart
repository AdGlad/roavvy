import 'dart:ui' show Rect, Size;

import 'garment/garment_mockup_spec.dart';
import 'print_layout.dart';
import 'production_render.dart';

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
    faces: {PrintSide.front, PrintSide.back},
    markLabel: GarmentLabel.outside,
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
    faces: {PrintSide.front, PrintSide.back},
    markLabel: GarmentLabel.inside,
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
    faces: {PrintSide.front, PrintSide.back},
    markLabel: GarmentLabel.outside,
  );

  const GarmentKind({
    required this.label,
    required this.sizes,
    required this.frontFileInches,
    required this.frontScale,
    required this.backFileInches,
    required this.backScale,
    required this.productType,
    required this.faces,
    required this.markLabel,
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

  /// The faces Printful prints on this garment (M259). Kept in step with
  /// `apps/functions/src/assets/garment_placements.json` by a test.
  final Set<PrintSide> faces;

  /// The label a front-only print's Roavvy mark prints as (M259): the
  /// racerback has no outside label, so its mark is the INSIDE label.
  final GarmentLabel markLabel;

  /// Whether a front-only print's Roavvy mark is the INSIDE label.
  bool get markInside => markLabel == GarmentLabel.inside;

  /// What this garment can print (M259): its faces, their areas and its
  /// mark label — the purchase flow offers only these.
  GarmentPlacements get placements => GarmentPlacements(
    areas: {
      for (final f in faces)
        f: f == PrintSide.front ? frontFileInches : backFileInches,
    },
    scales: {
      for (final f in faces) f: f == PrintSide.front ? frontScale : backScale,
    },
    label: markLabel,
  );

  /// [side]'s print area in inches; null when the garment can't print there.
  Size? printArea(PrintSide side) =>
      faces.contains(side) ? fileInches(front: side == PrintSide.front) : null;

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


/// The Printful label a garment's Roavvy mark prints as, when no back prints
/// (M234, M252): `label_outside` (3"×3") or `label_inside` (2"×0.75").
enum GarmentLabel {
  inside('label_inside'),
  outside('label_outside');

  const GarmentLabel(this.printful);

  /// Printful's placement name.
  final String printful;
}

/// What a garment can print, per Printful (M259): the faces it has, each
/// face's print area in inches, and how tee-inch zones scale onto it.
///
/// The purchase flow offers only these: presets and zones on a face the
/// garment lacks are hidden, and so is a zone that doesn't fit the face's
/// area. A garment's real table is [GarmentKind.placements]; tests make a
/// front-only one directly.
class GarmentPlacements {
  const GarmentPlacements({
    required this.areas,
    required this.scales,
    this.label = GarmentLabel.outside,
  });

  /// Each printable face's print area, in inches. A face not here doesn't
  /// print.
  final Map<PrintSide, Size> areas;

  /// Tee inches → this garment's inches, per face.
  final Map<PrintSide, double> scales;

  final GarmentLabel label;

  Set<PrintSide> get faces => areas.keys.toSet();

  bool has(PrintSide side) => areas.containsKey(side);

  /// [teeInches] on [side]'s file: scaled and centred across, as
  /// [GarmentKind.fileRect]. Null on a face the garment lacks.
  Rect? fileRect(Rect teeInches, PrintSide side) {
    final area = areas[side];
    if (area == null) return null;
    final s = scales[side] ?? 1;
    if (s == 1) return teeInches;
    final dx = (area.width - 12 * s) / 2;
    return Rect.fromLTWH(
      teeInches.left * s + dx,
      teeInches.top * s,
      teeInches.width * s,
      teeInches.height * s,
    );
  }

  /// Whether [zone] can print: its face exists and, at full size, it fits
  /// inside that face's area.
  bool allowsZone(PrintZone zone) {
    final area = areas[zone.side];
    final r = fileRect(zone.inches, zone.side);
    if (area == null || r == null) return false;
    const e = 1e-6;
    return r.left >= -e &&
        r.top >= -e &&
        r.right <= area.width + e &&
        r.bottom <= area.height + e;
  }

  /// The zones offered on [side].
  List<PrintZone> zonesOn(PrintSide side) =>
      [for (final z in PrintZone.on(side)) if (allowsZone(z)) z];

  bool allowsPreset(PrintLayoutPreset p) =>
      (p.frontZone == null || allowsZone(p.frontZone!)) &&
      (p.backZone == null || allowsZone(p.backZone!));

  /// The presets offered.
  List<PrintLayoutPreset> get presets =>
      [for (final p in PrintLayoutPreset.values) if (allowsPreset(p)) p];

  bool allowsLayout(PrintLayout l) =>
      (l.front == null || allowsZone(l.front!.zone)) &&
      (l.back == null || allowsZone(l.back!.zone));

  /// [l] when this garment can print it; otherwise the nearest allowed
  /// preset — the one keeping most of [l]'s zones, then its faces, in
  /// preset order — keeping [l]'s mark choice. Null when nothing is allowed.
  PrintLayout? fallback(PrintLayout l) {
    if (allowsLayout(l)) return l;
    PrintLayoutPreset? best;
    var bestScore = -1;
    for (final p in presets) {
      var score = 0;
      if (p.frontZone != null && p.frontZone == l.front?.zone) score += 4;
      if (p.backZone != null && p.backZone == l.back?.zone) score += 4;
      if ((p.frontZone != null) == (l.front != null)) score += 1;
      if ((p.backZone != null) == (l.back != null)) score += 1;
      if (score > bestScore) {
        best = p;
        bestScore = score;
      }
    }
    return best?.applyTo(l);
  }
}
