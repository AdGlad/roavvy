import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:design_studio/design_studio.dart'
    show GarmentKind, PrintLayout, PrintSide;
import 'package:design_studio/garment_mockup.dart'
    show TeeBackdrop, teeBackdropFor, TeeSidesPreview, TeeView;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/country_names.dart';
import '../../../core/providers.dart';
import '../../merch/merch_variant_lookup.dart' show ribGarments, tankGarments;
import '../../merch/shopify_pricing_repository.dart'
    show MerchPrices, shopifyPricingProvider;
import '../../merch/print_sides.dart';
import '../../studio_v2/commerce/garment_cart_request.dart';
import '../../merch/cart_button.dart';
import '../../merch/merch_cart_screen.dart' show merchCartCountProvider;
import '../studio_v2_cart_adapter.dart';
import '../studio_v2_cart_service.dart' show StudioV2PurchaseOptions;
import 'signature_tee_widgets.dart';
import 'signature_tees.dart';
import '../../../core/commerce/commerce_access.dart';
import '../../merch/shipping_quote.dart';
import 'tee_reorder.dart';
import 'tee_screen_controls.dart';

/// Puts a tee in the cart, true when it is now there. The default is the
/// Studio V2 cart adapter; tests inject a recorder.
typedef TeeAddToCart =
    Future<bool> Function(
      BuildContext context,
      GarmentCartRequest request,
      StudioV2PurchaseOptions options,
    );

Future<bool> _studioCart(
  BuildContext context,
  GarmentCartRequest r,
  StudioV2PurchaseOptions options,
) => const StudioV2CartAdapter().addToCart(context, r, options: options);

/// The signature tee product page (M200): the design, where it prints, the
/// shirt colour, a size, the price, Add to cart. The traveller picks one of
/// the country's signature designs, but nothing about a design can be changed
/// here — each is the approved Signature hero for [countryCode], exactly.
///
/// Where it prints can: a print layout (presets such as Crest + back, or a
/// zone and size per face), opening on the layout the pack was approved with.
/// The shirt turns with Front / Back / Both or a sideways swipe, and the
/// zone's largest printable area is outlined once the layout is being edited.
///
/// Opened only through `CommerceEntry.openSignatureTee`.
class SignatureTeeScreen extends ConsumerStatefulWidget {
  const SignatureTeeScreen({
    super.key,
    required this.countryCode,
    this.packId,
    this.pairWith,
    this.groupWith,
    this.reorder,
    this.onAddToCart = _studioCart,
    this.onOpenCart,
  });

  /// Opens the cart (M265): from the app bar, and from the "Added to your
  /// cart" panel. Null (tests, hosts without a cart) shows neither.
  final void Function(BuildContext context)? onOpenCart;

  /// "Buy again" (M235): the order being bought again. The page opens on its
  /// design, layout, Roavvy mark choice, shirt and size; the traveller can
  /// change any of it before adding to the cart as usual.
  final TeeReorder? reorder;

  /// The country — for a pair tee, the first (left) country.
  final String countryCode;

  /// The second (right) country of a pair tee (M213, ADR-185); null for a
  /// one-country tee. The page then offers the two-country designs, titled
  /// "Greece & Italy", with a swap that reverses the order.
  final String? pairWith;

  /// The countries after the first of a group tee (M241), in print order:
  /// two or more countries on one shirt, titled "Greece, Italy & Spain",
  /// with a button that reverses the order. Takes precedence over
  /// [pairWith]; null or empty (with no [pairWith]) is a one-country tee.
  final List<String>? groupWith;

  /// The design shown first; null (or a design the country doesn't have)
  /// shows the country's default design.
  final String? packId;
  final TeeAddToCart onAddToCart;

  @override
  ConsumerState<SignatureTeeScreen> createState() => _SignatureTeeScreenState();
}

class _SignatureTeeScreenState extends ConsumerState<SignatureTeeScreen> {
  late (String, String) _garment =
      widget.reorder?.garmentIn(_garmentsFor(_kind)) ??
      _garmentsFor(_kind).first;

  /// The garment chosen (M252): the tee, or the women's tank where the
  /// store sells it ([MerchPrices.tankAvailable]).
  late GarmentKind _kind = widget.reorder?.kind ?? GarmentKind.tee;

  /// The garments this store sells (M253): the tee, and each tank with a
  /// price.
  List<GarmentKind> _kindsFor(MerchPrices prices) => [
    GarmentKind.tee,
    if (prices.tankAvailable) GarmentKind.tank,
    if (prices.ribAvailable) GarmentKind.rib,
  ];

  /// [_kind], or the tee while the store doesn't sell it.
  GarmentKind _kindFor(MerchPrices prices) =>
      _kindsFor(prices).contains(_kind) ? _kind : GarmentKind.tee;

  List<(String, String)> _garmentsFor(GarmentKind k) => switch (k) {
    GarmentKind.tank => tankGarments,
    GarmentKind.rib => ribGarments,
    GarmentKind.tee => teeGarments,
  };

