import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../studio_v2_commerce/signature_tees/tee_reorder.dart';

// ── One item: a merch config ───────────────────────────────────────────────────

/// One item of a merch order: a `users/{uid}/merch_configs` doc (ADR-075).
///
/// Only app-layer fields — not shared across packages. M281 groups these into
/// a [MerchOrderGroup], one per Shopify order.
class MerchOrderSummary {
  const MerchOrderSummary({
    required this.configId,
    required this.productName,
    required this.countryCount,
    required this.createdAt,
    required this.status,
    this.selectedCountryCodes = const [],
    this.thumbnailUrl,
    this.reorder,
    this.fulfilmentStatus,
    this.carrier,
    this.trackingNumber,
    this.trackingUrl,
    this.quantity = 1,
    this.shopifyOrderId,
    this.order,
  });

  /// M273: where the parcel is, written by the server from Printful's events:
  /// in_production, shipped, delivered, returned, failed, on_hold, canceled.
  /// Null until Printful reports anything.
  final String? fulfilmentStatus;

  /// M273: the shipment's carrier and tracking, once shipped.
  final String? carrier;
  final String? trackingNumber;
  final String? trackingUrl;

  /// M273: Printful reported a problem the traveller can't fix themselves.
  bool get hasProblem => _problemStates.contains(fulfilmentStatus);

  /// "Buy again" (M235): the Signature tee this order was, ready to reopen.
  /// Null for an order that isn't one (legacy V1 merch).
  final TeeReorder? reorder;

  final String configId;
  final String productName;
  final int countryCount;
  final DateTime createdAt;

  /// Raw status string from Firestore (e.g. 'cart_created', 'ordered').
  final String status;

  /// Country codes from the original order — used for "Design again" (M120).
  final List<String> selectedCountryCodes;

  /// Front mockup URL — shown as thumbnail in the collection card (M141).
  final String? thumbnailUrl;

  /// M281: how many of this design were bought.
  final int quantity;

  /// The Shopify order this config was paid in; null until paid.
  final String? shopifyOrderId;

  /// M281: the `merch_orders` doc this item belongs to; null for a legacy
  /// order, which is shown as a single-item order.
  final MerchOrderHeader? order;

  /// The garment ("T-shirt", "Tank"), its colour and size, when recorded.
  String? get garment => reorder?.kind.label;
  String? get colour => reorder?.garmentName ?? reorder?.storeColour;
  String? get size => reorder?.size;

  /// [cartItem] is the order's cart item (`cartItems/{id}`), when it still
  /// exists: older orders keep their Signature tee details only there.
  factory MerchOrderSummary.fromDoc(
    String id,
    Map<String, dynamic> data, {
    Map<String, dynamic>? cartItem,
    MerchOrderHeader? order,
  }) {
    final reorder = TeeReorder.fromSaved(config: data, cartItem: cartItem);
    // Use stored design title if available; fall back to product type name.
    final variantId = data['variantId'] as String? ?? '';
    final productName =
        reorder?.title ??
        data['title'] as String? ??
        data['designTitle'] as String? ??
        (variantId.contains('Poster') ? 'Travel Poster' : 'Travel T-shirt');

    final codesRaw = data['selectedCountryCodes'];
    final codes = codesRaw is List ? codesRaw.cast<String>() : <String>[];

    final orderQuantity = order?.quantityOf(id);
    final ownQuantity = data['quantity'];

    return MerchOrderSummary(
      configId: id,
      productName: productName,
      countryCount: codes.length,
      createdAt: _date(data['createdAt']) ?? DateTime(2025),
      status: data['status'] as String? ?? 'pending',
      selectedCountryCodes: codes,
      thumbnailUrl: data['frontMockupUrl'] as String?,
      reorder: reorder,
      fulfilmentStatus: data['fulfilmentStatus'] as String?,
      carrier: data['carrier'] as String?,
      trackingNumber: data['trackingNumber'] as String?,
      trackingUrl: data['trackingUrl'] as String?,
      quantity: orderQuantity ?? (ownQuantity is int ? ownQuantity : 1),
      shopifyOrderId: data['shopifyOrderId']?.toString(),
      order: order,
    );
  }
}

