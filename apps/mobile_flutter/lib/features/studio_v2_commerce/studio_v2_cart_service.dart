import 'dart:ui' as ui;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:design_studio/design_studio.dart';

import '../merch/merch_cart_item.dart';
import '../merch/merch_cart_repository.dart';
import '../merch/merch_storage_uploader.dart';
import '../merch/merch_variant_lookup.dart';
import '../merch/shopify_pricing_repository.dart' show MerchPrices;
import '../merch/product_mockup_specs.dart' show ImageSize;
import '../shared/garment_mockup/mockup_transform.dart';
import '../studio_v2/commerce/garment_cart_request.dart';
import 'production_print_specs.dart';
import 'signature_tees/tee_reorder.dart' show TeeReorder;
import 'studio_v2_cart_adapter.dart' show StudioV2CartAdapter;

/// What COMMERCE needs the customer to decide, and the design does not.
///
/// Size and quantity are not design properties and never reach a
/// [DesignRecipe]: the same shirt design is the same design in S or in 2XL.
/// They live here, beside the variant they resolve.
class StudioV2PurchaseOptions {
  const StudioV2PurchaseOptions({
    required this.size,
    this.quantity = 1,
    this.preview,
    this.shipTo,
  });

  /// The ship-to country (M270); null uses the phone's region.
  final String? shipTo;

  final String size;
  final int quantity;

  /// The shirt as it looked on the design page (M268): kept for the new
  /// cart item, shown dimmed while Printful makes the official mockup.
  final ui.Image? preview;

  bool get isValid =>
      (tshirtSizes.contains(size) || tankSizes.contains(size)) &&
      quantity >= 1 &&
      quantity <= 10;
}

/// Where an attempt stopped. Carried on a failure so the customer sees one
/// sentence and the log sees the truth.
enum StudioV2CartStage {
  colour,
  variant,
  options,

  /// The cart already holds [kMaxCartItems] designs (M278).
  cartFull,
  render,
  upload,
  order,
}

/// What the buyer sees when the cart is full (M278).
const String kCartFullMessage =
    'Your cart is full. Check out or remove a design to add another.';

/// The result of trying to put a Studio design in the cart.
sealed class StudioV2CartOutcome {
  const StudioV2CartOutcome();
}

/// It is in the cart. Since M279 there is no per-item checkout: the cart
/// checks out as a whole, so [checkoutUrl] is null from current servers.
class StudioV2CartAdded extends StudioV2CartOutcome {
  const StudioV2CartAdded({
    required this.cartItemId,
    required this.metadata,
    this.checkoutUrl,
    this.totalPrice,
  });

  final String cartItemId;
  final StudioV2CartMetadata metadata;
  final String? checkoutUrl;
  final String? totalPrice;
}

/// Everything worked except the part that spends money.
///
/// The print files are rendered and uploaded and the variant is resolved —
/// the whole pipeline has run — but `createMerchCart` was withheld because
/// Studio V2 fulfilment is gated (M26.1: the print placement has not been
/// measured on a physical garment yet). Nothing is in the cart, and nothing
/// can be paid for.
class StudioV2CartPrepared extends StudioV2CartOutcome {
  const StudioV2CartPrepared(this.metadata);

  final StudioV2CartMetadata metadata;
}

/// It did not work, and nothing was created.
class StudioV2CartFailed extends StudioV2CartOutcome {
  const StudioV2CartFailed(this.stage, this.message, {this.cause});

  final StudioV2CartStage stage;

  /// One sentence, for the customer.
  final String message;
  final Object? cause;
}

/// What a cart item remembers about the design that made it.
///
/// The cart is commerce's model, not the design's — so this is metadata ON a
/// cart item, never a [DesignRecipe] pretending to be one. It is enough to
/// trace any shirt back to the exact design a customer approved, and to tell
/// whether two attempts produced the same file.
class StudioV2CartMetadata {
  const StudioV2CartMetadata({
    required this.garmentId,
    required this.variantId,
    required this.colour,
    required this.size,
    required this.quantity,
    required this.faces,
    required this.configId,
    this.title,
  });