  void _setKind(GarmentKind k, [List<SignatureTee>? tees, SignatureTee? tee]) =>
      setState(() {
        if (k == _kind) return;
        _kind = k;
        // M259: a layout using a face the new garment lacks falls back to the
        // nearest preset it can print, with a one-line note.
        if (tee != null && tees != null) {
          final layout = _layoutFor(tee);
          final next = k.placements.fallback(layout);
          if (next != null && next != layout) {
            _setLayout(tees, tee, next);
            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
              SnackBar(
                key: const Key('tee-garment-fallback'),
                content: Text(
                  'The ${k.label.toLowerCase()} prints '
                  '${next.summary.toLowerCase()} instead.',
                ),
              ),
            );
          }
        }
        final list = _garmentsFor(k);
        // Keep the colour where the new garment has it, else its first.
        _garment = list.firstWhere(
          (g) => g.$2 == _garment.$2,
          orElse: () => list.first,
        );
        if (_size != null && !k.sizes.contains(_size)) _size = null;
      });
  late String? _packId = widget.packId ?? widget.reorder?.packId;

  /// A different design for the front (pack id); null prints [_packId] on
  /// both faces. Only shown and ordered while the layout prints both faces.
  String? _frontPackId;

  /// Whether the traveller has chosen the front's design (or is buying
  /// again). Until then a chest print shows the chest default design,
  /// Service Ribbons (M246).
  bool _frontPicked = false;

  /// Which side's design is being chosen (M236, M266): the design row and
  /// "Where it prints" are for this side. Null until the traveller picks:
  /// then the back if it prints, else the front.
  PrintSide? _designSidePicked;

  PrintSide _designSideFor(PrintLayout l) =>
      _designSidePicked ?? (l.back != null ? PrintSide.back : PrintSide.front);

  /// The design the chest default replaced when the layout went to a chest
  /// print alone, restored if the back prints again (M246).
  String? _chestSwappedFrom;

  late String _a = widget.countryCode.toUpperCase();

  /// The countries after [_a] (empty for a one-country tee).
  late List<String> _others = [
    for (final c
        in widget.groupWith ?? [if (widget.pairWith != null) widget.pairWith!])
      c.toUpperCase(),
  ];
  late String? _size = widget.reorder?.sizeToOffer;
  bool _adding = false;

  /// The shirt preview, snapshotted for the cart (M268).
  final _previewKey = GlobalKey();

  /// The shirt as shown, front and back side by side; null if it can't be
  /// taken (not yet laid out).
  ui.Image? _snapshot() {
    try {
      final b = _previewKey.currentContext?.findRenderObject();
      if (b is! RenderRepaintBoundary || !b.hasSize) return null;
      return b.toImageSync(pixelRatio: 2);
    } catch (e) {
      debugPrint('[MERCH] TeePreviewSnapshotFailed $e');
      return null;
    }
  }

  /// Buy again: whether the order's design has been looked for among this
  /// country's designs yet (they load asynchronously), and whether it was
  /// found. Not found = no longer offered; the page shows the default.
  bool _reorderResolved = false;
  bool _reorderMissing = false;

  /// Whether removing the Roavvy mark is NOT sold right now (the store has no
  /// mark-free add-on). A bought-again mark-free layout then prints the mark.
  bool _markFreeUnsold = false;

  /// Buy again: find the order's design once the designs are known, and
  /// open it on the layout it was bought with.
  void _resolveReorder(List<SignatureTee> tees) {
    final r = widget.reorder;
    if (r == null || _reorderResolved || tees.isEmpty) return;
    _reorderResolved = true;
    final tee = r.teeIn(tees, garmentHex: _garment.$1);
    if (tee == null) {
      _reorderMissing = true;
      _packId = null;
      debugPrint(
        '[MERCH] BuyAgainDesignUnavailable pack=${r.packId} '
        'countries=${r.countries.join('+')}',
      );
      return;
    }
    _packId = tee.pack.id;
    _frontPicked = true;
    // Kept by id: it is looked up when shown ([_frontTee]), since a design
    // that needs a trip may only be offered once the trips have loaded.
    final front = r.frontPackId;
    _frontPackId = front == tee.pack.id ? null : front;
    final layout = r.layout;
    if (layout != null) _layouts[tee.pack.id] = layout;
  }

  /// The one-line note under the title when buying again.
  String _reorderNote(TeeReorder r, String name, {required bool markRestored}) {
    final base =
        _reorderMissing
            ? "That design is no longer available, so here's $name's "
                'current one.'
            : r.complete
            ? 'Buying again: same design, shirt and size. Change anything you '
                'like.'
            : "Buying again: we've matched your design. Check the shirt, "
                'size and print layout.';
    return markRestored
        ? "$base The Roavvy mark is back on: removing it isn't available "
            'right now.'
        : base;
  }

  /// The traveller's layout per design, once they change it.
  final Map<String, PrintLayout> _layouts = {};
  bool _guides = false;

  /// M266: whether the page opens on its own default (Service Ribbons on
  /// the left chest, the stamps on the back) — not when buying again, which
  /// opens exactly as ordered.
  bool get _pageDefaults => widget.reorder == null;

  /// [kTeePageLayout], or the nearest the garment can print.
  PrintLayout _defaultLayout() =>
      _kind.placements.allowsLayout(kTeePageLayout)
          ? kTeePageLayout
          : _kind.placements.fallback(kTeePageLayout) ?? kTeePageLayout;

  /// M266: with no design asked for, open on the stamps for the back.
  /// The stamps need a trip, so they may be offered only once the trips
  /// load: keep looking until they are, or the traveller picks a design.
  void _resolveDefault(List<SignatureTee> tees) {
    if (!_pageDefaults || _packId != null) return;
    _packId = backDefaultTee(tees)?.pack.id;
  }

  PrintLayout _layoutFor(SignatureTee tee) {
    final l =
        _layouts[tee.pack.id] ??
        (_pageDefaults ? _defaultLayout() : teeLayout(tee));
    // Never order a mark-free tee where removal isn't sold (M234/M235).
    return _markFreeUnsold && l.chargesMarkFree ? l.withBrandMark(true) : l;
  }

  /// M266: a layout change that also changes a design says so, with Undo —
  /// nothing changes silently.
  void _setLayout(List<SignatureTee> tees, SignatureTee tee, PrintLayout l) {
    final before = (
      layouts: Map<String, PrintLayout>.of(_layouts),
      packId: _packId,
      frontPackId: _frontPackId,
      frontPicked: _frontPicked,
      swappedFrom: _chestSwappedFrom,
    );
    final hadFront = _frontPackId != null;
    final oldId = tee.pack.id;
    _applyLayout(tees, tee, l);
    final newId = _packId ?? oldId;
    String title(String id) =>
        tees.where((t) => t.pack.id == id).firstOrNull?.pack.title ?? id;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    if (_chestSwappedFrom != null && newId != oldId) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          key: const Key('tee-change-note'),
          content: Text(
            '${title(newId)} suits a chest print, so we switched to it.',
          ),
          action: SnackBarAction(
            label: 'Undo',
            onPressed:
                () => setState(() {
                  // Keep the new layout with the design they had.
                  _chestSwappedFrom = null;
                  _frontPicked = true;
                  _packId = oldId;
                  _layouts[oldId] = l;
                }),
          ),
        ),
      );
    } else if (hadFront && _frontPackId == null) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          key: const Key('tee-change-note'),
          content: Text(
            'This prints one side, so the shirt now has one design: '
            '${title(newId)}.',
          ),
          action: SnackBarAction(
            label: 'Undo',
            onPressed:
                () => setState(() {
                  _layouts
                    ..clear()
                    ..addAll(before.layouts);
                  _packId = before.packId;
                  _frontPackId = before.frontPackId;
                  _frontPicked = before.frontPicked;
                  _chestSwappedFrom = before.swappedFrom;
                }),
          ),
        ),
      );
    }
  }

  void _applyLayout(List<SignatureTee> tees, SignatureTee tee, PrintLayout l) =>
      setState(() {
        final front = _frontPackId;
        if (front != null && !_splits(l)) {
          // Down to one face: that face's design becomes THE design, so what
          // still prints is what the traveller chose for it.
          _frontPackId = null;
          if (l.back == null) {
            _packId = front;
            _layouts[front] = l;
          }
        }
        _layouts[tee.pack.id] = l;
        _applyChestDefault(tees, l);
        _guides = true;
      });

  /// M246: a chest print alone shows the chest default design until the
  /// traveller picks one; when the back prints again, the design it
  /// replaced comes back (the front then shows the default by [_frontTee]).
  void _applyChestDefault(List<SignatureTee> tees, PrintLayout l) {
    if (_frontPicked) return;
    final chest = chestDefaultTee(tees);
    if (chest == null) return;
    final current = _packId ?? (tees.isEmpty ? null : tees.first.pack.id);
    if (l.back == null && printsOnChest(l)) {
      if (current == chest.pack.id) return;
      _chestSwappedFrom = current;
      _packId = chest.pack.id;
      _frontPackId = null;
      _layouts[chest.pack.id] = l;
    } else if (l.back != null && current == chest.pack.id) {
      final was = _chestSwappedFrom;
      if (was == null) return;
      _chestSwappedFrom = null;
      _packId = was;
      _layouts[was] = l;
    }
  }

  void _focus(PrintSide side) => setState(() {
    _guides = true;
    _designSidePicked = side;
  });

  String get _cc => _a;

  /// Whether [l] prints both faces, so each can have its own design.
  static bool _splits(PrintLayout l) => l.front != null && l.back != null;

  /// The design printed on the front: [_frontPackId]'s, else [tee] (the
  /// back's, which is also the only design of a one-face tee).
  ///
  /// M246: until the traveller picks a front design, a chest front shows the
  /// chest default (Service Ribbons) when it is offered.
  SignatureTee _frontTee(List<SignatureTee> tees, SignatureTee tee) {
    final layout = _layoutFor(tee);
    if (!_splits(layout)) return tee;
    final id = _frontPackId;
    if (id == null) {
      return !_frontPicked && printsOnChest(layout)
          ? chestDefaultTee(tees) ?? tee
          : tee;
    }
    for (final t in tees) {
      if (t.pack.id == id) return t;
    }
    return tee;
  }

  /// The design row picked [id] for the face being chosen for.
  void _pickDesign(
    List<SignatureTee> tees,
    SignatureTee tee,
    String id,
    GarmentKind kind,
  ) => setState(() {
    final layout = _layoutFor(tee);
    final side = _designSideFor(layout);
    _guides = false;
    _chestSwappedFrom = null;
    // M266: a design for a side that prints nothing turns that side on,
    // at its main spot; the other side keeps its design.
    if (!layout.prints(side)) {
      final zones = kind.placements.zonesOn(side);
      if (zones.isEmpty) return;
      final next = layout.withZone(side, zones.first);
      if (side == PrintSide.front) {
        _frontPicked = true;
        _frontPackId = id == tee.pack.id ? null : id;
        _layouts[tee.pack.id] = next;
      } else {
        // The front's design so far is the page's one design.
        _frontPicked = true;
        _frontPackId = id == tee.pack.id ? null : tee.pack.id;
        _packId = id;
        _layouts[id] = next;
      }
      return;
    }
    if (!_splits(layout)) {
      if (layout.front != null) _frontPicked = true;
      _packId = id;
      _frontPackId = null;
      return;
    }
    if (side == PrintSide.front) {
      _frontPicked = true;
      _frontPackId = id == tee.pack.id ? null : id;
      return;
    }
    // A new back design: the front keeps its design and the layout
    // stays as arranged.
    _frontPackId ??= _frontTee(tees, tee).pack.id;
    if (_frontPackId == id) _frontPackId = null;
    _layouts[id] = layout;
    _packId = id;
  });

  TeeGroup? get _pair => _others.isEmpty ? null : teeGroup(_a, _others);

  /// The selected tee, falling back to the default design.
  SignatureTee? _tee(WidgetRef ref) {
    final pair = _pair;
    if (pair != null) {
      return ref.watch(
            signaturePairTeeProvider((pair: pair, packId: _packId)),
          ) ??
          ref.watch(signaturePairTeeProvider((pair: pair, packId: null)));
    }
    return ref.watch(
          signatureTeeProvider((countryCode: _cc, packId: _packId)),
        ) ??
        ref.watch(signatureTeeProvider((countryCode: _cc, packId: null)));
  }

  /// Every design on offer for this country, or this pair.
  List<SignatureTee> _tees(WidgetRef ref) {
    final pair = _pair;
    return pair == null
        ? ref.watch(signatureTeesProvider(_cc))
        : ref.watch(signaturePairTeesProvider(pair));
  }

  /// Pair and group tees: reverse the order. The design is a different one
  /// (ADR-185: the first sits left), so the view and guides start fresh; the
  /// chosen layout and design are kept.
  void _swap() => setState(() {
    final pair = _pair;
    if (pair == null) return;
    final r = pair.reversed;
    _a = r.a;
    _others = r.rest;
  });

  Future<void> _addToCart() async {
    final tee = _tee(ref);
    final service = ref.read(signatureTeeRenderServiceProvider);
    final size = _size;
    if (tee == null || service == null || size == null || _adding) return;
    setState(() => _adding = true);
    final r = widget.reorder;
    if (r != null) {
      debugPrint(
        '[MERCH] BuyAgainAddToCart pack=${tee.pack.id} '
        'samePack=${tee.pack.id == r.packId} size=$size '
        'colour=${_garment.$2} complete=${r.complete}',
      );
    }
    final prices =
        ref.read(shopifyPricingProvider).whenOrNull(data: (p) => p) ??
        MerchPrices.unknown;
    try {
      final request = buildSignatureTeeCartRequest(
        service: service,
        tee: tee,
        countryCode: _cc,
        garment: _garment,
        trips: ref.read(tripListProvider).valueOrNull ?? const [],
        layout: _layoutFor(tee),
        groupWith: _others,
        frontTee: _frontTee(_tees(ref), tee),
        kind: _kindFor(prices),
      );
      final added = await widget.onAddToCart(
        context,
        request,
        StudioV2PurchaseOptions(
          size: size,
          preview: _snapshot(),
          shipTo: ref.read(shipToCountryProvider),
        ),
      );
      if (added && mounted) {
        setState(() => _adding = false);
        await _offerCart();
      }
    } finally {
      if (mounted && _adding) setState(() => _adding = false);
    }
  }

  /// M265: once the tee is in the cart, ask where to go next rather than
  /// putting the same Add to cart button back. M280: Checkout opens the cart
  /// (which checks out the whole cart); Continue shopping stays here.
  Future<void> _offerCart() async {
    final openCart = widget.onOpenCart;
    if (openCart == null) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final preview = _snapshot();
    try {
      final checkout = await showModalBottomSheet<bool>(
        context: context,
        showDragHandle: true,
        builder: (sheet) => TeeAddedSheet(preview: preview),
      );
      if (checkout == true && mounted) openCart(context);
    } finally {
      preview?.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final pricing = ref.watch(shopifyPricingProvider);
    final prices = pricing.whenOrNull(data: (p) => p) ?? MerchPrices.unknown;
    _markFreeUnsold = pricing.hasValue && !prices.markFreeAvailable;
    _resolveReorder(_tees(ref));
    _resolveDefault(_tees(ref));
    final tee = _tee(ref);
    final tees = _tees(ref);
    final frontTee = tee == null ? null : _frontTee(tees, tee);
    final split = tee != null && _splits(_layoutFor(tee));
    final layout = tee == null ? null : _layoutFor(tee);
    final designSide = layout == null ? null : _designSideFor(layout);
    final loading = ref.watch(signatureCatalogProvider).isLoading;
    final pair = _pair;
    final name = pair == null ? kCountryNames[_cc] ?? _cc : pairTitle(pair);
    final reorder = widget.reorder;
    // M298: the price of exactly this shirt — garment, size, one side or
    // both, and the mark-free add-on — from the server's price table (an
    // older server: its single price, plus the add-on).
    final kind = _kindFor(prices);
    final product = kind.productType;
    final sides = layout == null ? PrintSides.one : printSidesOfLayout(layout);
    final markFree = layout?.chargesMarkFree ?? false;
    final price =
        tee == null
            ? prices.tshirtFromPrice
            : prices.priceFor(
              product,
              size: _size,
              sides: sides,
              markFree: markFree,
            );
    final currency = prices.currency;
    final backDelta = prices.backPrintDelta(product, size: _size);
    final sizeDeltas = prices.sizeDeltas(product, sides: sides);
    final breakdown = prices.breakdownFor(
      product,
      size: _size,
      sides: sides,
      markFree: markFree,
    );
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final service = ref.watch(signatureTeeRenderServiceProvider);
    final shipTo = ref.watch(shipToCountryProvider);
    final quote = ref.watch(shippingQuoteProvider(shipTo)).valueOrNull;
    final shipping = quote?.garment(kind);

    Widget heading(String label, {String? value, Key? key}) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Text.rich(
        key: key,
        TextSpan(
          text: label,
          style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          children: [
            if (value != null)
              TextSpan(
                text: '  $value',
                style: text.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
              ),
          ],
        ),
      ),
    );

    // M266: front and back always on show. The side being designed is the
    // larger one (as big as the old single-side view); tap a shirt to
    // design that side. [even] splits them equally (the zoom view).
    Widget face(PrintSide side, {required bool selected}) {
      final z = layout?.on(side);
      final label = side == PrintSide.front ? 'Front' : 'Back';
      return GestureDetector(
        key: Key('tee-pick-${side.name}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _designSidePicked = side),
        child: Column(
          children: [
            Expanded(
              child: TeeSidesPreview(
                service: service!,
                recipe: teeRecipe(frontTee!, _garment.$1),
                backRecipe: teeRecipe(tee!, _garment.$1),
                layout: _layoutFor(tee),
                view: TeeView.of(side),
                garmentColour: _garment.$1,
                kind: kind,
                longSide: kTeePreviewLongSide,
                showGuides: _guides && selected,
                placeholder: const TeePlaceholder(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 4),
              child: Text(
                z == null ? '$label · blank' : '$label · ${z.zone.label}',
                key: Key('tee-face-caption-${side.name}'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                // M272: ink that reads on the shirt's backdrop (light
                // behind dark shirts), not the theme's text colour.
                style: text.labelMedium?.copyWith(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: (teeBackdropFor(_garment.$1) == TeeBackdrop.light
                          ? const Color(0xFF1D2326)
                          : Colors.white)
                      .withValues(alpha: selected ? 1 : 0.7),
                ),
              ),
            ),
          ],
        ),
      );
    }

    Widget preview({bool even = false}) {
      if (tee == null || service == null) return const TeePlaceholder();
      final faces = kind.placements.faces;
      final key = Key(
        pair == null
            ? 'tee-preview-${tee.pack.id}'
            : 'tee-preview-${tee.pack.id}-${pair.codes.join('-')}',
      );
      if (faces.length < 2) {
        return KeyedSubtree(key: key, child: face(faces.first, selected: true));
      }
      final side = designSide ?? PrintSide.back;
      return TweenAnimationBuilder<double>(
        key: key,
        tween: Tween(
          end:
              even
                  ? 0.5
                  : side == PrintSide.front
                  ? 0.6
                  : 0.4,
        ),
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        builder:
            (context, f, _) => LayoutBuilder(
              builder:
                  (context, box) => Row(
                    children: [
                      SizedBox(
                        width: box.maxWidth * f,
                        child: face(
                          PrintSide.front,
                          selected: !even && side == PrintSide.front,
                        ),
                      ),
                      SizedBox(
                        width: box.maxWidth * (1 - f),
                        child: face(
                          PrintSide.back,
                          selected: !even && side == PrintSide.back,
                        ),
                      ),
                    ],
                  ),
            ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(name),
        actions: [
          if (widget.onOpenCart case final openCart?)
            CartButton(
              key: const Key('tee-cart'),
              onPressed: () => openCart(context),
            ),
        ],
      ),
      // M266: the price and Add to cart are always on screen.
      bottomNavigationBar:
          tee == null
              ? null
              : TeeBuyBar(
                price: price,
                size: _size,
                adding: _adding,
                onAdd: service == null ? null : () => _buy(kind),
                // M270: where it ships and when; M280: the cost is shown at
                // checkout, for the whole cart.
                shipTo: kCountryNames[shipTo] ?? shipTo,
                onShipTo: () => _pickShipTo(shipTo, quote),
                delivery: shipping?.daysLabel,
                problem: _shipProblem(shipTo, quote, kind),
                dutiesMayApply: quote?.dutiesMayApply ?? false,
                sidesLabel:
                    kind.placements.faces.length > 1 ? sides.label : null,
                onWhatsIncluded:
                    breakdown == null
                        ? null
                        : () => showWhatsIncluded(
                          context,
                          breakdown: breakdown,
                          garmentLabel: kind.label,
                        ),
              ),
      body:
          tee == null
              ? Center(
                child:
                    loading
                        ? const CircularProgressIndicator()
                        : Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            reorder != null
                                ? 'This design is no longer available.'
                                : "This tee isn't available yet.",
                            key: const Key('tee-unavailable'),
                            textAlign: TextAlign.center,
                          ),
                        ),
              )
              : SafeArea(
                bottom: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // M266: a bigger shirt that stays in view; one Front /
                    // Back switch sits on it (or swipe).
                    Expanded(
                      flex: 5,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                        child: Column(
                          children: [
                            if (pair != null) ...[
                              _PairHeader(pair: pair, onSwap: _swap),
                              const SizedBox(height: 6),
                            ],
                            Expanded(
                              child: TeeBackdrop(
                                garmentColour: _garment.$1,
                                borderRadius: BorderRadius.circular(16),
                                child: Stack(
                                  children: [
                                    // M266: pinch or double-tap to zoom.
                                    Positioned.fill(
                                      child: TeeZoomable(
                                        child: RepaintBoundary(
                                          key: _previewKey,
                                          child: preview(),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      top: 4,
                                      right: 4,
                                      child: IconButton(
                                        key: const Key('tee-zoom-open'),
                                        tooltip: 'Zoom',
                                        icon: const Icon(Icons.zoom_out_map),
                                        onPressed:
                                            () => showTeeZoom(
                                              context,
                                              backdrop: teeBackdropFor(
                                                _garment.$1,
                                              ),
                                              builder:
                                                  (_) => preview(even: true),
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    // 1. Design, right under the shirt. With both sides
                    // printing, choose which side's design the row picks.
                    if (designSide != null && kind.placements.faces.length > 1)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                        child: TeeDesignSidePicker(
                          side: designSide,
                          frontTitle:
                              layout!.front == null
                                  ? null
                                  : frontTee!.pack.title,
                          backTitle:
                              layout.back == null ? null : tee.pack.title,
                          onChanged:
                              (side) =>
                                  setState(() => _designSidePicked = side),
                        ),
                      ),
                    if (tees.length > 1)
                      SizedBox(
                        height: 112,
                        child: ListView.separated(
                          key: const Key('tee-designs'),
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                          itemCount: tees.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 8),
                          itemBuilder: (context, i) {
                            final t = tees[i];
                            return _DesignChoice(
                              key: Key('tee-design-${t.pack.id}'),
                              countryCode: _cc,
                              groupWith: _others,
                              packId: t.pack.id,
                              title: t.pack.title,
                              garmentColour: _garment.$1,
                              selected:
                                  layout!.prints(designSide!) &&
                                  t.pack.id ==
                                      (designSide == PrintSide.front && split
                                              ? frontTee!
                                              : tee)
                                          .pack
                                          .id,
                              onTap:
                                  () => _pickDesign(tees, tee, t.pack.id, kind),
                            );
                          },
                        ),
                      ),
                    Expanded(
                      flex: 5,
                      child: SingleChildScrollView(
                        key: const Key('tee-controls'),
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              '${teeDesignsTitle(tee, frontTee)} · $name',
                              style: text.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (reorder != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                _reorderNote(
                                  reorder,
                                  name,
                                  markRestored:
                                      _markFreeUnsold &&
                                      (reorder.layout?.chargesMarkFree ??
                                          false),
                                ),
                                key: const Key('tee-reorder-note'),
                                style: text.bodySmall?.copyWith(
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                            // M257: the Tees tab's years date the stamps.
                            if (usesTripDates(tee.pack)) const TeeYearsNote(),
                            // 2. Shirt: type and colour.
                            if (_kindsFor(prices).length > 1) ...[
                              heading('Shirt'),
                              SegmentedButton<GarmentKind>(
                                key: const Key('tee-garment'),
                                showSelectedIcon: false,
                                segments: [
                                  for (final k in _kindsFor(prices))
                                    ButtonSegment(
                                      value: k,
                                      label: Text(
                                        k.label,
                                        key: Key('tee-garment-${k.name}'),
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                ],
                                selected: {kind},
                                onSelectionChanged:
                                    (s) => _setKind(s.first, tees, tee),
                              ),
                            ],
                            heading('Colour', value: _garment.$2),
                            Wrap(
                              spacing: 12,
                              runSpacing: 10,
                              children: [
                                for (final g in _garmentsFor(kind))
                                  _Swatch(
                                    key: Key('tee-colour-${g.$2}'),
                                    hex: g.$1,
                                    name: g.$2,
                                    selected: g == _garment,
                                    onTap: () => setState(() => _garment = g),
                                  ),
                              ],
                            ),
                            // 3. Shirt size.
                            heading('Shirt size'),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final s in kind.sizes)
                                  ChoiceChip(
                                    key: Key('tee-size-$s'),
                                    // M298: "+AU$5.00" on a dearer size.
                                    label:
                                        sizeDeltas[s] == null
                                            ? Text(s)
                                            : Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(s),
                                                const SizedBox(width: 4),
                                                Text(
                                                  MerchPrices.formatDelta(
                                                    sizeDeltas[s]!,
                                                    currency!,
                                                  ),
                                                  key: Key('tee-size-delta-$s'),
                                                  style: text.labelSmall
                                                      ?.copyWith(
                                                        color: cs.primary,
                                                      ),
                                                ),
                                              ],
                                            ),
                                    selected: _size == s,
                                    onSelected:
                                        (_) => setState(() => _size = s),
                                  ),
                              ],
                            ),
                            // 4. Where the chosen side's design prints.
                            heading(
                              designSide == PrintSide.front
                                  ? 'Where the front design prints'
                                  : 'Where the back design prints',
                              key: const Key('tee-where'),
                            ),
                            TeeZonePicker(
                              key: const Key('tee-layout'),
                              side: designSide!,
                              layout: _layoutFor(tee),
                              kind: kind,
                              onChanged: (l) => _setLayout(tees, tee, l),
                              onFocus: _focus,
                              // M298: what a second print adds or saves.
                              addSideDelta:
                                  backDelta == null
                                      ? null
                                      : MerchPrices.formatDelta(
                                        backDelta,
                                        currency!,
                                      ),
                              removeSideDelta:
                                  backDelta == null
                                      ? null
                                      : MerchPrices.formatDelta(
                                        -backDelta,
                                        currency!,
                                      ),
                            ),
                            const SizedBox(height: 12),
                            TeeMarkRow(
                              layout: _layoutFor(tee),
                              // M234: removing the mark is a paid add-on,
                              // offered only where this store sells it.
                              markFreePrice: prices.markFreeSurcharge,
                              markRemovable: prices.markFreeAvailable,
                              onChanged: (l) => _setLayout(tees, tee, l),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
    );
  }

  /// Why this shirt can't be bought for [shipTo]: the flag's country list
  /// (M271), then where the store and Printful can ship (M270).
  String? _shipProblem(String shipTo, ShippingQuote? quote, GarmentKind kind) {
    if (!ref.watch(commerceAccessProvider).canShipTo(shipTo)) {
      return "We don't ship to ${kCountryNames[shipTo] ?? shipTo} yet.";
    }
    return quote?.problem(kind);
  }

  /// M270: change the ship-to country.
  Future<void> _pickShipTo(String current, ShippingQuote? quote) async {
    final access = ref.read(commerceAccessProvider);
    final picked = await showShipToPicker(
      context,
      current: current,
      sold: [
        for (final c in quote?.soldCountries ?? const <String>[])
          if (access.canShipTo(c)) c,
      ],
    );
    if (picked != null && mounted) {
      await ref.read(shipToCountryProvider.notifier).set(picked);
    }
  }

  /// Add to cart: with no size chosen yet, ask for one first.
  Future<void> _buy(GarmentKind kind) async {
    if (_size == null) {
      final s = await showShirtSizePicker(
        context,
        sizes: kind.sizes,
        current: _size,
      );
      if (s == null || !mounted) return;
      setState(() => _size = s);
    }
    await _addToCart();
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    super.key,
    required this.hex,
    required this.name,
    required this.selected,
    required this.onTap,
  });

  final String hex;
  final String name;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final colour = Color(int.parse('FF${hex.substring(1)}', radix: 16));
    return Semantics(
      button: true,
      selected: selected,
      label: name,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: colour,
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? cs.primary : cs.outlineVariant,
              width: selected ? 3 : 1,
            ),
          ),
        ),
      ),
    );
  }
}

/// One design in the product page's design row: a small shirt, outlined when
/// selected.
class _DesignChoice extends StatelessWidget {
  const _DesignChoice({
    super.key,
    required this.countryCode,
    required this.packId,
    required this.title,
    required this.garmentColour,
    required this.selected,
    required this.onTap,
    this.groupWith = const [],
  });

  final String countryCode;
  final List<String> groupWith;
  final String packId;
  final String title;
  final String garmentColour;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: title,
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: 80,
          child: Column(
            children: [
              Expanded(
                child: Container(
                  width: 80,
                  decoration: BoxDecoration(
                    // The same backdrop as the big shirt, so dark shirts
                    // read here too.
                    color: teeBackdropFor(garmentColour),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: selected ? cs.primary : cs.outlineVariant,
                      width: selected ? 2.5 : 1,
                    ),
                  ),
                  padding: const EdgeInsets.all(4),
                  child: SignatureTeeArt(
                    countryCode: countryCode,
                    groupWith: groupWith,
                    packId: packId,
                    garmentColour: garmentColour,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              // M266: the design's name under its picture.
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? cs.primary : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pair tees: "Greece ⇄ Italy" — the two countries in print order, with a
/// swap that reverses them. Group tees (M241): "Greece · Italy · Spain" with
/// a button that reverses the order.
class _PairHeader extends StatelessWidget {
  const _PairHeader({required this.pair, required this.onSwap});

  final TeeGroup pair;
  final VoidCallback onSwap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    Widget country(String cc, String key) => Flexible(
      child: Text(
        kCountryNames[cc] ?? cc,
        key: Key(key),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
    if (pair.length > 2) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              [for (final c in pair.codes) kCountryNames[c] ?? c].join(' · '),
              key: const Key('tee-group-countries'),
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          IconButton(
            key: const Key('tee-pair-swap'),
            tooltip: 'Reverse order',
            visualDensity: VisualDensity.compact,
            color: cs.primary,
            onPressed: onSwap,
            icon: const Icon(Icons.swap_horiz),
          ),
        ],
      );
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        country(pair.a, 'tee-pair-a'),
        IconButton(
          key: const Key('tee-pair-swap'),
          tooltip: 'Swap sides',
          visualDensity: VisualDensity.compact,
          color: cs.primary,
          onPressed: onSwap,
          icon: const Icon(Icons.swap_horiz),
        ),
        country(pair.b, 'tee-pair-b'),
      ],
    );
  }
}

/// M257: on a stamp design's page, the years the Tees tab chose (its
/// stamps are those years' trips), with a way back to all years.
///
/// M260: a passport stamps every trip — "Stamps every trip", or "Stamps
/// every trip in 2019–2022" with the way back.
class TeeYearsNote extends ConsumerWidget {
  const TeeYearsNote({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final years = ref.watch(teeYearsProvider);
    return Padding(
      key: const Key('tee-years-note'),
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          const Icon(Icons.date_range, size: 18),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              years == null
                  ? 'Stamps every trip'
                  : 'Stamps every trip in $years',
              key: const Key('tee-years-note-text'),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          if (years != null)
            TextButton(
              key: const Key('tee-years-all'),
              onPressed: () => ref.read(teeYearsProvider.notifier).state = null,
              child: const Text('All years'),
            ),
        ],
      ),
    );
  }
}

/// M265/M280: shown when a tee has been added to the cart. Pops true for
/// Checkout (open the cart), false for Continue shopping.
class TeeAddedSheet extends ConsumerWidget {
  const TeeAddedSheet({super.key, this.preview});

  /// The shirt as it was on the page; the tick shows without it.
  final ui.Image? preview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    // Live, so the count catches up once the new item reaches the cart.
    final count = ref.watch(merchCartCountProvider);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (preview case final image?)
              SizedBox(
                height: 120,
                child: RawImage(
                  key: const Key('tee-added-preview'),
                  image: image,
                  fit: BoxFit.contain,
                ),
              )
            else
              Icon(Icons.check_circle_rounded, size: 48, color: cs.primary),
            const SizedBox(height: 12),
            Text(
              'Added to your cart',
              textAlign: TextAlign.center,
              style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            if (count > 0) ...[
              const SizedBox(height: 4),
              Text(
                '$count ${count == 1 ? 'item' : 'items'} in your cart',
                key: const Key('tee-added-count'),
                textAlign: TextAlign.center,
                style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
            const SizedBox(height: 6),
            Text(
              'Printful is making the official preview of your shirt. It '
              'appears in your cart in a few seconds.',
              textAlign: TextAlign.center,
              style: text.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
            ),
            if (count >= 2) ...[
              const SizedBox(height: 6),
              Text(
                'Extra items cost less to ship when you check out together.',
                key: const Key('tee-added-together'),
                textAlign: TextAlign.center,
                style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              key: const Key('tee-added-checkout'),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Checkout'),
            ),
            const SizedBox(height: 8),
            TextButton(
              key: const Key('tee-added-continue'),
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Continue shopping'),
            ),
          ],
        ),
      ),
    );
  }
}
