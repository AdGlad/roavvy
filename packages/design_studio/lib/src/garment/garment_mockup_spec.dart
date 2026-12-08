import 'package:flutter/widgets.dart';

/// What the garment-mockup renderer needs to know to composite a design onto a
/// garment: which photo, where the printable area sits on it, and where the
/// fabric shading comes from.
///
/// Deliberately free of any commerce vocabulary (no product, no print size, no
/// Printful geometry) so both the V1 merch flow and Studio V2 can share one
/// renderer without either importing the other. Callers layer their own domain
/// on top — `ProductMockupSpec` adds the merch registry, Studio V2 picks from
/// [BundledGarments].
@immutable
class GarmentMockupSpec {
  const GarmentMockupSpec({
    required this.assetPath,
    required this.printAreaNorm,
    this.srcRectNorm,
    this.shadowMapAssetPath,
    this.tintColour,
    this.artworkAlignTop = false,
  });

  /// Flutter asset path of the garment photo (must be declared in pubspec).
  final String assetPath;

  /// Printable area in normalised (0–1) coordinates of the effective (post-crop)
  /// garment image, `Rect.fromLTWH` semantics.
  final Rect printAreaNorm;

  /// Optional source crop of [assetPath], normalised. Null uses the whole image.
  final Rect? srcRectNorm;

  /// Optional greyscale fabric shadow/wrinkle map bundled alongside the garment
  /// photo. Null means the photo's own luminance supplies the folds.
  final String? shadowMapAssetPath;

  /// When set, the garment is recoloured to this exact colour: its backdrop is
  /// removed, its luminance normalised, and the result multiplied by this
  /// colour, so the folds survive and the shirt reads as precisely this hex.
  ///
  /// This is what lets a palette offer colours no photograph exists for.
  final Color? tintColour;

  /// Whether the artwork hangs from the top of [printAreaNorm] rather than
  /// sitting centred in it — a chest crest (M248), matching the print file
  /// (`ProductionRenderSpec.alignTop`).
  final bool artworkAlignTop;

  /// The image whose luminance supplies the fabric shading pass.
  String get shadingAssetPath => shadowMapAssetPath ?? assetPath;

  /// A cache key that distinguishes every visually distinct garment layer.
  String get garmentKey =>
      tintColour == null
          ? assetPath
          : '$assetPath#${tintColour!.toARGB32().toRadixString(16)}';

  GarmentMockupSpec withTint(Color? colour) => GarmentMockupSpec(
    assetPath: assetPath,
    printAreaNorm: printAreaNorm,
    srcRectNorm: srcRectNorm,
    shadowMapAssetPath: shadowMapAssetPath,
    tintColour: colour,
    artworkAlignTop: artworkAlignTop,
  );
}

/// The bundled garment photography and its printable geometry — one source of
/// truth shared by the merch registry and Studio V2, so the two can never drift
/// apart about where a design actually prints.
abstract final class BundledGarments {
  /// Per-colour t-shirt photos. Keys are the photographed colours; palettes with
  /// more colours than this should tint [tintBase] instead of mapping onto a
  /// near-miss photo.
  static const tshirtFront = <String, String>{
    'Black': 'assets/mockups/Black-tshirt-front.jpeg',
    'White': 'assets/mockups/White-tshirt-front.jpg',
    'Blue': 'assets/mockups/Blue-tshirt-front.jpeg',
    'Grey': 'assets/mockups/Grey-tshirt-front.jpeg',
    'Red': 'assets/mockups/Red-tshirt-front.jpeg',
  };

  static const tshirtBack = <String, String>{
    'Black': 'assets/mockups/Black-tshirt-back.jpeg',
    'White': 'assets/mockups/White-tshirt-back.jpg',
    'Blue': 'assets/mockups/Blue-tshirt-back.jpeg',
    'Grey': 'assets/mockups/Grey-tshirt-back.jpeg',
    'Red': 'assets/mockups/Red-tshirt-back.jpeg',
  };

  /// The photos used as the neutral base for tinting.
  ///
  /// The GREY shirt, deliberately — not the white one. Recolouring needs the
  /// garment separated from the studio sweep, and a white shirt on a white
  /// sweep cannot be: its blown-out shoulders are pixel-identical to the
  /// background, with no edge between them to find. Using it bit black holes
  /// out of both shoulders on screen. The grey shirt has an unambiguous edge,
  /// and its mid luminance leaves headroom to scale both up toward Sand and
  /// down toward Navy. Framing matches the rest of the set, so the print areas
  /// land identically.
  static const tintBaseFront = 'assets/mockups/Grey-tshirt-front.jpeg';
  static const tintBaseBack = 'assets/mockups/Grey-tshirt-back.jpeg';

