// T4.1 — MerchCartScreen widget tests

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:design_studio/garment_mockup.dart' show TeeBackdrop;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/features/merch/merch_cart_item.dart';
import 'package:mobile_flutter/features/merch/merch_cart_item_card.dart';
import 'package:mobile_flutter/features/merch/checkout_order_watch.dart';
import 'package:mobile_flutter/features/merch/merch_cart_screen.dart';
import 'package:mobile_flutter/features/merch/merch_post_purchase_screen.dart';

// ── Fixture helpers ────────────────────────────────────────────────────────────

final _now = DateTime.utc(2026, 1, 1);

MerchCartItem _item({
  String id = 'item-1',
  MerchCartItemStatus status = MerchCartItemStatus.mockupReady,
  String productType = 'tshirt',
  String? title,
  String? checkoutUrl,
  List<String> selectedCountryCodes = const ['GB', 'FR'],
  String? frontMockupUrl = 'https://example.com/mockup.png',
  String? merchConfigId,
  String colour = 'Black',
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
  createdAt: _now,
  updatedAt: _now,
  title: title,
  checkoutUrl: checkoutUrl,
  frontMockupUrl: frontMockupUrl,
  merchConfigId: merchConfigId,
);

// ── Pump helpers ───────────────────────────────────────────────────────────────

Widget _pump({
  String? uid,
  List<MerchCartItem>? items,
  bool loading = false,
  Object? error,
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
    ],
    child: const MaterialApp(home: MerchCartScreen()),
  );
}

// ── Tests ──────────────────────────────────────────────────────────────────────