const _problemStates = {'failed', 'on_hold', 'canceled', 'returned'};

DateTime? _date(Object? v) => switch (v) {
  Timestamp t => t.toDate(),
  DateTime d => d,
  _ => null,
};

String? _str(Object? v) => v is String && v.isNotEmpty ? v : null;

// ── The order: a merch_orders doc ──────────────────────────────────────────────

/// One parcel of an order (M276): a split shipment has two.
@immutable
class MerchShipment {
  const MerchShipment({
    this.carrier,
    this.trackingNumber,
    this.trackingUrl,
    this.configIds = const [],
    this.shippedAt,
  });

  final String? carrier;
  final String? trackingNumber;
  final String? trackingUrl;

  /// The items in this parcel.
  final List<String> configIds;
  final DateTime? shippedAt;

  /// "carrier · number", or null without a tracking number.
  String? get trackingLabel =>
      trackingNumber == null
          ? null
          : [if (carrier != null) carrier!, trackingNumber!].join(' · ');

  static MerchShipment? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final ids = raw['configIds'];
    return MerchShipment(
      carrier: _str(raw['carrier']),
      trackingNumber: _str(raw['trackingNumber']),
      trackingUrl: _str(raw['trackingUrl']),
      configIds: ids is List ? ids.whereType<String>().toList() : const [],
      shippedAt: _date(raw['shippedAt']),
    );
  }
}

/// The order total Shopify charged (M275), when stored.
@immutable
class MerchMoney {
  const MerchMoney(this.amount, this.currencyCode);

  final String amount;
  final String currencyCode;

  /// "AUD 25.58".
  String get label {
    final n = double.tryParse(amount);
    return '$currencyCode ${n == null ? amount : n.toStringAsFixed(2)}';
  }

  static MerchMoney? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final amount = raw['amount'];
    final code = _str(raw['currencyCode']);
    if (amount == null || code == null) return null;
    return MerchMoney(amount.toString(), code);
  }
}

/// A `merch_orders/{shopifyOrderId}` doc (M274–M282 contract).
@immutable
class MerchOrderHeader {
  const MerchOrderHeader({
    required this.shopifyOrderId,
    required this.createdAt,
    this.orderName,
    this.items = const [],
    this.configIds = const [],
    this.status = 'ordered',
    this.fulfilmentStatus,
    this.shipments = const [],
    this.totalPrice,
  });

  final String shopifyOrderId;

  /// Shopify's order name, e.g. "#1023".
  final String? orderName;

  /// (configId, quantity) per design, in order.
  final List<(String, int)> items;
  final List<String> configIds;

  /// ordered | submitted | partial | failed.
  final String status;

  /// The M273 values plus `partly_shipped`.
  final String? fulfilmentStatus;
  final List<MerchShipment> shipments;
  final MerchMoney? totalPrice;
  final DateTime createdAt;

  /// Every config id in the order, from [items] then [configIds].
  List<String> get allConfigIds =>
      {for (final i in items) i.$1, ...configIds}.toList(growable: false);

  int? quantityOf(String configId) {
    for (final i in items) {
      if (i.$1 == configId) return i.$2;
    }
    return null;
  }

  factory MerchOrderHeader.fromDoc(String id, Map<String, dynamic> data) {
    final rawItems = data['items'];
    final items = <(String, int)>[
      if (rawItems is List)
        for (final i in rawItems)
          if (i is Map && i['configId'] is String)
            (
              i['configId'] as String,
              i['quantity'] is int ? i['quantity'] as int : 1,
            ),
    ];
    final ids = data['configIds'];
    final shipments = data['shipments'];
    return MerchOrderHeader(
      shopifyOrderId: data['shopifyOrderId']?.toString() ?? id,
      orderName: _str(data['orderName']),
      items: items,
      configIds: ids is List ? ids.whereType<String>().toList() : const [],
      status: _str(data['status']) ?? 'ordered',
      fulfilmentStatus: _str(data['fulfilmentStatus']),
      shipments:
          shipments is List
              ? shipments
                  .map(MerchShipment.fromMap)
                  .whereType<MerchShipment>()
                  .toList()
              : const [],
      totalPrice: MerchMoney.fromMap(data['totalPrice']),
      createdAt: _date(data['createdAt']) ?? DateTime(2025),
    );
  }
}

