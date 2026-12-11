import 'dart:typed_data';

import 'package:design_forge/design_forge.dart' show DesignRecipe;
import 'package:design_studio/design_studio.dart';
import 'package:design_studio/garment_mockup.dart' show StudioGarments;
import 'package:flutter/painting.dart' show Color, Rect, Size;

import '../merch/merch_variant_lookup.dart';
import '../shared/garment_mockup/mockup_transform.dart';

/// The Roavvy t-shirt's print geometry, in one place, with the provenance of
/// every number written next to it.
///
/// The distinction this type exists to keep is between what the PROVIDER says
/// and what our MOCKUP says. They are not the same, they have drifted, and a
/// print file must be built from the first.
///
/// **Provider-backed** (Printful catalog product 12 / Gildan 64000):
///  * canvas 1800×2400 at 150 DPI = 12"×16", transparent — `printfile_id 1`
///    from `GET /mockup-generator/printfiles/12`, recorded in
///    `resolvePrintDimensions` and mirrored in `apps/functions/src/printDimensions.ts`.
///  * front AND back DTG print areas are both 12"×16" — `GET
///    /v2/catalog-products/12/mockup-styles?technique=dtg` (2026-05-07),
///    recorded at the top of `apps/functions/src/index.ts`.
///  * the back placement's own print area is 1014×1352 on Printful's 3000×3000
///    template — **0.75 aspect**, queried in M190 (commit e8c0eb85).
///  * chest logos: 3.5"×3.5", 3.0" below the top of the print area, centred
///    10.0" (wearer's left) or 2.0" (wearer's right) from the canvas left —
///    the M167 constants in `index.ts` that the live order pipeline prints to.
///
/// **Mockup-only, and NOT usable as print geometry**:
/// `BundledGarments.backPrintArea` is `(0.29, 0.10, 0.42, 0.56)` on a 487×640
/// photograph, an aspect of 0.571. Its WIDTH is provider-derived and correct —
/// 0.75 of the photographed torso, which measures 0.565 wide, giving 0.424 ≈
/// 0.42. Its HEIGHT is not: a 12"×16" print 0.42 photo-widths across is 0.426
/// photo-heights tall, not 0.56. The height was anchored to garment landmarks
/// ("just below the collar") rather than derived from the 12:16 ratio, so the
/// rect is 31% taller than the print it was calibrated from. It is preview
/// geometry, and production does not read it.
///
/// See `docs/engineering` — and the measurement checklist in the M26.1 report —
/// for what still needs a physical sample to confirm.
abstract final class TshirtPrintProfile {
  /// Printful catalog product (Gildan 64000) and its DTG printfile.
  static const int providerProductId = 12;
  static const int providerPrintfileId = 1;

  /// The printable area, in inches. Front and back are the same area.
  static const double printAreaWidthInches = 12.0;
  static const double printAreaHeightInches = 16.0;

  /// Chest-logo geometry, in inches on the print file (M167, `index.ts`).
  static const double logoInches = 3.5;
  static const double logoTopInches = 3.0;
  static const double leftChestCentreInches = 10.0;
  static const double rightChestCentreInches = 2.0;

  static MerchPrintDimensions get dimensions {
    final dims = resolvePrintDimensions(product: MerchProduct.tshirt);
    if (dims == null) {
      throw ProductionRenderException(
        'no print dimensions are configured for the t-shirt',
      );
    }
    return dims;
  }

  /// The canvas, as pixels.
  static Rect get canvas {
    final d = dimensions;
    return Rect.fromLTWH(0, 0, d.widthPx.toDouble(), d.heightPx.toDouble());
  }

  /// Where artwork may print, in canvas pixels, for [placement].
  ///
  /// A full print fills the whole printable area — the canvas IS the printable
  /// area, at 12"×16". A chest logo is a fixed physical size in a fixed
  /// physical place, so it is measured in inches exactly as the fulfiller
  /// measures it.
  static Rect artworkArea(PrintPlacement placement) {
    final d = dimensions;
    switch (placement) {
      case PrintPlacement.backFull:
      case PrintPlacement.frontFull:
        return canvas;
      case PrintPlacement.frontLeftChest:
      case PrintPlacement.frontRightChest:
        final px = logoInches * d.dpi;
        final centre =
            (placement == PrintPlacement.frontLeftChest
                ? leftChestCentreInches
                : rightChestCentreInches) *
            d.dpi;
        return Rect.fromLTWH(centre - px / 2, logoTopInches * d.dpi, px, px);
      case PrintPlacement.backUpper:
        return zoneArea(const ZonePrint(PrintZone.upperBack));
      case PrintPlacement.backNeck:
        return zoneArea(const ZonePrint(PrintZone.backNeck));
      case PrintPlacement.none:
        throw ProductionRenderException(
          'PrintPlacement.none has no printable area',
        );
    }
  }

