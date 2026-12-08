import 'package:design_studio/design_studio.dart' show GarmentKind, PrintLayout;

import '../../merch/merch_variant_lookup.dart' show tshirtGids;
import '../studio_v2_cart_adapter.dart';
import 'signature_tees.dart';

/// "Buy again" (M235): everything needed to reopen a Signature tee exactly as
/// it was bought — the design, the countries, where it printed, the Roavvy
/// mark choice, the shirt and the size — so the traveller can change anything
/// and buy it again through the normal add-to-cart flow.
///
/// Saved as `teeDesign` on the cart item and on the order (`merch_configs`)
/// at add-to-cart time. Orders from before M235 carry none of it; for those
/// [TeeReorder.fromSaved] rebuilds what it can from the older fields and
/// marks the result [complete] = false.
class TeeReorder {
  const TeeReorder({
    required this.countries,
    this.packId,
    this.frontPackId,
    this.layout,
    this.garmentHex,
    this.garmentName,
    this.storeColour,
    this.size,
    this.kind = GarmentKind.tee,
    this.quantity = 1,
    this.title,
    this.recipeIds = const [],
    this.complete = true,
  }) : assert(countries.length >= 1);

  /// The field the design is saved under, on the cart item and the order.
  static const String field = 'teeDesign';
  static const int version = 1;

  /// The most countries a saved tee may name: the most any design shows
  /// (`SignatureList.maxLength`). The server keeps the same limit.
  static const int maxCountries = 60;

  /// One country, or a pair or group (M241) in print order (the first
  /// prints on the left). At most [maxCountries].
  final List<String> countries;

  /// The Signature pack (design); null when an older order didn't record it
  /// and nothing else identified it.
  final String? packId;

  /// A different design on the front (front + back tees only); null when
  /// both faces print [packId].
  final String? frontPackId;

  /// Where it printed, including the Roavvy mark choice (M234); null when
  /// unknown — the tee page then opens on the pack's own layout.
  final PrintLayout? layout;

  /// The shirt, as the Studio names it (`#0E0E0E`, `Black`).
  final String? garmentHex;
  final String? garmentName;

  /// The shirt as the store names it (`Black`, `Blue`, `Grey`) — what older
  /// orders recorded.
  final String? storeColour;
  final String? size;

  /// The garment bought (M252): a tank order buys a tank again.
  final GarmentKind kind;
  final int quantity;
  final String? title;

  /// The printed faces' recipe ids — how an older order's design is found.
  final List<String> recipeIds;

  /// Whether every detail came from a saved [field]. False for an order from
  /// before M235, rebuilt from what it did record.
  final bool complete;

  String get countryCode => countries.first;
  String? get pairWith => countries.length == 2 ? countries[1] : null;

  /// The countries after the first (a pair's or group's), M241.
  List<String> get groupWith => countries.sublist(1);

  /// The design reference a tee page hands the cart (on
  /// `GarmentCartRequest.designRef`); the cart adds the shirt, size and
  /// layout it actually orders ([forOrder]).
  static Map<String, Object?> designRef({
    required String packId,
    required String countryCode,
    String? pairWith,
    List<String>? groupWith,
    String? frontPackId,
  }) => {
    'packId': packId,
    if (frontPackId != null && frontPackId != packId)
      'frontPackId': frontPackId,
    'countries': [
      countryCode.toUpperCase(),
      for (final o in groupWith ?? [if (pairWith != null) pairWith])
        o.toUpperCase(),
    ],
  };

  /// The full saved form: [designRef] plus what was ordered.
  static Map<String, Object?> forOrder(
    Map<String, Object?> designRef, {
    required PrintLayout? layout,
    required String? garmentHex,
    required String garmentName,
    required String size,
    required int quantity,
    String? title,
  }) => {
    'v': version,
    ...designRef,
    if (layout != null) 'layout': layout.toJson(),
    if (garmentHex != null) 'garmentHex': garmentHex,
    'garmentName': garmentName,
    'size': size,
    'quantity': quantity,
    if (title != null) 'title': title,
  };

  /// Reads [forOrder]'s map; null when it isn't one.
  static TeeReorder? fromJson(Object? json) {
    if (json is! Map) return null;
    final countries = _countries(json['countries']);
    if (countries == null) return null;
    final packId = json['packId'];
    final quantity = json['quantity'];
    return TeeReorder(
      countries: countries,
      packId: packId is String && packId.isNotEmpty ? packId : null,
      frontPackId: _string(json['frontPackId']),
      layout:
          json['layout'] is Map ? PrintLayout.fromJson(json['layout']) : null,
      garmentHex: _string(json['garmentHex']),
      garmentName: _string(json['garmentName']),
      size: _string(json['size']),
      quantity: quantity is int && quantity > 0 ? quantity : 1,
      title: _string(json['title']),
    );
  }

