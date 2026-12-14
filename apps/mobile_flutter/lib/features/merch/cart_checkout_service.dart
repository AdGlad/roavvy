// M279: check out the whole cart in one Shopify checkout, through the
// `createCartCheckout` callable (M274 contract).

import 'package:cloud_functions/cloud_functions.dart';

import 'merch_cart_item.dart';

/// Calls `createCartCheckout`. Injected so tests run without Firebase.
typedef CreateCartCheckout =
    Future<Map<String, dynamic>> Function(Map<String, dynamic> payload);

Future<Map<String, dynamic>> _callCreateCartCheckout(
  Map<String, dynamic> payload,
) async {
  final callable = FirebaseFunctions.instance.httpsCallable(
    'createCartCheckout',
    options: HttpsCallableOptions(timeout: const Duration(seconds: 60)),
  );
  final response = await callable.call<Map<String, dynamic>>(payload);
  return Map<String, dynamic>.from(response.data);
}

/// What `createCartCheckout` answered.
class CartCheckoutResult {
  const CartCheckoutResult({
    this.checkoutUrl,
    this.sessionId,
    this.subtotal,
    this.notReady = const [],
  });

  /// The one Shopify checkout for the whole cart; null when [notReady] isn't
  /// empty.
  final String? checkoutUrl;

  /// `users/{uid}/checkoutSessions/{sessionId}`, followed by the order watch.
  final String? sessionId;

  /// `{amount, currencyCode}`, as Shopify priced the cart.
  final Map<String, dynamic>? subtotal;

  /// Config ids the server won't check out yet (no mockup, not the buyer's,
  /// or already ordered). Nothing was created when this isn't empty.
  final List<String> notReady;

  bool get ready =>
      notReady.isEmpty &&
      (checkoutUrl?.isNotEmpty ?? false) &&
      (sessionId?.isNotEmpty ?? false);

  static CartCheckoutResult fromJson(Map<String, dynamic> data) {
    final sub = data['subtotal'];
    final nr = data['notReady'];
    return CartCheckoutResult(
      checkoutUrl: data['checkoutUrl'] as String?,
      sessionId: data['sessionId'] as String?,
      subtotal: sub is Map ? Map<String, dynamic>.from(sub) : null,
      notReady: nr is List ? [for (final e in nr) '$e'] : const [],
    );
  }
}

/// A checkout the server refused, with one sentence for the buyer.
class CartCheckoutException implements Exception {
  const CartCheckoutException(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => 'CartCheckoutException($code): $message';
}

/// The config id the server knows a cart item by: the item's own id
/// (`cartItems/{configId}`), or the older items' separate `merchConfigId`.
String cartConfigId(MerchCartItem item) {
  final id = item.merchConfigId;
  return (id != null && id.isNotEmpty) ? id : item.id;
}

/// Starts one checkout for every item in [items] (M279).
class CartCheckoutService {
  CartCheckoutService({CreateCartCheckout? createCartCheckout})
    : _call = createCartCheckout ?? _callCreateCartCheckout;

  final CreateCartCheckout _call;

  /// One call with every item and its quantity, and the ship-to country.
  ///
  /// Throws [CartCheckoutException] when the server refuses (commerce off,
  /// a country or garment not sold, bad input) or can't be reached.
  Future<CartCheckoutResult> start(
    List<MerchCartItem> items, {
    String? buyerCountry,
  }) async {
    final payload = <String, dynamic>{
      'items': [
        for (final i in items)
          {'configId': cartConfigId(i), 'quantity': i.quantity},
      ],
      if (buyerCountry != null && buyerCountry.isNotEmpty)
        'buyerCountry': buyerCountry,
    };
    try {
      return CartCheckoutResult.fromJson(await _call(payload));
    } on FirebaseFunctionsException catch (e) {
      throw CartCheckoutException(_message(e.code, e.message), code: e.code);
    } on CartCheckoutException {
      rethrow;
    } catch (e) {
      throw const CartCheckoutException(
        "We couldn't reach the store. Check your connection and try again.",
      );
    }
  }

  static String _message(String code, String? serverMessage) => switch (code) {
    'permission-denied' => 'The shop is closed right now.',
    // The server names the country or garment it can't ship.
    'failed-precondition' =>
      (serverMessage?.isNotEmpty ?? false)
          ? serverMessage!
          : "We can't ship this cart to your country.",
    'invalid-argument' => 'Something in your cart needs a refresh. Try again.',
    _ => "We couldn't reach the store. Check your connection and try again.",
  };
}