  /// Where a [PrintLayout] zone prints, in canvas pixels: the zone's inches
  /// (at the customer's size) at the print file's dpi. At full size the
  /// shipped zones land exactly on [artworkArea]'s rects.
  static Rect zoneArea(ZonePrint zone) => inchesToCanvas(zone.areaInches);

  /// A rect in print-file inches, in canvas pixels.
  static Rect inchesToCanvas(Rect r) {
    final d = dimensions;
    return Rect.fromLTWH(
      r.left * d.dpi,
      r.top * d.dpi,
      r.width * d.dpi,
      r.height * d.dpi,
    );
  }
}

/// What the customer's front choice means at the production boundary.
///
/// Total and explicit: every [FrontFit] maps to exactly one [PrintPlacement],
/// and `full` maps to [PrintPlacement.frontFull] — which is a different thing
/// from a chest logo and can no longer be confused with one, because no string
/// is involved.
PrintPlacement frontPlacementOf(StudioController c) => switch (c.frontFit) {
  FrontFit.none => PrintPlacement.none,
  FrontFit.full => PrintPlacement.frontFull,
  FrontFit.chest =>
    c.chestRight
        ? PrintPlacement.frontRightChest
        : PrintPlacement.frontLeftChest,
};

/// The print file spec for one [placement] of the customer's finished design.
///
/// Returns **null** for [PrintPlacement.none]: there is no artwork, so there is
/// no file, and the commerce layer sends nothing rather than a blank image.
///
/// [arrangement] is what the customer left on the Placement step. It is baked
/// into the file because the fulfiller drops the image into a fixed printable
/// area — an arrangement that lives outside the image does not survive the
/// hand-off.
ProductionRenderSpec? tshirtPrintSpec(
  PrintPlacement placement, {
  MockupTransform arrangement = MockupTransform.identity,
  ZonePrint? zone,
  PrintLayout? layout,
  String? garmentHex,
  GarmentKind kind = GarmentKind.tee,
}) {
  if (!placement.printsSomething) return null;
  assert(zone == null || zone.zone.placement == placement);
  final side = placement.side!;
  // M259: a face the garment can't print has no file (Printful would refuse
  // it; the layout controls never offer it).
  final faceInches = kind.printArea(side);
  if (faceInches == null) return null;
  final layoutArea = layout?.areaInches(side);
  // Drawn into the back file only; a front-only tee's mark is the separate
  // outside-label file ([renderLabelFile]).
  final mark = side == PrintSide.back && (layout?.printsMarkOnBack ?? false);
  final dims = TshirtPrintProfile.dimensions;
  // M252/M253: a garment face with its own file size (the racerback's 10"×12"
  // back, the micro-rib's 7"×8" faces): tee-inch zones scale onto it.
  final isFront = side == PrintSide.front;
  final scaled = kind.scale(front: isFront) != 1;
  final teeArea =
      layoutArea != null
          ? TshirtPrintProfile.inchesToCanvas(layoutArea)
          : zone == null
          ? TshirtPrintProfile.artworkArea(placement)
          : TshirtPrintProfile.zoneArea(zone);
  Rect onFile(Rect teeInchesRect) =>
      scaled
          ? TshirtPrintProfile.inchesToCanvas(
            kind.fileRect(teeInchesRect, front: isFront),
          )
          : TshirtPrintProfile.inchesToCanvas(teeInchesRect);
  Rect pxToInches(Rect px) => Rect.fromLTWH(
    px.left / dims.dpi,
    px.top / dims.dpi,
    px.width / dims.dpi,
    px.height / dims.dpi,
  );
  return ProductionRenderSpec(
    placement: placement,
    canvasWidthPx:
        scaled ? (faceInches.width * dims.dpi).round() : dims.widthPx,
    canvasHeightPx:
        scaled ? (faceInches.height * dims.dpi).round() : dims.heightPx,
    dpi: dims.dpi,
    // M267: a laid-out face on another garment prints at that garment's
    // own standard spot for the zone, not the tee's spot scaled.
    artworkArea:
        kind != GarmentKind.tee && layout?.fileInches(side, kind) != null
            ? TshirtPrintProfile.inchesToCanvas(layout!.fileInches(side, kind)!)
            : scaled
            ? onFile(pxToInches(teeArea))
            : teeArea,
    marks: [
      if (mark)
        PrintMark(
          rect: onFile(PrintLayout.markInches),
          ink: BrandMark.inkFor(
            StudioGarments.parseHex(garmentHex) ?? const Color(0xFF0E0E0E),
          ),
        ),
    ],
    // M248: a chest crest hangs from the top of its box, as previewed.
    alignTop: layout?.alignsTop(side) ?? false,
    transparent: dims.transparent,
    productKey: kind.productType,
    arrangement: PrintArrangement(
      translation: arrangement.translation,
      rotation: arrangement.rotation,
      scale: arrangement.scale,
    ),
  );
}

