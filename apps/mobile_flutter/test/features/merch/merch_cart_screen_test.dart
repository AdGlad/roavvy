// T4.1 — MerchCartScreen widget tests.
// M278: the standard cart (quantities, remove with Undo, subtotal, readiness,
// Continue shopping). M279: one checkout for the whole cart, and the order
// watch on the checkout session (adapted from the M269 per-item tests).

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/features/merch/cart_checkout_service.dart';
import 'package:mobile_flutter/features/merch/cart_discount.dart';
import 'package:mobile_flutter/features/merch/checkout_order_watch.dart';
import 'package:mobile_flutter/features/merch/merch_cart_item.dart';
import 'package:mobile_flutter/features/merch/merch_cart_item_card.dart';
import 'package:mobile_flutter/features/merch/merch_cart_repository.dart';
import 'package:mobile_flutter/features/merch/merch_cart_screen.dart';
import 'package:mobile_flutter/features/merch/merch_post_purchase_screen.dart';
import 'package:mobile_flutter/features/merch/shipping_quote.dart';
import 'package:mobile_flutter/features/merch/shopify_pricing_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ── Fixture helpers ────────────────────────────────────────────────────────────

final _now = DateTime.utc(2026, 1, 1);

MerchCartItem _item({
  String id = 'item-1',
  MerchCartItemStatus status = MerchCartItemStatus.mockupReady,
  String productType = 'tshirt',
  String? title,
  List<String> selectedCountryCodes = const ['GB', 'FR'],
  String? frontMockupUrl = 'https://example.com/mockup.png',
  String colour = 'Black',
  int quantity = 1,
  DateTime? createdAt,
  DateTime? updatedAt,
}) => MerchCartItem(
  id: id,
  status: status,
  productType: productType,
  variantId: 'gid://shopify/ProductVariant/1',
  templateType: 'grid',
  colour: colour,
  size: 'M',
  frontPosition: 'center',
  backPosition: 'none',
  selectedCountryCodes: selectedCountryCodes,
  createdAt: createdAt ?? _now,
  updatedAt: updatedAt ?? _now,
  title: title,
  frontMockupUrl: frontMockupUrl,
  quantity: quantity,
);

const _prices = MerchPrices(
  tshirtFromPrice: 'AU\$30.00',
  tshirtMoney: {'amount': '30.00', 'currencyCode': 'AUD'},
  markFreeMoney: {'amount': '5.00', 'currencyCode': 'AUD'},
);

// ── Pump helpers ───────────────────────────────────────────────────────────────

/// A cart over a static stream (no writes).
Widget _pump({
  String? uid,
  List<MerchCartItem>? items,
  bool loading = false,
  Object? error,
  void Function(BuildContext)? onContinueShopping,
  MerchPrices prices = _prices,
}) {
  final Stream<List<MerchCartItem>> cartStream;
  if (loading) {
    // Never-completing stream keeps the provider in AsyncValue.loading().
    cartStream = StreamController<List<MerchCartItem>>().stream;
  } else if (error != null) {
    cartStream = Stream.error(error);
  } else {
    cartStream = Stream.value(items ?? const []);
  }

  return ProviderScope(
    overrides: [
      currentUidProvider.overrideWithValue(uid),
      merchCartProvider.overrideWith((_) => cartStream),
      shopifyPricingProvider.overrideWith((_) async => prices),
      shipToCountryProvider.overrideWith((_) => ShipToCountry(initial: 'AU')),
    ],
    child: MaterialApp(
      home: MerchCartScreen(
        firestore: FakeFirebaseFirestore(),
        onContinueShopping: onContinueShopping,
      ),
    ),
  );
}

/// A live cart over a fake Firestore: writes show up in the list.
class _Live {
  _Live() : db = FakeFirebaseFirestore();

  final FakeFirebaseFirestore db;
  final calls = <Map<String, dynamic>>[];
  final opened = <Uri>[];
  Map<String, dynamic> answer = {
    'checkoutUrl': 'https://shop.example/cart/c/abc?key=1',
    'sessionId': 'sess-1',
    'subtotal': {'amount': '90.00', 'currencyCode': 'AUD'},
    'notReady': <String>[],
  };
  Object? error;
  bool launchOk = true;

  /// M294: what the checkout-browser check answers (null: can't tell).
  bool? browserIsOpen;

  /// M293: answers per call (e.g. a preview vs the checkout) when set.
  Map<String, dynamic> Function(Map<String, dynamic> payload)? respond;

  CollectionReference<Map<String, dynamic>> get cart =>
      db.collection('users').doc('u1').collection('cartItems');
  DocumentReference<Map<String, dynamic>> get session => db
      .collection('users')
      .doc('u1')
      .collection('checkoutSessions')
      .doc('sess-1');
  DocumentReference<Map<String, dynamic>> order(String id) =>
      db.collection('merch_orders').doc(id);

