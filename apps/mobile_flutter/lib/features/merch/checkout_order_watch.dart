// M269: after the traveller opens checkout, follow the order until it is
// really submitted — paid in Shopify AND accepted by Printful — and say
// plainly when it isn't.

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

  /// Paid, but sending the order to Printful failed.
  printFailed,

  /// No payment seen within [CheckoutOrderWatch.paymentWait].
  paymentNotSeen,

  /// Paid, but Printful hadn't confirmed within
  /// [CheckoutOrderWatch.printWait]. Usually just slow.
  printUnconfirmed,
}

/// Watches `users/{uid}/cartItems/{itemId}` for the purchase (set by the
/// Shopify order webhook), then `users/{uid}/merch_configs/{configId}` for
/// Printful's order id (`printfulOrderId`) or a print failure
/// (`designStatus: print_file_error`).
class CheckoutOrderWatch {
  CheckoutOrderWatch({
    required this.firestore,
    required this.uid,
    required this.itemId,
    this.configId,
    this.paymentWait = const Duration(minutes: 10),
    this.printWait = const Duration(seconds: 90),
  });

  final FirebaseFirestore firestore;
  final String uid;
  final String itemId;

  /// The order's merch config; null skips the Printful check.
  final String? configId;
  final Duration paymentWait;
  final Duration printWait;

  /// The stages, in order; closes after a final one.
  Stream<CheckoutStage> watch() {
    late final StreamController<CheckoutStage> out;
    StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? item;
    StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? config;
    Timer? timer;
    var stage = CheckoutStage.awaitingPayment;

    Future<void> finish(CheckoutStage s) async {
      if (out.isClosed) return;
      stage = s;
      out.add(s);
      timer?.cancel();
      await item?.cancel();
      await config?.cancel();
      await out.close();
    }

    void printing() {
      if (stage != CheckoutStage.awaitingPayment) return;
      stage = CheckoutStage.sendingToPrint;
      out.add(stage);
      timer?.cancel();
      unawaited(item?.cancel());
      final id = configId;
      if (id == null || id.isEmpty) {
        unawaited(finish(CheckoutStage.submitted));
        return;
      }
      timer = Timer(printWait, () => finish(CheckoutStage.printUnconfirmed));
      config = firestore
          .collection('users')
          .doc(uid)
          .collection('merch_configs')
          .doc(id)
          .snapshots()
          .listen((snap) {
            final d = snap.data();
            if (d == null) return;
            final orderId = d['printfulOrderId'];
            if (orderId != null && '$orderId'.isNotEmpty) {
              finish(CheckoutStage.submitted);
            } else if (d['designStatus'] == 'print_file_error') {
              finish(CheckoutStage.printFailed);
            }
          }, onError: (_) {});
    }

    out = StreamController<CheckoutStage>(
      onListen: () {
        out.add(stage);
        timer = Timer(paymentWait, () => finish(CheckoutStage.paymentNotSeen));
        item = firestore
            .collection('users')
            .doc(uid)
            .collection('cartItems')
            .doc(itemId)
            .snapshots()
            .listen((snap) {
              if (snap.data()?['status'] == 'purchased') printing();
            }, onError: (_) {});
      },
      onCancel: () async {
        timer?.cancel();
        await item?.cancel();
        await config?.cancel();
      },
    );
    return out.stream;
  }
}
