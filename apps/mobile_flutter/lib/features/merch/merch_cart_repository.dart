import 'package:cloud_firestore/cloud_firestore.dart';

import 'merch_cart_item.dart';

/// Reads and writes [MerchCartItem] records in Firestore.
///
/// Collection path: `users/{uid}/cartItems`.
///
/// All writes use `updatedAt = now()`. Callers are responsible for supplying
/// the correct [uid]; this repository performs no auth checks.
class MerchCartRepository {
  MerchCartRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _col(String uid) =>
      _firestore.collection('users').doc(uid).collection('cartItems');

  // ── Create ──────────────────────────────────────────────────────────────────

  /// Writes a new cart item and returns its Firestore document ID.
  Future<String> create(String uid, MerchCartItem item) async {
    final ref = _col(uid).doc(item.id);
    await ref.set(item.toMap());
    return item.id;
  }

  // ── Update ──────────────────────────────────────────────────────────────────

  /// Merges [fields] into an existing cart item.
  Future<void> update(
    String uid,
    String itemId,
    Map<String, dynamic> fields,
  ) async {
    await _col(uid).doc(itemId).update({
      ...fields,
      'updatedAt': Timestamp.fromDate(DateTime.now().toUtc()),
    });
  }

  /// Convenience: mark item as [MerchCartItemStatus.mockupReady].
  Future<void> markMockupReady(
    String uid,
    String itemId, {
    required String checkoutUrl,
    required String? frontMockupUrl,
    required String? backMockupUrl,
    required String? merchConfigId,
  }) => update(uid, itemId, {
    'status': MerchCartItemStatus.mockupReady.value,
    'checkoutUrl': checkoutUrl,
    if (frontMockupUrl != null) 'frontMockupUrl': frontMockupUrl,
    if (backMockupUrl != null) 'backMockupUrl': backMockupUrl,
    if (merchConfigId != null) 'merchConfigId': merchConfigId,
  });

  /// Convenience: update mockup URLs once Printful finishes asynchronously.
  Future<void> updateMockupUrls(
    String uid,
    String itemId, {
    required String? frontMockupUrl,
    required String? backMockupUrl,
  }) => update(uid, itemId, {
    if (frontMockupUrl != null) 'frontMockupUrl': frontMockupUrl,
    if (backMockupUrl != null) 'backMockupUrl': backMockupUrl,
  });

  /// Convenience: mark item as [MerchCartItemStatus.failed].
  Future<void> markFailed(String uid, String itemId, {String? reason}) =>
      update(uid, itemId, {
        'status': MerchCartItemStatus.failed.value,
        if (reason != null) 'failureReason': reason,
      });

  /// Convenience: mark item as [MerchCartItemStatus.checkoutStarted].
  Future<void> markCheckoutStarted(String uid, String itemId) => update(
    uid,
    itemId,
    {'status': MerchCartItemStatus.checkoutStarted.value},
  );

  /// Convenience: revert an abandoned checkout back to
  /// [MerchCartItemStatus.mockupReady] so the item is not stuck at
  /// [MerchCartItemStatus.checkoutStarted] forever (M194). Called when the user
  /// returns to the cart / checkout without a confirmed purchase.
  Future<void> markCheckoutAbandoned(String uid, String itemId) =>
      update(uid, itemId, {'status': MerchCartItemStatus.mockupReady.value});

  /// Sets how many of [itemId] the buyer wants (M278), clamped to
  /// 1–[kMaxCartQuantity]. Only the cart item changes; the server reads it at
  /// checkout.
  Future<void> setQuantity(String uid, String itemId, int quantity) =>
      update(uid, itemId, {'quantity': quantity.clamp(1, kMaxCartQuantity)});

  /// Marks every one of [itemIds] [MerchCartItemStatus.checkoutStarted] (M279).
  Future<void> markAllCheckoutStarted(String uid, Iterable<String> itemIds) =>
      _setStatusAll(uid, itemIds, MerchCartItemStatus.checkoutStarted);

  /// Puts every one of [itemIds] back to ready after an abandoned whole-cart
  /// checkout (M279). An item the order webhook already marked purchased is
  /// left alone.
  Future<void> markAllCheckoutAbandoned(String uid, Iterable<String> itemIds) =>
      _setStatusAll(
        uid,
        itemIds,
        MerchCartItemStatus.mockupReady,
        onlyFrom: MerchCartItemStatus.checkoutStarted,
      );

  Future<void> _setStatusAll(
    String uid,
    Iterable<String> itemIds,
    MerchCartItemStatus status, {
    MerchCartItemStatus? onlyFrom,
  }) async {
    final now = Timestamp.fromDate(DateTime.now().toUtc());
    for (final id in itemIds) {
      final ref = _col(uid).doc(id);
      if (onlyFrom != null) {
        final snap = await ref.get();
        if (snap.data()?['status'] != onlyFrom.value) continue;
      }
      await ref.update({'status': status.value, 'updatedAt': now});
    }
  }

  // ── Read ────────────────────────────────────────────────────────────────────

  /// Returns all active cart items ordered newest-first.
  /// Fetches all cart items client-side and excludes purchased ones to avoid
  /// the composite index required by whereNotIn + orderBy (ADR-167).
  Future<List<MerchCartItem>> loadActive(String uid) async {
    final snap =
        await _col(uid).orderBy('updatedAt', descending: true).limit(50).get();
    return snap.docs
        .map((d) => MerchCartItem.fromDoc(d.id, d.data()))
        .where((item) => item.status != MerchCartItemStatus.purchased)
        .toList();
  }

  /// Real-time stream of active cart items ordered newest-first.
  /// Automatically excludes purchased items client-side.
  Stream<List<MerchCartItem>> watchActive(String uid) {
    return _col(uid)
        .orderBy('updatedAt', descending: true)
        .limit(50)
        .snapshots()
        .map(
          (snap) =>
              snap.docs
                  .map((d) => MerchCartItem.fromDoc(d.id, d.data()))
                  .where((item) => item.status != MerchCartItemStatus.purchased)
                  .toList(),
        );
  }

  // ── Delete ──────────────────────────────────────────────────────────────────

  Future<void> delete(String uid, String itemId) async {
    await _col(uid).doc(itemId).delete();
  }

  /// Deletes [itemId] and returns the whole document as it was (M278), so
  /// [restore] can put it back exactly — the Studio metadata and reorder
  /// fields included. Null when it was already gone.
  Future<Map<String, dynamic>?> remove(String uid, String itemId) async {
    final ref = _col(uid).doc(itemId);
    final data = (await ref.get()).data();
    await ref.delete();
    return data;
  }

  /// Undo for [remove]: writes [data] back under the same id.
  Future<void> restore(
    String uid,
    String itemId,
    Map<String, dynamic> data,
  ) async {
    await _col(uid).doc(itemId).set(data);
  }

  /// How many designs are in the cart now (M278's limit): everything not yet
  /// purchased and not failed.
  Future<int> countOpen(String uid) async {
    final items = await loadActive(uid);
    return items.where((i) => i.status != MerchCartItemStatus.failed).length;
  }
}