  Future<void> add(MerchCartItem i, {Map<String, dynamic>? extra}) =>
      cart.doc(i.id).set({...i.toMap(), ...?extra});

  Widget app({
    void Function(BuildContext)? onContinueShopping,
    Duration paymentWait = const Duration(minutes: 10),
    Duration printWait = const Duration(seconds: 90),
  }) => ProviderScope(
    overrides: [
      currentUidProvider.overrideWithValue('u1'),
      merchCartProvider.overrideWith(
        (_) => MerchCartRepository(db).watchActive('u1'),
      ),
      shopifyPricingProvider.overrideWith((_) async => _prices),
      shipToCountryProvider.overrideWith((_) => ShipToCountry(initial: 'AU')),
    ],
    child: MaterialApp(
      home: MerchCartScreen(
        firestore: db,
        onContinueShopping: onContinueShopping,
        paymentWait: paymentWait,
        printWait: printWait,
        browserOpen: () async => browserIsOpen,
        browserClosedGrace: const Duration(seconds: 5),
        launch: (uri) async {
          opened.add(uri);
          return launchOk;
        },
        checkoutService: CartCheckoutService(
          createCartCheckout: (payload) async {
            calls.add(payload);
            final e = error;
            if (e != null) throw e;
            return respond?.call(payload) ?? answer;
          },
        ),
      ),
    ),
  );
}

Finder _inItem(String id, Finder f) =>
    find.descendant(of: find.byKey(Key('cart-item-$id')), matching: f);

String _text(WidgetTester tester, Key key) =>
    tester.widget<Text>(find.byKey(key)).data!;

FilledButton _checkoutButton(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byKey(const Key('cart-checkout')));

// ── Tests ──────────────────────────────────────────────────────────────────────

/// M299: a current server's price table (pricing.json, AUD).
MerchPrices _tablePrices() {
  Map<String, String> band(List<String> sizes, String low, String high) => {
    for (final s in sizes) s: s == '2XL' ? high : low,
  };
  const tee = ['S', 'M', 'L', 'XL', '2XL'];
  const women = ['XS', 'S', 'M', 'L', 'XL', '2XL'];
  return MerchPrices.fromJson({
    'tshirtPrice': {'amount': '49.99', 'currencyCode': 'AUD'},
    'markFreePrice': {'amount': '5.00', 'currencyCode': 'AUD'},
    'ribPrice': {'amount': '59.99', 'currencyCode': 'AUD'},
    'currency': 'AUD',
    'garments': {
      'tee': {
        'one': band(tee, '39.99', '44.99'),
        'both': band(tee, '49.99', '54.99'),
      },
      'rib': {
        'one': band(women, '49.99', '54.99'),
        'both': band(women, '59.99', '64.99'),
      },
    },
    'markFree': '5.00',
  });
}

MerchCartItem _priced(
  String id, {
  String productType = 'tshirt',
  required String size,
  required String front,
  required String back,
  bool markFree = false,
}) => MerchCartItem(
  id: id,
  status: MerchCartItemStatus.mockupReady,
  productType: productType,
  variantId: 'gid://shopify/ProductVariant/1',
  templateType: 'grid',
  colour: 'Black',
  size: size,
  frontPosition: front,
  backPosition: back,
  selectedCountryCodes: const ['JP'],
  createdAt: _now,
  updatedAt: _now,
  frontMockupUrl: 'https://example.com/mockup.png',
  markFree: markFree,
);

