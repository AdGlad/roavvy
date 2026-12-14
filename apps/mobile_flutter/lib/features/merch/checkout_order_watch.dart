// M269: after the traveller opens checkout, follow the order until it is
// really submitted — paid in Shopify AND accepted by Printful — and say
// plainly when it isn't.
//
// M279: one checkout covers the whole cart, so the watch follows the
// checkout session (`users/{uid}/checkoutSessions/{sessionId}`) and then the
// order (`merch_orders/{shopifyOrderId}`), not one cart item.

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

/// Where a checkout has got to.
enum CheckoutStage {
  /// The checkout is open; no payment yet.
  awaitingPayment,

  /// Shopify has the payment; the order is being sent to Printful.
  sendingToPrint,

  /// Printful has the order: fully submitted.
  submitted,

  /// Paid; Printful has some of the items, but some print files failed
  /// ([CheckoutProgress.failedConfigIds]).
  partial,

  /// Paid, but sending the order to Printful failed.
  printFailed,

  /// No payment seen within [CheckoutOrderWatch.paymentWait].
  paymentNotSeen,

  /// Paid, but Printful hadn't confirmed within
  /// [CheckoutOrderWatch.printWait]. Usually just slow.
  printUnconfirmed;

  /// Whether the watch ends here.
  bool get isFinal =>
      this != CheckoutStage.awaitingPayment &&
      this != CheckoutStage.sendingToPrint;
}

/// A stage, plus what the screens say about it.
class CheckoutProgress {
  const CheckoutProgress(
    this.stage, {
    this.shopifyOrderId,
    this.orderName,
    this.failedConfigIds = const [],
  });

  final CheckoutStage stage;
  final String? shopifyOrderId;

  /// The order number the buyer sees, e.g. `#1042`.
  final String? orderName;

  /// The items whose print files failed ([CheckoutStage.partial]).
  final List<String> failedConfigIds;
}

/// Watches `users/{uid}/checkoutSessions/{sessionId}` for the payment
/// (`status: paid`, set by the Shopify order webhook), then for the order
/// going to Printful: the session's `submitted` / `partial` / `failed`, or
/// `merch_orders/{shopifyOrderId}.printfulOrderId`.
class CheckoutOrderWatch {
  CheckoutOrderWatch({
    required this.firestore,
    required this.uid,
    required this.sessionId,
    this.paymentWait = const Duration(minutes: 10),
    this.printWait = const Duration(seconds: 90),
  });

  final FirebaseFirestore firestore;
  final String uid;
  final String sessionId;
  final Duration paymentWait;
  final Duration printWait;

  DocumentReference<Map<String, dynamic>> get sessionRef => firestore
      .collection('users')
      .doc(uid)
      .collection('checkoutSessions')
      .doc(sessionId);

  /// The stages, in order; closes after a final one.
  Stream<CheckoutProgress> watch() {
    late final StreamController<CheckoutProgress> out;
    StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? session;
    StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? order;
    Timer? timer;
    var stage = CheckoutStage.awaitingPayment;
    String? orderId;
    String? orderName;
    var failed = const <String>[];

    CheckoutProgress progress() => CheckoutProgress(
      stage,
      shopifyOrderId: orderId,
      orderName: orderName,
      failedConfigIds: failed,
    );

    Future<void> finish(CheckoutStage s) async {
      if (out.isClosed) return;
      stage = s;
      out.add(progress());
      timer?.cancel();
      await session?.cancel();
      await order?.cancel();
      await out.close();
    }

    void watchOrder(String id) {
      if (order != null) return;
      order = firestore.collection('merch_orders').doc(id).snapshots().listen((
        snap,
      ) {
        final d = snap.data();
        if (d == null || out.isClosed) return;
        final name = d['orderName'];
        if (name is String && name.isNotEmpty) orderName = name;
        final status = d['status'];
        if (status == 'failed') {
          finish(CheckoutStage.printFailed);
        } else if (status == 'partial') {
          // The session carries which items failed; wait for it.
          if (failed.isNotEmpty) finish(CheckoutStage.partial);
        } else if ('${d['printfulOrderId'] ?? ''}'.isNotEmpty) {
          finish(CheckoutStage.submitted);
        }
      }, onError: (_) {});
    }

    void printing() {
      if (stage != CheckoutStage.awaitingPayment) return;
      stage = CheckoutStage.sendingToPrint;
      out.add(progress());
      timer?.cancel();
      timer = Timer(printWait, () => finish(CheckoutStage.printUnconfirmed));
    }

    void onSession(Map<String, dynamic>? d) {
      if (d == null || out.isClosed) return;
      final id = d['shopifyOrderId'];
      if (id != null && '$id'.isNotEmpty) orderId = '$id';
      final f = d['failedConfigIds'];
      if (f is List) failed = [for (final e in f) '$e'];
      final status = d['status'];
      switch (status) {
        case 'paid':
          printing();
        case 'submitted':
          printing();
          finish(CheckoutStage.submitted);
          return;
        case 'partial':
          printing();
          finish(CheckoutStage.partial);
          return;
        case 'failed':
          printing();
          finish(CheckoutStage.printFailed);
          return;
      }
      final oid = orderId;
      if (stage == CheckoutStage.sendingToPrint && oid != null) watchOrder(oid);
    }

    out = StreamController<CheckoutProgress>(
      onListen: () {
        out.add(progress());
        timer = Timer(paymentWait, () => finish(CheckoutStage.paymentNotSeen));
        session = sessionRef.snapshots().listen(
          (snap) => onSession(snap.data()),
          onError: (_) {},
        );
      },
      onCancel: () async {
        timer?.cancel();
        await session?.cancel();
        await order?.cancel();
      },
    );
    return out.stream;
  }
}