  final String garmentId;
  final String variantId;
  final String colour;
  final String size;
  final int quantity;

  /// One entry per printed face, keyed by its explicit placement.
  final List<StudioV2PrintedFace> faces;

  /// The id the uploaded files and the server-side config share.
  final String configId;
  final String? title;

  StudioV2PrintedFace? faceAt(PrintPlacement placement) {
    for (final f in faces) {
      if (f.placement == placement) return f;
    }
    return null;
  }

  bool get hasFrontPrint =>
      faces.any((f) => f.placement.side == PrintSide.front);

  Map<String, dynamic> toMap() => {
    'studioV2': {
      'garmentId': garmentId,
      'configId': configId,
      if (title != null) 'title': title,
      'faces': [for (final f in faces) f.toMap()],
    },
  };
}

/// One print file, and which placement it is for.
class StudioV2PrintedFace {
  const StudioV2PrintedFace({
    required this.placement,
    required this.recipeId,
    required this.imageHash,
    required this.storagePath,
    required this.widthPx,
    required this.heightPx,
    required this.dpi,
    required this.engineVersion,
  });

  final PrintPlacement placement;

  /// The design this file IS — the same content hash the Studio and the
  /// wardrobe use.
  final String recipeId;

  /// A hash of the bytes actually uploaded. Two identical attempts produce the
  /// same value, which is what makes a repeat tap safe to recognise.
  final String imageHash;
  final String storagePath;
  final int widthPx;
  final int heightPx;
  final int dpi;
  final String engineVersion;

  Map<String, dynamic> toMap() => {
    'placement': placement.name,
    'recipeId': recipeId,
    'imageHash': imageHash,
    'storagePath': storagePath,
    'widthPx': widthPx,
    'heightPx': heightPx,
    'dpi': dpi,
    'engineVersion': engineVersion,
  };
}

/// Calls the existing `createMerchCart` Cloud Function.
///
/// Every Printful credential and every privileged call stays server-side, as
/// it already does for V1: the client sends storage paths and a variant, and
/// gets back a checkout URL.
typedef CreateMerchCart =
    Future<Map<String, dynamic>> Function(Map<String, dynamic> payload);

Future<Map<String, dynamic>> _callCreateMerchCart(
  Map<String, dynamic> payload,
) async {
  final callable = FirebaseFunctions.instance.httpsCallable('createMerchCart');
  final response = await callable
      .call<Map<String, dynamic>>(payload)
      .timeout(StudioV2CartService.callTimeout);
  return response.data;
}

/// Puts a finished Studio design into the EXISTING Roavvy cart.
///
/// The whole point of this class is what it does NOT do. It does not process
/// images — the bytes that reach Storage are the exact bytes
/// [renderPrintFiles] produced, never re-fitted, re-scaled or re-placed by
/// [MerchImageProcessor]. It does not decide placement from a string: each
/// file is carried with its [PrintPlacement] and mapped to Printful's own
/// vocabulary at the last moment. And it does not build a cart: it writes a
/// [MerchCartItem] through the repository V1 already uses, calls the same
/// `createMerchCart` function, and stops.
class StudioV2CartService {
  StudioV2CartService({
    MerchStorageUploader? uploader,
    CreateMerchCart? createMerchCart,
    FirebaseFirestore? firestore,
    this.now = DateTime.now,
  }) : _uploader = uploader,
       _createMerchCart = createMerchCart ?? _callCreateMerchCart,
       _firestore = firestore;

  /// Everything Firebase is resolved lazily and on use. Touching
  /// `FirebaseStorage.instance` or `FirebaseFirestore.instance` in a
  /// constructor throws on a build with no Firebase — which is how the Studio
  /// came to open to a black screen once already.
  final MerchStorageUploader? _uploader;
  MerchStorageUploader get _storage => _uploader ?? MerchStorageUploader();

  /// The existing server-side commerce entrypoint. Injected so the hand-off is
  /// testable, and resolved lazily inside the default implementation: with
  /// fulfilment closed the whole pipeline runs without Cloud Functions
  /// existing at all.
  final CreateMerchCart _createMerchCart;
  final FirebaseFirestore? _firestore;
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;
  final DateTime Function() now;