// ── The card: one order and its items ─────────────────────────────────────────

/// One card in My orders (M281): a Shopify order and its items. A legacy
/// order (no `merch_orders` doc) is a single item with no [header].
@immutable
class MerchOrderGroup {
  const MerchOrderGroup({required this.items, this.header})
    : assert(items.length > 0);

  final List<MerchOrderSummary> items;
  final MerchOrderHeader? header;

  MerchOrderSummary get first => items.first;

  String get id => header?.shopifyOrderId ?? first.configId;
  String? get orderName => header?.orderName;
  DateTime get createdAt => header?.createdAt ?? first.createdAt;
  MerchMoney? get totalPrice => header?.totalPrice;

  /// Total garments, counting quantities.
  int get itemCount => items.fold(0, (n, i) => n + i.quantity);

  /// The order's status: the order doc's, or the single legacy item's.
  String get status => header?.status ?? first.status;
  String? get fulfilmentStatus =>
      header == null ? first.fulfilmentStatus : header!.fulfilmentStatus;

  bool get hasProblem =>
      _problemStates.contains(fulfilmentStatus) ||
      (header != null && const {'partial', 'failed'}.contains(status));

  /// The parcels: the order's, or a legacy item's single shipment once
  /// shipped (M273).
  List<MerchShipment> get shipments {
    final h = header;
    if (h != null) return h.shipments;
    final f = first;
    if (f.trackingNumber == null && f.trackingUrl == null) return const [];
    if (!const {'shipped', 'delivered'}.contains(f.fulfilmentStatus)) {
      return const [];
    }
    return [
      MerchShipment(
        carrier: f.carrier,
        trackingNumber: f.trackingNumber,
        trackingUrl: f.trackingUrl,
        configIds: [f.configId],
      ),
    ];
  }

  /// One item's own status, as a fulfilment value: in a parcel → shipped
  /// (or delivered); otherwise the item's or the order's.
  String? itemFulfilment(MerchOrderSummary item) {
    final h = header;
    if (h == null) return item.fulfilmentStatus;
    final shipped = h.shipments.any((s) => s.configIds.contains(item.configId));
    if (shipped) {
      return item.fulfilmentStatus == 'delivered' ||
              h.fulfilmentStatus == 'delivered'
          ? 'delivered'
          : 'shipped';
    }
    if (h.fulfilmentStatus == 'partly_shipped' ||
        h.fulfilmentStatus == 'shipped') {
      // Not in a parcel yet: still being made.
      return 'in_production';
    }
    return h.fulfilmentStatus ?? item.fulfilmentStatus;
  }
}

/// Groups [items] into one card per order, newest first. Items with a
/// [MerchOrderSummary.order] share a card; any other item is its own
/// (legacy) single-item order. Items keep the order's item order.
List<MerchOrderGroup> groupMerchOrders(List<MerchOrderSummary> items) {
  final byOrder = <String, List<MerchOrderSummary>>{};
  final headers = <String, MerchOrderHeader?>{};
  for (final item in items) {
    final h = item.order;
    final key = h != null ? 'o:${h.shopifyOrderId}' : 'c:${item.configId}';
    (byOrder[key] ??= []).add(item);
    headers[key] ??= h;
  }
  final groups = <MerchOrderGroup>[
    for (final e in byOrder.entries)
      MerchOrderGroup(
        header: headers[e.key],
        items: _inOrder(e.value, headers[e.key]),
      ),
  ];
  groups.sort((a, b) => b.createdAt.compareTo(a.createdAt));
  return groups;
}