void main() {
  group('M299: each line priced for its options', () {
    testWidgets('a mixed cart totals A\$159.97', (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _pump(
          uid: 'u1',
          prices: _tablePrices(),
          items: [
            _priced('one', size: 'L', front: 'none', back: 'center'),
            _priced(
              'both2xl',
              size: '2XL',
              front: 'left_chest',
              back: 'center',
            ),
            _priced(
              'rib',
              productType: 'rib_tank',
              size: 'M',
              front: 'center',
              back: 'center',
              markFree: true,
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(_text(tester, const Key('cart-line-price-one')), 'AU\$39.99');
      expect(_text(tester, const Key('cart-line-price-both2xl')), 'AU\$54.99');
      expect(_text(tester, const Key('cart-line-price-rib')), 'AU\$64.99');
      expect(_text(tester, const Key('cart-subtotal')), 'AU\$159.97');
    });
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('MerchCartScreen — signed-out state', () {
    testWidgets('shows sign-in prompt when uid is null', (tester) async {
      await tester.pumpWidget(_pump(uid: null));
      await tester.pump();

      expect(find.text('Sign in to view your saved designs.'), findsOneWidget);
    });
  });

  group('MerchCartScreen — loading state', () {
    testWidgets('shows CircularProgressIndicator while loading', (
      tester,
    ) async {
      await tester.pumpWidget(_pump(uid: 'user-001', loading: true));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });
  });

  group('MerchCartScreen — error state', () {
    testWidgets('shows error message on async error', (tester) async {
      await tester.pumpWidget(
        _pump(uid: 'user-001', error: 'connection failed'),
      );
      await tester.pump();

      expect(find.textContaining('Could not load cart'), findsOneWidget);
    });
  });

  group('M278: the empty cart', () {
    testWidgets('says so, and Design a tee goes to Tees', (tester) async {
      var shopped = 0;
      await tester.pumpWidget(
        _pump(
          uid: 'user-001',
          items: const [],
          onContinueShopping: (_) => shopped++,
        ),
      );
      await tester.pump();

      expect(find.text('Your cart is empty'), findsOneWidget);
      expect(find.byKey(const Key('cart-footer')), findsNothing);
      await tester.tap(find.byKey(const Key('cart-design-tee')));
      expect(shopped, 1);
    });
  });

  group('M278: the cart lines', () {
    testWidgets('one line per design, with title and garment', (tester) async {
      await tester.pumpWidget(
        _pump(
          uid: 'user-001',
          items: [_item(id: 'a', title: 'My Europe Tour'), _item(id: 'b')],
        ),
      );
      await tester.pump();

      expect(find.byType(MerchCartItemCard), findsNWidgets(2));
      expect(find.text('My Europe Tour'), findsOneWidget);
      expect(find.text('T-shirt · Black · M'), findsNWidgets(2));
      expect(find.byKey(const Key('cart-remove-a')), findsOneWidget);
      expect(find.byKey(const Key('cart-remove-b')), findsOneWidget);
    });

    testWidgets('the default title comes from the garment and countries', (
      tester,
    ) async {
      await tester.pumpWidget(_pump(uid: 'user-001', items: [_item()]));
      await tester.pump();
      expect(find.text('T-shirt · 2 countries'), findsOneWidget);
    });

    testWidgets('a failed item sits apart, with Remove only', (tester) async {
      await tester.pumpWidget(
        _pump(
          uid: 'user-001',
          items: [
            _item(id: 'ok'),
            _item(id: 'bad', status: MerchCartItemStatus.failed),
          ],
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('cart-failed-group')), findsOneWidget);
      expect(find.text("Couldn't prepare"), findsOneWidget);
      expect(_inItem('bad', find.byType(QuantityStepper)), findsNothing);
      expect(_inItem('bad', find.byIcon(Icons.delete_outline)), findsWidgets);
      // A failed item doesn't hold up checkout.
      expect(_checkoutButton(tester).onPressed, isNotNull);
      expect(find.text('Checkout (1 item)'), findsOneWidget);
    });
  });

  group('M278: quantity, subtotal and remove', () {
    testWidgets('the stepper changes the quantity and the subtotal', (
      tester,
    ) async {
      final live = _Live();
      await live.add(_item(id: 'a'));
      await tester.pumpWidget(live.app());
      await tester.pumpAndSettle();

      expect(_text(tester, const Key('cart-subtotal')), 'AU\$30.00');
      expect(find.text('Checkout (1 item)'), findsOneWidget);

      await tester.tap(_inItem('a', find.byKey(const Key('qty-plus'))));
      await tester.pumpAndSettle();

      expect((await live.cart.doc('a').get()).data()!['quantity'], 2);
      expect(_text(tester, const Key('cart-line-price-a')), 'AU\$60.00');
      expect(_text(tester, const Key('cart-subtotal')), 'AU\$60.00');
      expect(find.text('Checkout (2 items)'), findsOneWidget);
    });

    testWidgets('no more than 5 of a design', (tester) async {
      final live = _Live();
      await live.add(_item(id: 'a', quantity: 5));
      await tester.pumpWidget(live.app());
      await tester.pumpAndSettle();
      final plus = tester.widget<IconButton>(
        _inItem('a', find.byKey(const Key('qty-plus'))),
      );
      expect(plus.onPressed, isNull);
    });

    testWidgets('the mark-free add-on counts in the subtotal', (tester) async {
      final live = _Live();
      await live.add(_item(id: 'a'), extra: {'markFree': true});
      await tester.pumpWidget(live.app());
      await tester.pumpAndSettle();
      expect(_text(tester, const Key('cart-subtotal')), 'AU\$35.00');
    });

    testWidgets('stepping below 1 asks to remove the item', (tester) async {
      final live = _Live();
      await live.add(_item(id: 'a'));
      await tester.pumpWidget(live.app());
      await tester.pumpAndSettle();

      await tester.tap(_inItem('a', find.byKey(const Key('qty-minus'))));
      await tester.pumpAndSettle();
      expect(find.text('Remove this item?'), findsOneWidget);

      // Keep: nothing changes.
      await tester.tap(find.text('Keep'));
      await tester.pumpAndSettle();
      expect((await live.cart.doc('a').get()).exists, isTrue);

      await tester.tap(_inItem('a', find.byKey(const Key('qty-minus'))));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cart-confirm-remove')));
      await tester.pumpAndSettle();
      expect((await live.cart.doc('a').get()).exists, isFalse);
    });

    testWidgets('remove, then Undo, restores the item exactly', (tester) async {
      final live = _Live();
      await live.add(
        _item(id: 'a', title: 'Japan'),
        extra: {
          'studioV2': {'configId': 'a'},
        },
      );
      await live.add(
        _item(id: 'b', updatedAt: _now.add(const Duration(minutes: 1))),
      );
      await tester.pumpWidget(live.app());
      await tester.pumpAndSettle();

      // No confirm dialog: gone at once, with Undo.
      await tester.tap(find.byKey(const Key('cart-remove-a')));
      await tester.pumpAndSettle();
      expect(find.text('Remove this item?'), findsNothing);
      expect((await live.cart.doc('a').get()).exists, isFalse);
      expect(find.byKey(const Key('cart-item-a')), findsNothing);
      expect(find.byKey(const Key('cart-removed')), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      final back = (await live.cart.doc('a').get()).data()!;
      expect(back['title'], 'Japan');
      expect(back['studioV2'], {'configId': 'a'});
      expect(find.byKey(const Key('cart-item-a')), findsOneWidget);
    });

    testWidgets('the shipping line, and the saving hint only with 2+ items', (
      tester,
    ) async {
      await tester.pumpWidget(_pump(uid: 'u', items: [_item(id: 'a')]));
      await tester.pumpAndSettle();
      expect(find.text('Shipping calculated at checkout'), findsOneWidget);
      expect(find.byKey(const Key('cart-saving-hint')), findsNothing);

      // A fresh scope: a ProviderScope keeps its first overrides.
      await tester.pumpWidget(
        KeyedSubtree(
          key: const ValueKey('two'),
          child: _pump(uid: 'u', items: [_item(id: 'a'), _item(id: 'b')]),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Ships together: extra items cost less to ship.'),
        findsOneWidget,
      );
    });

    testWidgets('an unknown price is never guessed', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUidProvider.overrideWithValue('u'),
            merchCartProvider.overrideWith((_) => Stream.value([_item()])),
            shopifyPricingProvider.overrideWith(
              (_) async => MerchPrices.unknown,
            ),
          ],
          child: MaterialApp(
            home: MerchCartScreen(firestore: FakeFirebaseFirestore()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        _text(tester, const Key('cart-subtotal')),
        kPriceConfirmedAtCheckout,
      );
    });

    testWidgets('Continue shopping goes to Tees', (tester) async {
      var shopped = 0;
      await tester.pumpWidget(
        _pump(uid: 'u', items: [_item()], onContinueShopping: (_) => shopped++),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cart-continue')));
      expect(shopped, 1);
    });
  });

  group('M278: readiness (M269 rule)', () {
    test('canCheckOut needs the Printful mockup', () {
      expect(canCheckOut(_item(frontMockupUrl: null)), isFalse);
      expect(canCheckOut(_item(frontMockupUrl: '')), isFalse);
      expect(canCheckOut(_item()), isTrue);
      expect(
        canCheckOut(_item(status: MerchCartItemStatus.checkoutStarted)),
        isTrue,
      );
      expect(
        canCheckOut(_item(status: MerchCartItemStatus.mockupGenerating)),
        isFalse,
      );
    });

    testWidgets('Checkout waits while an item is prepared, then opens', (
      tester,
    ) async {
      final live = _Live();
      await live.add(_item(id: 'a'));
      await live.add(
        _item(
          id: 'b',
          frontMockupUrl: null,
          createdAt: DateTime.now().toUtc(),
          updatedAt: _now.add(const Duration(minutes: 1)),
        ),
      );
      await tester.pumpWidget(live.app());
      await tester.pump();
      await tester.pump();

      expect(_checkoutButton(tester).onPressed, isNull);
      expect(find.text('1 item is still being prepared'), findsOneWidget);
      expect(find.byKey(const Key('cart-item-preparing')), findsOneWidget);

      await live.cart.doc('b').update({
        'frontMockupUrl': 'https://example.com/b.png',
      });
      await tester.pump();
      await tester.pump();
      expect(_checkoutButton(tester).onPressed, isNotNull);
      expect(find.byKey(const Key('cart-preparing-note')), findsNothing);
    });

    testWidgets('removing the waiting item opens Checkout', (tester) async {
      final live = _Live();
      await live.add(_item(id: 'a'));
      await live.add(
        _item(
          id: 'b',
          status: MerchCartItemStatus.mockupGenerating,
          frontMockupUrl: null,
          updatedAt: _now.add(const Duration(minutes: 1)),
        ),
      );
      await tester.pumpWidget(live.app());
      await tester.pumpAndSettle();
      expect(_checkoutButton(tester).onPressed, isNull);
      await tester.tap(find.byKey(const Key('cart-remove-b')));
      await tester.pumpAndSettle();
      expect(_checkoutButton(tester).onPressed, isNotNull);
    });

    testWidgets('a stale checkoutStarted item is ready again on open', (
      tester,
    ) async {
      final live = _Live();
      await live.add(
        _item(id: 'a', status: MerchCartItemStatus.checkoutStarted),
      );
      await tester.pumpWidget(live.app());
      await tester.pumpAndSettle();
      expect((await live.cart.doc('a').get()).data()!['status'], 'mockupReady');
    });
  });

  // ── M279: one checkout for the whole cart ──────────────────────────────────
  group('M279: whole-cart checkout', () {
    Future<_Live> threeItems() async {
      final live = _Live();
      await live.add(_item(id: 'a', title: 'Japan', quantity: 2));
      await live.add(
        _item(
          id: 'b',
          title: 'Peru',
          updatedAt: _now.add(const Duration(minutes: 1)),
        ),
      );
      await live.add(
        _item(
          id: 'c',
          title: 'Chile',
          quantity: 3,
          updatedAt: _now.add(const Duration(minutes: 2)),
        ),
      );
      await live.session.set({'status': 'open'});
      return live;
    }

    Future<void> checkout(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('cart-checkout')));
      await tester.pump();
      await tester.pump();
      await tester.pump();
    }

    testWidgets('3 items: one call with every quantity, one checkout', (
      tester,
    ) async {
      final live = await threeItems();
      await tester.pumpWidget(live.app());
      await tester.pumpAndSettle();
      expect(find.text('Checkout (6 items)'), findsOneWidget);

      await checkout(tester);

      expect(live.calls, hasLength(1));
      final items = live.calls.single['items'] as List;
      expect(
        {for (final i in items) (i as Map)['configId']: i['quantity']},
        {'a': 2, 'b': 1, 'c': 3},
      );
      expect(live.calls.single['buyerCountry'], 'AU');
      expect(live.opened, hasLength(1));
      expect(live.opened.single.path, '/cart/c/abc');
      expect(live.opened.single.queryParameters['return_to'], isNotNull);
      expect(live.opened.single.queryParameters['key'], '1');
      expect(find.text('Finish paying in the checkout'), findsOneWidget);
      for (final id in ['a', 'b', 'c']) {
        expect(
          (await live.cart.doc(id).get()).data()!['status'],
          'checkoutStarted',
        );
      }
    });

    testWidgets('notReady: those items are highlighted, nothing opens', (
      tester,
    ) async {
      final live = await threeItems();
      live.answer = {
        'checkoutUrl': null,
        'sessionId': null,
        'subtotal': null,
        'notReady': ['b'],
      };
      await tester.pumpWidget(live.app());
      await tester.pumpAndSettle();

      await checkout(tester);
      await tester.pumpAndSettle();

      expect(live.opened, isEmpty);
      expect(find.byKey(const Key('cart-not-ready')), findsOneWidget);
      expect(
        _inItem('b', find.byKey(const Key('cart-item-not-ready'))),
        findsOneWidget,
      );
      expect(
        _inItem('a', find.byKey(const Key('cart-item-not-ready'))),
        findsNothing,
      );
      expect((await live.cart.doc('b').get()).data()!['status'], 'mockupReady');
    });

    testWidgets('a refused checkout says why, and opens nothing', (
      tester,
    ) async {
      final live = await threeItems();
      live.error = const CartCheckoutException(
        "We don't ship to Brazil yet.",
        code: 'failed-precondition',
      );
      await tester.pumpWidget(live.app());
      await tester.pumpAndSettle();
      await checkout(tester);
      await tester.pumpAndSettle();
      expect(find.text("We don't ship to Brazil yet."), findsOneWidget);
      expect(live.opened, isEmpty);
      expect(_checkoutButton(tester).onPressed, isNotNull);
    });

    testWidgets('paid, then submitted: one thank-you with all 3 items', (
      tester,
    ) async {
      final live = await threeItems();
      await tester.pumpWidget(live.app());
      await tester.pumpAndSettle();
      await checkout(tester);

      await live.session.update({'status': 'paid', 'shopifyOrderId': '777'});
      await tester.pump();
      await tester.pump();
      expect(find.text('Payment received'), findsOneWidget);
      expect(find.text('Sending your order to print…'), findsOneWidget);

      await live.order('777').set({
        'uid': 'u1',
        'orderName': '#1042',
        'status': 'submitted',
        'printfulOrderId': 99,
      });
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.byType(MerchPostPurchaseScreen), findsOneWidget);
      expect(find.byKey(const Key('post-purchase-items')), findsOneWidget);
      for (final t in ['Japan', 'Peru', 'Chile']) {
        expect(find.text(t), findsOneWidget);
      }
      expect(find.text('×2'), findsOneWidget);
      expect(find.text('×3'), findsOneWidget);
      expect(find.text('Order #1042'), findsOneWidget);
      expect(find.text('Track in My Orders'), findsOneWidget);
      expect(find.byKey(const Key('post-purchase-note')), findsNothing);
    });

    testWidgets('a partial print failure names the design', (tester) async {
      final live = await threeItems();
      await tester.pumpWidget(live.app());
      await tester.pumpAndSettle();
      await checkout(tester);

      await live.session.update({
        'status': 'partial',
        'shopifyOrderId': '778',
        'failedConfigIds': ['b'],
      });
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.byType(MerchPostPurchaseScreen), findsOneWidget);
      expect(
        find.text("We're printing 2 of 3; we'll contact you about Peru."),
        findsOneWidget,
      );
    });

    testWidgets('leaving unpaid: no order, the items are ready again', (
      tester,
    ) async {
      final live = await threeItems();
      await tester.pumpWidget(live.app());
      await tester.pumpAndSettle();
      await checkout(tester);
      // Never a dead end: back to the checkout, or give up.
      expect(find.byKey(const Key('checkout-reopen')), findsOneWidget);

      await tester.tap(find.byKey(const Key('checkout-abandon')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byKey(const Key('checkout-abandoned')), findsOneWidget);
      expect(find.byKey(const Key('cart-checkout')), findsOneWidget);
      for (final id in ['a', 'b', 'c']) {
        expect(
          (await live.cart.doc(id).get()).data()!['status'],
          'mockupReady',
        );
      }
      // The session stays open; the next Checkout makes a fresh one.
      expect((await live.session.get()).data()!['status'], 'open');
      await checkout(tester);
      expect(live.calls, hasLength(2));
    });

    testWidgets('M294: closing Shopify without paying returns to the cart', (
      tester,
    ) async {
      final live = await threeItems();
      live.browserIsOpen = true;
      await tester.pumpWidget(live.app());
      await tester.pumpAndSettle();
      await checkout(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Finish paying in the checkout'), findsOneWidget);

      // The traveller taps Done in Shopify's page.
      live.browserIsOpen = false;
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.text('Checking for your order…'), findsOneWidget);

      // No order within the grace period: back to the cart, items ready.
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const Key('checkout-abandoned')), findsOneWidget);
      expect(find.byKey(const Key('cart-checkout')), findsOneWidget);
      for (final id in ['a', 'b', 'c']) {
        expect(
          (await live.cart.doc(id).get()).data()!['status'],
          'mockupReady',
        );
      }
    });

    testWidgets('M294: closing Shopify after paying still confirms the order', (
      tester,
    ) async {
      final live = await threeItems();
      live.browserIsOpen = true;
      await tester.pumpWidget(live.app());
      await tester.pumpAndSettle();
      await checkout(tester);
      live.browserIsOpen = false;
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.text('Checking for your order…'), findsOneWidget);

      // The order webhook lands inside the grace period.
      await live.session.update({'status': 'paid', 'shopifyOrderId': '777'});
      await tester.pump();
      await tester.pump();
      expect(find.text('Payment received'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      expect(find.byKey(const Key('checkout-abandoned')), findsNothing);
      expect(
        (await live.cart.doc('a').get()).data()!['status'],
        'checkoutStarted',
      );
    });

    testWidgets('"I didn\'t finish" after paying keeps the order', (
      tester,
    ) async {
      final live = await threeItems();
      await tester.pumpWidget(live.app());
      await tester.pumpAndSettle();
      await checkout(tester);
      // Paid; the abandon tap races the confirmation.
      await live.session.set({'status': 'paid'});
      await tester.tap(find.byKey(const Key('checkout-abandon')));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('checkout-abandoned')), findsNothing);
      expect(find.text('Payment received'), findsOneWidget);
    });

    testWidgets('a checkout that will not open puts the items back', (
      tester,
    ) async {
      final live = await threeItems();
      live.launchOk = false;
      await tester.pumpWidget(live.app());
      await tester.pumpAndSettle();
      await checkout(tester);
      await tester.pumpAndSettle();
      expect(find.text('Could not open checkout'), findsOneWidget);
      expect((await live.cart.doc('a').get()).data()!['status'], 'mockupReady');
    });

    testWidgets('paid but the print failed: says so, no reorder', (
      tester,
    ) async {
      final live = await threeItems();
      await tester.pumpWidget(live.app());
      await tester.pumpAndSettle();
      await checkout(tester);
      await live.session.update({'status': 'paid', 'shopifyOrderId': '779'});
      await tester.pump();
      await live.session.update({'status': 'failed'});
      await tester.pump();
      await tester.pump();
      expect(
        find.text("Paid, but your order didn't reach the printer"),
        findsOneWidget,
      );
    });

    testWidgets('no payment in time: a clear message, not a spinner', (
      tester,
    ) async {
      final live = await threeItems();
      await tester.pumpWidget(
        live.app(paymentWait: const Duration(seconds: 5)),
      );
      await tester.pumpAndSettle();
      await checkout(tester);
      await tester.pump(const Duration(seconds: 6));
      await tester.pump();
      expect(find.text("We haven't received your order"), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('paid, Printful silent: unconfirmed after the wait', (
      tester,
    ) async {
      final live = await threeItems();
      await tester.pumpWidget(live.app(printWait: const Duration(seconds: 2)));
      await tester.pumpAndSettle();
      await checkout(tester);
      await live.session.update({'status': 'paid', 'shopifyOrderId': '780'});
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(find.textContaining('still being sent to print'), findsOneWidget);
    });
  });

  group('CheckoutOrderWatch (M279: the session)', () {
    DocumentReference<Map<String, dynamic>> sessionRef(
      FakeFirebaseFirestore db,
    ) =>
        db.collection('users').doc('u').collection('checkoutSessions').doc('s');

    test('awaiting payment, sending to print, submitted', () async {
      final db = FakeFirebaseFirestore();
      await sessionRef(db).set({'status': 'open'});
      final stages = <CheckoutProgress>[];
      final done = Completer<void>();
      CheckoutOrderWatch(
        firestore: db,
        uid: 'u',
        sessionId: 's',
      ).watch().listen(stages.add, onDone: done.complete);
      await Future<void>.delayed(Duration.zero);
      await sessionRef(db).update({'status': 'paid', 'shopifyOrderId': 'o1'});
      await Future<void>.delayed(Duration.zero);
      await db.collection('merch_orders').doc('o1').set({
        'uid': 'u',
        'orderName': '#7',
        'printfulOrderId': 'pf-9',
      });
      await done.future;
      expect(stages.map((p) => p.stage), [
        CheckoutStage.awaitingPayment,
        CheckoutStage.sendingToPrint,
        CheckoutStage.submitted,
      ]);
      expect(stages.last.orderName, '#7');
      expect(stages.last.shopifyOrderId, 'o1');
    });

    test('the session says submitted: done', () async {
      final db = FakeFirebaseFirestore();
      await sessionRef(db).set({'status': 'submitted', 'shopifyOrderId': 'o'});
      final stages =
          await CheckoutOrderWatch(
            firestore: db,
            uid: 'u',
            sessionId: 's',
          ).watch().toList();
      expect(stages.last.stage, CheckoutStage.submitted);
    });

    test('partial: carries the failed items', () async {
      final db = FakeFirebaseFirestore();
      await sessionRef(db).set({
        'status': 'partial',
        'failedConfigIds': ['x'],
      });
      final stages =
          await CheckoutOrderWatch(
            firestore: db,
            uid: 'u',
            sessionId: 's',
          ).watch().toList();
      expect(stages.last.stage, CheckoutStage.partial);
      expect(stages.last.failedConfigIds, ['x']);
    });

    test('paid, Printful silent: unconfirmed after the wait', () async {
      final db = FakeFirebaseFirestore();
      await sessionRef(db).set({'status': 'paid'});
      final stages =
          await CheckoutOrderWatch(
            firestore: db,
            uid: 'u',
            sessionId: 's',
            printWait: const Duration(milliseconds: 50),
          ).watch().toList();
      expect(stages.last.stage, CheckoutStage.printUnconfirmed);
    });

    test('no payment: paymentNotSeen after the wait', () async {
      final db = FakeFirebaseFirestore();
      await sessionRef(db).set({'status': 'open'});
      final stages =
          await CheckoutOrderWatch(
            firestore: db,
            uid: 'u',
            sessionId: 's',
            paymentWait: const Duration(milliseconds: 50),
          ).watch().toList();
      expect(stages.map((p) => p.stage), [
        CheckoutStage.awaitingPayment,
        CheckoutStage.paymentNotSeen,
      ]);
    });

    test('the M269 timeouts stay', () {
      final w = CheckoutOrderWatch(
        firestore: FakeFirebaseFirestore(),
        uid: 'u',
        sessionId: 's',
      );
      expect(w.paymentWait, const Duration(minutes: 10));
      expect(w.printWait, const Duration(seconds: 90));
    });
  });

  group('CartCheckoutService', () {
    test('sends configIds and quantities; reads notReady', () async {
      Map<String, dynamic>? sent;
      final s = CartCheckoutService(
        createCartCheckout: (p) async {
          sent = p;
          return {
            'checkoutUrl': null,
            'sessionId': null,
            'subtotal': null,
            'notReady': ['a'],
          };
        },
      );
      final r = await s.start([
        _item(id: 'a', quantity: 2),
      ], buyerCountry: 'GB');
      expect(sent, {
        'items': [
          {'configId': 'a', 'quantity': 2},
        ],
        'buyerCountry': 'GB',
      });
      expect(r.ready, isFalse);
      expect(r.notReady, ['a']);
    });

    test('an unreachable server is one sentence', () async {
      final s = CartCheckoutService(
        createCartCheckout: (_) async => throw StateError('offline'),
      );
      expect(() => s.start([_item()]), throwsA(isA<CartCheckoutException>()));
    });
  });

  group('M293: a discount code in the cart', () {
    Map<String, dynamic> priced(Map<String, dynamic> p, {bool applies = true}) {
      final code = p['discountCode'] as String?;
      return {
        'checkoutUrl':
            p['preview'] == true
                ? null
                : 'https://shop.example/cart/c/abc?key=1',
        'sessionId': p['preview'] == true ? null : 'sess-1',
        'subtotal': {'amount': '60.00', 'currencyCode': 'AUD'},
        'total': {
          'amount': code != null && applies ? '0.00' : '60.00',
          'currencyCode': 'AUD',
        },
        'discount': code == null ? null : {'code': code, 'applicable': applies},
        'notReady': <String>[],
      };
    }

    Future<_Live> twoTees() async {
      final live = _Live();
      await live.add(_item(id: 'a', title: 'Japan', quantity: 2));
      await live.session.set({'status': 'open'});
      return live;
    }

    Future<void> enter(WidgetTester tester, String code) async {
      await tester.tap(find.byKey(const Key('cart-discount-add')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('cart-discount-field')),
        code,
      );
      await tester.tap(find.byKey(const Key('cart-discount-apply')));
      await tester.pumpAndSettle();
    }

    testWidgets('a code is previewed and shows the saving and the total', (
      tester,
    ) async {
      final live = await twoTees();
      live.respond = priced;
      await tester.pumpWidget(live.app());
      await tester.pumpAndSettle();

      await enter(tester, ' roavvy-owner-1 ');

      final preview = live.calls.single;
      expect(preview['preview'], true);
      expect(preview['discountCode'], 'ROAVVY-OWNER-1');
      expect(find.text('ROAVVY-OWNER-1'), findsOneWidget);
      expect(_text(tester, const Key('cart-discount-status')), '−A\$60.00');
      expect(_text(tester, const Key('cart-discount-total')), 'A\$0.00');
      // A preview never starts a checkout or marks the items.
      expect(live.opened, isEmpty);
      expect((await live.cart.doc('a').get()).data()!['status'], 'mockupReady');
    });

    testWidgets('Checkout sends the code', (tester) async {
      final live = await twoTees();
      live.respond = priced;
      await tester.pumpWidget(live.app());
      await tester.pumpAndSettle();
      await enter(tester, 'OWNER');

      await tester.tap(find.byKey(const Key('cart-checkout')));
      await tester.pump();
      await tester.pump();
      await tester.pump();

      final checkout = live.calls.last;
      expect(checkout['preview'], isNull);
      expect(checkout['discountCode'], 'OWNER');
      expect(live.opened, hasLength(1));
    });

    testWidgets('a code that does not apply says so, and can be removed', (
      tester,
    ) async {
      final live = await twoTees();
      live.respond = (p) => priced(p, applies: false);
      await tester.pumpWidget(live.app());
      await tester.pumpAndSettle();
      await enter(tester, 'NOPE');

      expect(
        _text(tester, const Key('cart-discount-status')),
        "Doesn't apply to this cart",
      );
      expect(find.byKey(const Key('cart-discount-total')), findsNothing);

      await tester.tap(find.byTooltip('Remove code'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('cart-discount-add')), findsOneWidget);

      await tester.tap(find.byKey(const Key('cart-checkout')));
      await tester.pump();
      await tester.pump();
      expect(live.calls.last['discountCode'], isNull);
    });

    testWidgets('changing the quantity prices the cart again', (tester) async {
      final live = await twoTees();
      live.respond = priced;
      await tester.pumpWidget(live.app());
      await tester.pumpAndSettle();
      await enter(tester, 'OWNER');
      expect(live.calls, hasLength(1));

      await live.cart.doc('a').update({'quantity': 3});
      await tester.pumpAndSettle();
      expect(live.calls, hasLength(2));
      expect((live.calls.last['items'] as List).single['quantity'], 3);
    });
  });

  group('M293: discount helpers', () {
    test('normalise and format', () {
      expect(normaliseDiscountCode(' ab c-1 '), 'ABC-1');
      expect(normaliseDiscountCode('  '), isNull);
      expect(formatMoney(119.96, 'AUD'), 'A\$119.96');
      expect(formatMoney(3, 'GBP'), '£3.00');
      expect(
        cartSignature([(id: 'b', quantity: 1), (id: 'a', quantity: 2)]),
        cartSignature([(id: 'a', quantity: 2), (id: 'b', quantity: 1)]),
      );
    });
  });
}