  static const Duration callTimeout = Duration(seconds: 90);

  /// Printful's own placement names. The bridge from the explicit model to the
  /// provider's vocabulary happens HERE and nowhere else, so no ambiguous word
  /// can travel through the app carrying a decision with it.
  static String printfulPlacement(PrintPlacement p) => switch (p) {
    // Every back zone is a position on the one back print file — the zone is
    // baked into its pixels, exactly as a chest logo is on the front.
    PrintPlacement.backFull ||
    PrintPlacement.backUpper ||
    PrintPlacement.backNeck => 'back',
    PrintPlacement.frontFull => 'front',
    PrintPlacement.frontLeftChest => 'front_left',
    PrintPlacement.frontRightChest => 'front_right',
    PrintPlacement.none =>
      throw ArgumentError(
        'PrintPlacement.none has no Printful placement — send no file instead',
      ),
  };

  /// Where a face's print file is uploaded. Front and back can never collide,
  /// so back bytes cannot end up at a front path.
  static String storagePathFor(PrintPlacement p, String configId) =>
      p.side == PrintSide.back
          ? 'back_print_files/$configId.png'
          : 'front_print_files/$configId.png';

  /// Where the outside back-neck label file (M234) is uploaded.
  static String labelStoragePathFor(String configId) =>
      'label_files/$configId.png';