  /// Rebuilds an order for Buy again from what was saved: the order
  /// ([config], a `merch_configs` document) and its cart item ([cartItem],
  /// the `cartItems` document with the same id), either of which may be
  /// missing.
  ///
  /// A saved [field] wins. Without one, an order is a Signature tee only when
  /// its cart item carries the Studio V2 design metadata (`studioV2`); the
  /// countries, shirt, size, title and printed recipe ids are then taken
  /// from the older fields and the result is not [complete]. Anything else —
  /// a legacy V1 order — is null.
  static TeeReorder? fromSaved({
    Map<String, dynamic>? config,
    Map<String, dynamic>? cartItem,
  }) {
    final saved = fromJson(config?[field]) ?? fromJson(cartItem?[field]);
    if (saved != null) return saved;

    final studio = cartItem?['studioV2'];
    if (studio is! Map) return null;
    final countries =
        _countries(cartItem?['selectedCountryCodes']) ??
        _countries(config?['selectedCountryCodes']);
    if (countries == null) return null;

    final recipeIds = <String>[
      if (studio['faces'] case final List faces)
        for (final f in faces)
          if (f is Map && f['recipeId'] is String) f['recipeId'] as String,
    ];
    var colour = _string(cartItem?['colour']);
    var size = _string(cartItem?['size']);
    final variantId =
        _string(cartItem?['variantId']) ?? _string(config?['variantId']);
    final productType = _string(cartItem?['productType']);
    final kind =
        productType == GarmentKind.tank.productType ||
                (variantId?.startsWith(_tankPrefix) ?? false)
            ? GarmentKind.tank
            : productType == GarmentKind.rib.productType ||
                (variantId?.startsWith(_ribPrefix) ?? false)
            ? GarmentKind.rib
            : GarmentKind.tee;
    if (colour == null || size == null) {
      final fromVariant = variantOptions(variantId);
      colour ??= fromVariant?.$1;
      size ??= fromVariant?.$2;
    }
    final quantity = config?['quantity'];
    return TeeReorder(
      countries: countries,
      storeColour: colour,
      size: size,
      kind: kind,
      quantity: quantity is int && quantity > 0 ? quantity : 1,
      title: _string(cartItem?['title']) ?? _string(studio['title']),
      recipeIds: recipeIds,
      complete: false,
    );
  }

  /// The store colour and size of a tee variant id; null when it isn't one.
  static (String, String)? variantOptions(String? variantId) {
    if (variantId == null) return null;
    // M252/M253: a tank's id is `roavvy:<tank|rib>:<Colour>:<Size>`.
    for (final prefix in const [_tankPrefix, _ribPrefix]) {
      if (variantId.startsWith(prefix)) {
        final parts = variantId.substring(prefix.length).split(':');
        return parts.length == 2 ? (parts[0], parts[1]) : null;
      }
    }
    for (final e in tshirtGids.entries) {
      if (e.value == variantId) return e.key;
    }
    return null;
  }

  /// The shirt to open on: by Studio name, then by hex, then the first
  /// orderable shirt the store's colour name maps to. Null: the page default.
  (String, String)? garmentIn(List<(String, String)> garments) {
    for (final g in garments) {
      if (garmentName != null && g.$2 == garmentName) return g;
    }
    for (final g in garments) {
      if (garmentHex != null &&
          g.$1.toUpperCase() == garmentHex!.toUpperCase()) {
        return g;
      }
    }
    final store = storeColour;
    if (store != null) {
      for (final g in garments) {
        if (StudioV2CartAdapter.v1ColourName(g.$2) == store) return g;
      }
    }
    return null;
  }

  /// The size to open on, if the store still sells it.
  String? get sizeToOffer => kind.sizes.contains(size) ? size : null;

  static const _tankPrefix = 'roavvy:tank:';
  static const _ribPrefix = 'roavvy:rib:';

  /// The design among [tees] (the country's or the pair's): by pack id, else
  /// by a printed recipe id (the recipe as approved, or as printed on the
  /// shirt when its ink follows the shirt), else by the pack title at the end
  /// of the order's title ("Iceland · Torn Flag"). Null when none matches —
  /// the design is no longer offered.
  SignatureTee? teeIn(List<SignatureTee> tees, {String? garmentHex}) {
    if (packId != null) {
      for (final t in tees) {
        if (t.pack.id == packId) return t;
      }
      return null;
    }
    if (recipeIds.isNotEmpty) {
      final hex = garmentHex ?? this.garmentHex;
      for (final t in tees) {
        final printed = hex == null ? null : teeRecipe(t, hex).recipeId;
        if (recipeIds.contains(t.recipe.recipeId) ||
            (printed != null && recipeIds.contains(printed))) {
          return t;
        }
      }
    }
    final t = title;
    if (t != null && t.contains(' · ')) {
      final packTitle = t.substring(t.lastIndexOf(' · ') + 3).trim();
      for (final tee in tees) {
        if (tee.pack.title == packTitle) return tee;
      }
    }
    return null;
  }

  static String? _string(Object? v) => v is String && v.isNotEmpty ? v : null;

  static List<String>? _countries(Object? v) {
    if (v is! List) return null;
    final out = [
      for (final c in v)
        if (c is String && c.trim().length == 2) c.trim().toUpperCase(),
    ];
    return out.isNotEmpty && out.length <= maxCountries ? out : null;
  }
}