List<MerchOrderSummary> _inOrder(
  List<MerchOrderSummary> items,
  MerchOrderHeader? h,
) {
  if (h == null) return items;
  final rank = {for (final (i, id) in h.allConfigIds.indexed) id: i};
  return [...items]..sort(
    (a, b) =>
        (rank[a.configId] ?? 1 << 20).compareTo(rank[b.configId] ?? 1 << 20),
  );
}

// ── Data source ────────────────────────────────────────────────────────────────

/// Where My orders reads from — injectable so tests can use a fake.
abstract interface class MerchOrdersSource {
  /// The paid items of [uid]'s recent orders, each with its order (if any).
  Future<List<MerchOrderSummary>> loadItems(String uid);
}

/// Reads `merch_orders` (uid == me, newest first) and each order's configs
/// (at most 10), plus legacy configs that were paid (a `shopifyOrderId`) but
/// have no `merch_orders` doc. Unpaid configs are never listed.
class FirestoreMerchOrdersSource implements MerchOrdersSource {
  FirestoreMerchOrdersSource(this.db);

  final FirebaseFirestore db;

  static const int orderLimit = 20;
  static const int legacyScanLimit = 40;
  static const int maxItemsPerOrder = 10;

  @override
  Future<List<MerchOrderSummary>> loadItems(String uid) async {
    final userDoc = db.collection('users').doc(uid);
    final configs = userDoc.collection('merch_configs');

    // M235: an order's cart item shares its id. Orders from before M235 keep
    // their Signature tee details (design, shirt, size) only there, so Buy
    // again reads them from it. Best-effort.
    final cartItems = <String, Map<String, dynamic>>{};
    try {
      final cart = await userDoc.collection('cartItems').limit(100).get();
      for (final d in cart.docs) {
        cartItems[d.id] = d.data();
      }
    } catch (e) {
      debugPrint('[MERCH] orders: cart items unavailable: $e');
    }

    // Orders (M275). Best-effort, so legacy history still shows if the
    // query fails (e.g. the index is still building).
    var headers = <MerchOrderHeader>[];
    try {
      final snap =
          await db
              .collection('merch_orders')
              .where('uid', isEqualTo: uid)
              .orderBy('createdAt', descending: true)
              .limit(orderLimit)
              .get();
      headers = [
        for (final d in snap.docs) MerchOrderHeader.fromDoc(d.id, d.data()),
      ];
    } catch (e) {
      debugPrint('[MERCH] orders: merch_orders unavailable: $e');
    }

    final items = <MerchOrderSummary>[];
    final grouped = <String>{};
    await Future.wait(
      headers.map((h) async {
        final ids = h.allConfigIds.take(maxItemsPerOrder).toList();
        grouped.addAll(ids);
        final docs = await Future.wait(ids.map((id) => configs.doc(id).get()));
        for (final d in docs) {
          final data = d.data();
          if (data == null) continue;
          items.add(
            MerchOrderSummary.fromDoc(
              d.id,
              data,
              cartItem: cartItems[d.id],
              order: h,
            ),
          );
        }
      }),
    );

    // Legacy single orders: paid configs with no merch_orders doc.
    final orderIds = {for (final h in headers) h.shopifyOrderId};
    final recent =
        await configs
            .orderBy('createdAt', descending: true)
            .limit(legacyScanLimit)
            .get();
    for (final d in recent.docs) {
      if (grouped.contains(d.id)) continue;
      final data = d.data();
      final shopifyOrderId = data['shopifyOrderId']?.toString();
      if (shopifyOrderId == null || shopifyOrderId.isEmpty) continue;
      // Part of an order we didn't load (older than the newest 20).
      if (_str(data['orderGroupId']) != null) continue;
      if (orderIds.contains(shopifyOrderId)) continue;
      items.add(
        MerchOrderSummary.fromDoc(d.id, data, cartItem: cartItems[d.id]),
      );
    }
    return items;
  }
}