/// The outside back-neck label file (Printful `label_outside`, 3"×3" at the
/// print profile's dpi) carrying the Roavvy mark — for a front-only tee whose
/// [PrintLayout.printsMarkAsLabel] (M234). Null when the layout doesn't print
/// the mark as a label (it is drawn into the back file instead, or is off).
Future<Uint8List?> renderLabelFile(
  PrintLayout? layout,
  String? garmentHex, {
  GarmentKind kind = GarmentKind.tee,
}) {
  if (layout == null || !layout.printsMarkAsLabel) return Future.value(null);
  // M259: the garment's table says which label carries the mark.
  final inside = kind.markLabel == GarmentLabel.inside;
  return BrandMarkLabel.render(
    shirt: StudioGarments.parseHex(garmentHex) ?? const Color(0xFF0E0E0E),
    // M252: the racerback has no outside label; its mark is the 2"×0.75"
    // inside label (Printful `label_inside`), the mark scaled to fit.
    sizeInches: inside ? tankLabelFileInches : PrintLayout.labelFileInches,
    markInches: inside ? tankLabelMarkInches : PrintLayout.labelMarkInches,
    // The inside label prints at 300 dpi.
    dpi: inside ? 300 : TshirtPrintProfile.dimensions.dpi,
  );
}

/// The tank's inside-label file (Printful `label_inside`), in inches.
const Size tankLabelFileInches = Size(2, 0.75);

/// The mark on the tank's inside label: the back mark's 2.5"×0.55" box at
/// 0.7×, centred on the label.
const Rect tankLabelMarkInches = Rect.fromLTWH(0.125, 0.1825, 1.75, 0.385);

/// Both print files for the design the customer approved.
///
/// The explicit production boundary: nothing in the Studio calls this, so no
/// amount of editing, scrolling or re-rendering can trigger a print render.
/// A host calls it once, deliberately, when a design is being turned into
/// something physical.
///
/// The BACK is the primary design and is always produced. The FRONT is
/// produced only when the customer chose one. Each face is rendered from its
/// own recipe, independently — rendering one cannot disturb the other, and
/// neither touches the live session.
///
/// With a [layout] (a Signature tee's print layout), the layout decides
/// instead: each face prints in its zone at its size, and a face the layout
/// leaves blank produces no file — so a front-only tee has no back file.
Future<List<ProductionArtwork>> renderPrintFiles(
  StudioController c, {
  MockupTransform frontPlacement = MockupTransform.identity,
  MockupTransform backPlacement = MockupTransform.identity,
  PrintLayout? layout,
  String? garmentHex,
  GarmentKind kind = GarmentKind.tee,
}) async {
  final printer = ProductionRenderer(c.service.renderer);
  final garment = c.garment;
  // The shirt actually ordered. A Signature tee's recipe is kept exactly as
  // approved, so its own palette may name a different shirt; the chosen one
  // rides beside it ([GarmentCartRequest.garmentColourHex]) and decides the
  // Roavvy mark's ink — dark on light shirts, light on dark ones.
  final shirtHex = garmentHex ?? garment.garmentColour;
  final out = <ProductionArtwork>[];

  final faces = <(PrintPlacement, DesignRecipe, MockupTransform, ZonePrint?)>[
    if (layout == null) ...[
      (PrintPlacement.backFull, c.hero, backPlacement, null),
      (frontPlacementOf(c), c.frontFace, frontPlacement, null),
    ] else ...[
      if (layout.back case final z?)
        (z.zone.placement, c.hero, backPlacement, z),
      if (layout.front case final z?)
        (z.zone.placement, c.frontFace, frontPlacement, z),
    ],
  ];
  for (final (placement, recipe, arrangement, zone) in faces) {
    final spec = tshirtPrintSpec(
      placement,
      arrangement: arrangement,
      zone: zone,
      layout: layout,
      garmentHex: shirtHex,
      kind: kind,
    );
    if (spec == null) continue;
    final art = await printer.render(recipe, spec);
    out.add(
      ProductionArtwork(
        recipeId: art.recipeId,
        garmentId: garment.garmentId,
        placement: art.placement,
        widthPx: art.widthPx,
        heightPx: art.heightPx,
        dpi: art.dpi,
        format: art.format,
        bytes: art.bytes,
        imageHash: art.imageHash,
        engineVersion: art.engineVersion,
        grammarVersion: art.grammarVersion,
        assetsVersion: art.assetsVersion,
        schemaVersion: art.schemaVersion,
        productKey: art.productKey,
        elapsed: art.elapsed,
      ),
    );
  }
  return out;
}