  /// Renders, uploads and (when fulfilment is open) orders.
  ///
  /// Atomic in the only sense that matters to a customer: a cart item is
  /// written **after** every print file has rendered and uploaded and the
  /// order call has succeeded. A failure at any earlier step leaves the cart
  /// exactly as it was, and leaves the Studio session untouched.
  Future<StudioV2CartOutcome> addToCart({
    required GarmentCartRequest request,
    required StudioV2PurchaseOptions options,
    required String uid,
    required String buyerCountry,
    required bool fulfilmentEnabled,
    MockupTransform frontPlacement = MockupTransform.identity,
    MockupTransform backPlacement = MockupTransform.identity,
  }) async {
    if (!options.isValid || !request.kind.sizes.contains(options.size)) {
      return const StudioV2CartFailed(
        StudioV2CartStage.options,
        'Choose a size before adding this to your cart.',
      );
    }

    // ── The shirt the store can actually make ────────────────────────────
    // M252/M253: the tanks' colours are their store labels; the tee's map
    // from Studio names.
    final kindColours = switch (request.kind) {
      GarmentKind.tank => tankGarments,
      GarmentKind.rib => ribGarments,
      GarmentKind.tee => null,
    };
    final colour =
        kindColours != null
            ? (kindColours.any((g) => g.$2 == request.garmentColourName)
                ? request.garmentColourName
                : null)
            : StudioV2CartAdapter.v1ColourName(request.garmentColourName);
    if (colour == null) {
      return StudioV2CartFailed(
        StudioV2CartStage.colour,
        "${request.garmentColourName} isn't available to order yet — "
        'pick another shirt colour.',
      );
    }
    final String variantId;
    try {
      variantId = switch (request.kind) {
        // M252/M253: the server maps a tank's key to the store variant.
        GarmentKind.tank => tankVariantId(colour, options.size),
        GarmentKind.rib => ribVariantId(colour, options.size),
        GarmentKind.tee => resolveVariantGid(
          product: MerchProduct.tshirt,
          colour: colour,
          size: options.size,
        ),
      };
    } catch (e) {
      return StudioV2CartFailed(
        StudioV2CartStage.variant,
        "That size isn't in stock in this colour.",
        cause: e,
      );
    }

    // ── Room in the cart (M278) ──────────────────────────────────────────
    // Checked before anything is rendered or uploaded. Only when ordering is
    // open: a prepared-only run adds nothing to the cart.
    if (fulfilmentEnabled) {
      int inCart = 0;
      try {
        inCart = await MerchCartRepository(_db).countOpen(uid);
      } catch (_) {
        // Unknown: the cart screen still caps checkout at kMaxCartItems.
      }
      if (inCart >= kMaxCartItems) {
        return const StudioV2CartFailed(
          StudioV2CartStage.cartFull,
          kCartFullMessage,
        );
      }
    }

    // ── The artwork the customer approved ────────────────────────────────
    final List<ProductionArtwork> files;
    try {
      files = await renderPrintFiles(
        request.session,
        frontPlacement: frontPlacement,
        backPlacement: backPlacement,
        layout: request.layout,
        garmentHex: request.garmentColourHex,
        kind: request.kind,
      );
    } catch (e) {
      return StudioV2CartFailed(
        StudioV2CartStage.render,
        "We couldn't prepare your design for printing. Try again.",
        cause: e,
      );
    }
    // At most one file per face, and at least one face. Without a print
    // layout the back is the primary design and must be there; a layout may
    // leave it blank (a front-only tee).
    final backs = files.where((f) => f.placement.side == PrintSide.back);
    final fronts = files.where((f) => f.placement.side == PrintSide.front);
    final malformed =
        backs.length > 1 ||
        fronts.length > 1 ||
        files.isEmpty ||
        (request.layout == null && backs.length != 1) ||
        (request.layout != null &&
            (backs.length != (request.layout!.back == null ? 0 : 1) ||
                fronts.length != (request.layout!.front == null ? 0 : 1)));
    if (malformed) {
      return StudioV2CartFailed(
        StudioV2CartStage.render,
        "We couldn't prepare your design for printing. Try again.",
        cause: StateError(
          'unexpected print files: ${files.map((f) => f.placement.name)}',
        ),
      );
    }

    // ── Upload, all of it or none of it ──────────────────────────────────
    final configId =
        '${request.garment.garmentId}-${now().millisecondsSinceEpoch}';
    final faces = <StudioV2PrintedFace>[];
    String? labelPath;
    try {
      // M234: a front-only tee carries the Roavvy mark as the fulfiller's own
      // outside back-neck label (it has no back file to draw it into).
      final label = await renderLabelFile(
        request.layout,
        request.garmentColourHex,
        kind: request.kind,
      );
      if (label != null) {
        labelPath = labelStoragePathFor(configId);
        await _storage.upload(label, labelPath);
      }
      for (final f in files) {
        final path = storagePathFor(f.placement, configId);
        await _storage.upload(f.bytes, path);
        faces.add(
          StudioV2PrintedFace(
            placement: f.placement,
            recipeId: f.recipeId,
            imageHash: f.imageHash,
            storagePath: path,
            widthPx: f.widthPx,
            heightPx: f.heightPx,
            dpi: f.dpi,
            engineVersion: f.engineVersion,
          ),
        );
      }
    } catch (e) {
      // Nothing has been created yet, so there is nothing to unwind — the cart
      // is untouched and an orphaned upload costs a few hundred kilobytes.
      return StudioV2CartFailed(
        StudioV2CartStage.upload,
        "We couldn't upload your design. Check your connection and try again.",
        cause: e,
      );
    }

    // M235: what the design is, plus what was ordered — "Buy again" reopens
    // it from here. Only for a design that says what it is (a Signature tee).
    final designRef = request.designRef;
    final teeDesign =
        designRef == null
            ? null
            : TeeReorder.forOrder(
              designRef,
              layout: request.layout,
              garmentHex: request.garmentColourHex,
              garmentName: request.garmentColourName,
              size: options.size,
              quantity: options.quantity,
              title: request.title,
            );

    // M278: a cart line holds 1–kMaxCartQuantity of a design.
    final quantity = options.quantity.clamp(1, kMaxCartQuantity);

    final metadata = StudioV2CartMetadata(
      garmentId: request.garment.garmentId,
      variantId: variantId,
      colour: colour,
      size: options.size,
      quantity: options.quantity,
      faces: faces,
      configId: configId,
      title: request.title,
    );

    // ── The gate ─────────────────────────────────────────────────────────
    // Everything above is reversible. `createMerchCart` is where a design
    // becomes a checkout somebody can pay for, so it is the step that waits
    // for a physical print to be measured.
    if (!fulfilmentEnabled) return StudioV2CartPrepared(metadata);

    final Map<String, dynamic> result;
    try {
      result = await _createMerchCart({
        // M279: prepare the design and its mockup only. The whole cart gets
        // one Shopify checkout later (createCartCheckout), so no per-item
        // Shopify cart is made.
        'prepareOnly': true,
        'variantId': variantId,
        'selectedCountryCodes': request.selectedCountryCodes,
        'buyerCountry': buyerCountry,
        'quantity': quantity,
        'clientConfigId': configId,
        // Placement travels as Printful's own name, derived from the
        // explicit model. A face that prints nothing sends no path and no
        // placement, so a blank face cannot become a blank image.
        for (final f in faces)
          if (f.placement.side == PrintSide.back) ...{
            'backPrintStoragePath': f.storagePath,
            'backPosition': printfulPlacement(f.placement),
          },
        for (final f in faces)
          if (f.placement.side == PrintSide.front) ...{
            'frontPrintStoragePath': f.storagePath,
            'frontPosition': printfulPlacement(f.placement),
          },
        // M234: Printful `label_outside` — only ever without a back file.
        if (labelPath != null) 'labelOutsideStoragePath': labelPath,
        // M234: the traveller removed the Roavvy mark — the paid add-on line.
        if (request.layout?.chargesMarkFree ?? false) 'markFree': true,
        // M235: kept on the order for "Buy again" (optional; older servers
        // ignore it).
        if (teeDesign != null) TeeReorder.field: teeDesign,
      });
    } catch (e) {
      return StudioV2CartFailed(
        StudioV2CartStage.order,
        "We couldn't reach the store. Your design is safe — try again.",
        cause: e,
      );
    }

    // ── Only now does a cart item exist ──────────────────────────────────
    // M279: no checkoutUrl from a prepare-only call; the item is ready for
    // the whole-cart checkout once Printful's mockup arrives (M269).
    final item = MerchCartItem(
      id: configId,
      status: MerchCartItemStatus.mockupReady,
      productType: request.kind.productType,
      variantId: variantId,
      // V2 designs are not built from V1 card templates; the field is required
      // by the existing model, and 'grid' is its neutral value.
      templateType: 'grid',
      colour: colour,
      size: options.size,
      // The cart's own placement vocabulary, kept truthful: each face says
      // which zone it prints in, or 'none'.
      frontPosition: _cartPosition(faces, PrintSide.front),
      backPosition: _cartPosition(faces, PrintSide.back),
      imageSize: ImageSize.large,
      selectedCountryCodes: request.selectedCountryCodes,
      createdAt: now().toUtc(),
      updatedAt: now().toUtc(),
      title: request.title,
      merchConfigId: result['merchConfigId'] as String?,
      checkoutUrl: result['checkoutUrl'] as String?,
      frontMockupUrl: result['frontMockupUrl'] as String?,
      backMockupUrl: result['backMockupUrl'] as String?,
      // M278: the cart's own quantity (1–5); changed in the cart.
      quantity: quantity,
      markFree: request.layout?.chargesMarkFree ?? false,
    );
    final repo = MerchCartRepository(_db);
    await repo.create(uid, item);
    // The design's own identity, on the cart document rather than in the cart
    // model: commerce does not need to understand a recipe to carry its id.
    await repo.update(uid, item.id, {
      ...metadata.toMap(),
      if (teeDesign != null) TeeReorder.field: teeDesign,
    });

    return StudioV2CartAdded(
      cartItemId: item.id,
      metadata: metadata,
      checkoutUrl: item.checkoutUrl,
      totalPrice: MerchPrices.formatMoney(result['totalPrice']),
    );
  }

  /// The existing cart's word for where [side]'s print sits. Derived from the
  /// explicit placement, never chosen independently of it.
  static String _cartPosition(List<StudioV2PrintedFace> faces, PrintSide side) {
    for (final f in faces) {
      if (f.placement.side == side) return cartPositionOf(f.placement);
    }
    return 'none';
  }
}