  /// The garment photographs' pixel dimensions.
  ///
  /// A print area is normalised to the PHOTO, so its real shape is only known
  /// once the photo's proportions are — a 0.42 × 0.56 region is not 3:4 on a
  /// 487 × 640 shirt. The print file has to be cut to that same shape or a
  /// design previews at one aspect and prints at another, and the two faces are
  /// not photographed alike. `print_parity_test` holds these to the shipped
  /// assets, so new photography cannot silently change the geometry.
  static const tintBaseFrontSize = Size(513, 640);
  static const tintBaseBackSize = Size(487, 640);

  /// Full printable areas, normalised to the garment photo. A design at the
  /// largest print size fills these exactly; smaller sizes fill a centred
  /// fraction. Calibrated against Printful's real DTG geometry (see the merch
  /// registry for the derivation).
  static const frontLeftChestArea = Rect.fromLTWH(0.55, 0.25, 0.18, 0.25);
  static const frontCenterArea = Rect.fromLTWH(0.25, 0.22, 0.50, 0.40);
  static const frontRightChestArea = Rect.fromLTWH(0.27, 0.25, 0.18, 0.25);
  static const backPrintArea = Rect.fromLTWH(0.29, 0.10, 0.42, 0.56);

  // ── Women's racerback tank (M252) ──────────────────────────────────────
  //
  // Printful's own Next Level 1533 ghost templates (874774 front, 874754
  // back), their grey shading cropped to the tee's 4:5 framing.

  static const tankTintBaseFront = 'assets/mockups/Grey-tank-front.jpeg';
  static const tankTintBaseBack = 'assets/mockups/Grey-tank-back.jpeg';
  static const tankPhotoSize = Size(512, 640);

  /// The tank's whole front print file (12"×16") on its photo, from the
  /// template's print area (932, 724, 1124×1499 of 3000).
  static const tankFrontPrintArea = Rect.fromLTWH(0.2575, 0.2501, 0.4737, 0.5052);

  /// The tank's whole back print file (10"×12"), from (930, 1157,
  /// 1144×1372 of 3000).
  static const tankBackPrintArea = Rect.fromLTWH(0.2589, 0.3972, 0.4839, 0.4638);

  /// A tank spec for [colour]; [printArea] defaults to the face's whole file.
  static GarmentMockupSpec tank({
    required Color colour,
    bool front = true,
    Rect? printArea,
    bool alignTop = false,
  }) => GarmentMockupSpec(
    assetPath: front ? tankTintBaseFront : tankTintBaseBack,
    printAreaNorm:
        printArea ?? (front ? tankFrontPrintArea : tankBackPrintArea),
    tintColour: colour,
    artworkAlignTop: alignTop,
  );

  // ── Women's micro-rib tank (M253) ──────────────────────────────────────
  //
  // Printful's Bella+Canvas 1012 ghost templates (389436 front, 389485 back),
  // their grey shading cropped like the racerback's.

  static const ribTintBaseFront = 'assets/mockups/Grey-ribtank-front.jpeg';
  static const ribTintBaseBack = 'assets/mockups/Grey-ribtank-back.jpeg';

  /// The rib tank's 7"×8" print area on each photo, from the templates'
  /// print areas (993, 1120 / 1285, 1031×1178 of 3000).
  static const ribFrontPrintArea = Rect.fromLTWH(0.2826, 0.3801, 0.4434, 0.4052);
  static const ribBackPrintArea = Rect.fromLTWH(0.2844, 0.4365, 0.4463, 0.4078);

  /// A micro-rib tank spec for [colour].
  static GarmentMockupSpec ribTank({
    required Color colour,
    bool front = true,
    Rect? printArea,
    bool alignTop = false,
  }) => GarmentMockupSpec(
    assetPath: front ? ribTintBaseFront : ribTintBaseBack,
    printAreaNorm: printArea ?? (front ? ribFrontPrintArea : ribBackPrintArea),
    tintColour: colour,
    artworkAlignTop: alignTop,
  );

  static const posterAsset = 'assets/mockups/poster_a4.png';
  static const posterPrintArea = Rect.fromLTWH(0.05, 0.05, 0.90, 0.90);

  /// A t-shirt spec for [colour], recoloured when the palette has no photograph
  /// of it. [front] picks the face; [printArea] defaults to the face's main
  /// print region.
  static GarmentMockupSpec tshirt({
    required Color colour,
    bool front = true,
    Rect? printArea,
    bool alignTop = false,
  }) {
    final base = front ? tintBaseFront : tintBaseBack;
    return GarmentMockupSpec(
      assetPath: base,
      printAreaNorm: printArea ?? (front ? frontCenterArea : backPrintArea),
      tintColour: colour,
      artworkAlignTop: alignTop,
    );
  }
}