void main() {
  group('MerchCartScreen — signed-out state', () {
    testWidgets('shows sign-in prompt when uid is null', (tester) async {
      await tester.pumpWidget(_pump(uid: null));
      await tester.pump();

      expect(find.text('Sign in to view your saved designs.'), findsOneWidget);
    });

    testWidgets('does not show cart items when uid is null', (tester) async {
      await tester.pumpWidget(_pump(uid: null));
      await tester.pump();

      expect(find.byType(ListTile), findsNothing);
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

  group('MerchCartScreen — empty cart', () {
    testWidgets('shows empty state message when cart is empty', (tester) async {
      await tester.pumpWidget(_pump(uid: 'user-001', items: const []));
      await tester.pump();

      expect(find.textContaining('No designs saved yet.'), findsOneWidget);
    });

    testWidgets('no list tiles when cart is empty', (tester) async {
      await tester.pumpWidget(_pump(uid: 'user-001', items: const []));
      await tester.pump();

      expect(find.byType(ListTile), findsNothing);
    });
  });

  group('MerchCartScreen — non-empty cart', () {
    testWidgets('renders a ListTile for each cart item', (tester) async {
      await tester.pumpWidget(
        _pump(uid: 'user-001', items: [_item(id: 'a'), _item(id: 'b')]),
      );
      await tester.pump();

      expect(find.byType(MerchCartItemCard), findsNWidgets(2));
    });

    testWidgets('shows custom title when item.title is set', (tester) async {
      await tester.pumpWidget(
        _pump(uid: 'user-001', items: [_item(title: 'My Europe Tour')]),
      );
      await tester.pump();

      expect(find.text('My Europe Tour'), findsWidgets);
    });

    testWidgets(
      'shows default title derived from product/country count when title is null',
      (tester) async {
        await tester.pumpWidget(
          _pump(
            uid: 'user-001',
            items: [
              _item(title: null, selectedCountryCodes: const ['GB', 'FR']),
            ],
          ),
        );
        await tester.pump();

        // Default title: "T-shirt · 2 countries" (appears in placeholder + info area)
        expect(find.textContaining('T-shirt'), findsWidgets);
        expect(find.textContaining('countries'), findsWidgets);
      },
    );

    testWidgets('shows delete button for each item', (tester) async {
      await tester.pumpWidget(_pump(uid: 'user-001', items: [_item()]));
      await tester.pump();

      expect(find.byIcon(Icons.delete_outline), findsOneWidget);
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

  // ── CartItemCheckoutScreen — Proceed gating (M194) ──────────────────────────
  group('CartItemCheckoutScreen — Proceed gating (M194)', () {
    // uid is null so initState's Firestore recovery write is skipped (guarded by
    // uid != null); the _confirmed pre-set still runs.
    Widget pumpCheckout(MerchCartItem item) => ProviderScope(
      overrides: [currentUidProvider.overrideWithValue(null)],
      child: MaterialApp(home: CartItemCheckoutScreen(item: item)),
    );

    FilledButton proceedButton(WidgetTester tester) =>
        tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Proceed to Checkout'),
        );

    testWidgets(
      'Proceed is enabled for a returning checkoutStarted item (pre-confirmed)',
      (tester) async {
        await tester.pumpWidget(
          pumpCheckout(
            _item(
              status: MerchCartItemStatus.checkoutStarted,
              checkoutUrl: 'https://shop.example.com/checkout',
            ),
          ),
        );
        await tester.pump();

        expect(proceedButton(tester).onPressed, isNotNull);
      },
    );

    testWidgets(
      'Proceed is disabled for a fresh mockupReady item until confirmed',
      (tester) async {
        await tester.pumpWidget(
          pumpCheckout(
            _item(
              status: MerchCartItemStatus.mockupReady,
              checkoutUrl: 'https://shop.example.com/checkout',
            ),
          ),
        );
        await tester.pump();

        expect(proceedButton(tester).onPressed, isNull);

        // Ticking the confirmation checkbox enables it.
        await tester.ensureVisible(find.byType(CheckboxListTile));
        await tester.pump();
        await tester.tap(find.byType(CheckboxListTile));
        await tester.pump();

        expect(proceedButton(tester).onPressed, isNotNull);
      },
    );

    testWidgets('Proceed is disabled with a message when checkoutUrl is null', (
      tester,
    ) async {
      await tester.pumpWidget(
        pumpCheckout(
          _item(status: MerchCartItemStatus.checkoutStarted, checkoutUrl: null),
        ),
      );
      await tester.pump();

      expect(proceedButton(tester).onPressed, isNull);
      expect(find.textContaining("isn't ready for checkout"), findsOneWidget);
    });
  });

  // ── M269: mockup first, a visible shirt, and a real order check ──────────
  group('M269', () {
    test('no checkout until the Printful mockup is in', () {
      expect(canCheckOut(_item(frontMockupUrl: null)), isFalse);
      expect(canCheckOut(_item(frontMockupUrl: '')), isFalse);
      expect(canCheckOut(_item()), isTrue);
      expect(
        canCheckOut(_item(status: MerchCartItemStatus.mockupGenerating)),
        isFalse,
      );
    });

    testWidgets('the cart hides Checkout while the mockup is on its way', (
      tester,
    ) async {
      await tester.pumpWidget(
        _pump(
          uid: 'u1',
          items: [_item(frontMockupUrl: null, checkoutUrl: 'https://x')],
        ),
      );
      await tester.pump();
      expect(find.text('Checkout →'), findsNothing);
    });

    Widget screen(
      MerchCartItem item, {
      FakeFirebaseFirestore? db,
      List<Uri>? opened,
      Duration paymentWait = const Duration(minutes: 10),
      Duration printWait = const Duration(seconds: 90),
    }) => ProviderScope(
      overrides: [
        currentUidProvider.overrideWithValue('u1'),
        merchCartProvider.overrideWith((_) => Stream.value([item])),
      ],
      child: MaterialApp(
        home: Builder(
          builder:
              (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed:
                        () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder:
                                (_) => CartItemCheckoutScreen(
                                  item: item,
                                  firestore: db ?? FakeFirebaseFirestore(),
                                  launch: (uri) async {
                                    opened?.add(uri);
                                    return true;
                                  },
                                  paymentWait: paymentWait,
                                  printWait: printWait,
                                ),
                          ),
                        ),
                    child: const Text('open'),
                  ),
                ),
              ),
        ),
      ),
    );

    Future<void> openAndPay(WidgetTester tester) async {
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(CheckboxListTile));
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      await tester.tap(
        find.widgetWithText(FilledButton, 'Proceed to Checkout'),
      );
      await tester.pump();
      await tester.pump();
    }

    DocumentReference<Map<String, dynamic>> cart(FakeFirebaseFirestore db) =>
        db.collection('users').doc('u1').collection('cartItems').doc('item-1');
    DocumentReference<Map<String, dynamic>> config(FakeFirebaseFirestore db) =>
        db
            .collection('users')
            .doc('u1')
            .collection('merch_configs')
            .doc('cfg-1');

    Future<FakeFirebaseFirestore> seeded() async {
      final db = FakeFirebaseFirestore();
      await cart(db).set({'status': 'mockupReady'});
      await config(db).set({'designStatus': 'files_ready'});
      return db;
    }

    testWidgets('waiting for the mockup: Proceed is off, with a note', (
      tester,
    ) async {
      await tester.pumpWidget(
        screen(_item(frontMockupUrl: null, checkoutUrl: 'https://shop/c')),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('checkout-waiting-mockup')), findsOneWidget);
      await tester.ensureVisible(find.byType(CheckboxListTile));
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Proceed to Checkout'),
            )
            .onPressed,
        isNull,
      );
    });

    testWidgets('a black shirt sits on the light backdrop, as in the cart', (
      tester,
    ) async {
      await tester.pumpWidget(screen(_item(checkoutUrl: 'https://shop/c')));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final box = tester.widget<Container>(
        find.byKey(const Key('checkout-mockup-backdrop')),
      );
      expect(box.color, TeeBackdrop.light);
    });

    testWidgets('leaving the checkout unpaid says no order was placed', (
      tester,
    ) async {
      final db = await seeded();
      final opened = <Uri>[];
      await tester.pumpWidget(
        screen(_item(checkoutUrl: 'https://shop/c'), db: db, opened: opened),
      );
      await openAndPay(tester);
      expect(opened, hasLength(1));
      expect(find.text('Finish paying in the checkout'), findsOneWidget);
      // Never a dead end: back to the checkout, or give up.
      expect(find.byKey(const Key('checkout-reopen')), findsOneWidget);
      await tester.tap(find.byKey(const Key('checkout-abandon')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const Key('checkout-abandoned')), findsOneWidget);
      expect(find.text('Proceed to Checkout'), findsOneWidget);
      expect((await cart(db).get()).data()!['status'], 'mockupReady');
    });

    testWidgets('paid and accepted by Printful: the thank-you page', (
      tester,
    ) async {
      final db = await seeded();
      await tester.pumpWidget(
        screen(
          _item(checkoutUrl: 'https://shop/c', merchConfigId: 'cfg-1'),
          db: db,
        ),
      );
      await openAndPay(tester);
      await cart(db).update({'status': 'purchased'});
      await tester.pump();
      await tester.pump();
      expect(find.text('Payment received'), findsOneWidget);
      expect(find.text('Sending your shirt to print…'), findsOneWidget);
      await config(db).update({'printfulOrderId': 12345});
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.byType(MerchPostPurchaseScreen), findsOneWidget);
    });

    testWidgets('"I didn\'t finish" after paying keeps the order', (
      tester,
    ) async {
      final db = await seeded();
      await tester.pumpWidget(
        screen(
          _item(checkoutUrl: 'https://shop/c', merchConfigId: 'cfg-1'),
          db: db,
        ),
      );
      await openAndPay(tester);
      // Paid; the abandon tap races the confirmation.
      await cart(db).set({'status': 'purchased'});
      await tester.tap(find.byKey(const Key('checkout-abandon')));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('checkout-abandoned')), findsNothing);
      expect(find.text('Payment received'), findsOneWidget);
      expect((await cart(db).get()).data()!['status'], 'purchased');
    });

    testWidgets('paid but the print failed: says so, no reorder', (
      tester,
    ) async {
      final db = await seeded();
      await tester.pumpWidget(
        screen(
          _item(checkoutUrl: 'https://shop/c', merchConfigId: 'cfg-1'),
          db: db,
        ),
      );
      await openAndPay(tester);
      await cart(db).update({'status': 'purchased'});
      await tester.pump();
      await config(db).update({'designStatus': 'print_file_error'});
      await tester.pump();
      await tester.pump();
      expect(
        find.text("Paid, but your shirt didn't reach the printer"),
        findsOneWidget,
      );
    });

    testWidgets('no payment in time: a clear message, not a spinner', (
      tester,
    ) async {
      final db = await seeded();
      await tester.pumpWidget(
        screen(
          _item(checkoutUrl: 'https://shop/c'),
          db: db,
          paymentWait: const Duration(seconds: 5),
        ),
      );
      await openAndPay(tester);
      await tester.pump(const Duration(seconds: 6));
      await tester.pump();
      expect(find.text("We haven't received your order"), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });
  });

  group('CheckoutOrderWatch', () {
    test('awaiting payment, sending to print, submitted', () async {
      final db = FakeFirebaseFirestore();
      final cartRef = db
          .collection('users')
          .doc('u')
          .collection('cartItems')
          .doc('i');
      final cfgRef = db
          .collection('users')
          .doc('u')
          .collection('merch_configs')
          .doc('c');
      await cartRef.set({'status': 'checkoutStarted'});
      await cfgRef.set({'designStatus': 'files_ready'});
      final stages = <CheckoutStage>[];
      final done = Completer<void>();
      CheckoutOrderWatch(
        firestore: db,
        uid: 'u',
        itemId: 'i',
        configId: 'c',
      ).watch().listen(stages.add, onDone: done.complete);
      await Future<void>.delayed(Duration.zero);
      await cartRef.update({'status': 'purchased'});
      await Future<void>.delayed(Duration.zero);
      await cfgRef.update({'printfulOrderId': 'pf-9'});
      await done.future;
      expect(stages, [
        CheckoutStage.awaitingPayment,
        CheckoutStage.sendingToPrint,
        CheckoutStage.submitted,
      ]);
    });

    test('paid, Printful silent: unconfirmed after the wait', () async {
      final db = FakeFirebaseFirestore();
      await db
          .collection('users')
          .doc('u')
          .collection('cartItems')
          .doc('i')
          .set({'status': 'purchased'});
      final stages =
          await CheckoutOrderWatch(
            firestore: db,
            uid: 'u',
            itemId: 'i',
            configId: 'c',
            printWait: const Duration(milliseconds: 50),
          ).watch().toList();
      expect(stages.last, CheckoutStage.printUnconfirmed);
    });
  });
}
