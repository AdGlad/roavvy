import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/commerce/commerce_flag.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/features/merch/merch_orders_screen.dart';

// M281: My orders shows one card per order.

Map<String, Object?> _tee(String code, String title, {String size = 'L'}) => {
  'v': 1,
  'countries': [code],
  'packId': 'torn_flag',
  'garmentName': 'Black',
  'size': size,
  'quantity': 1,
  'title': title,
};

Map<String, Object?> _config(
  String title,
  DateTime at, {
  String? shopifyOrderId,
  String? orderGroupId,
  String status = 'ordered',
  String code = 'JP',
  String size = 'L',
}) => {
  'status': status,
  'createdAt': Timestamp.fromDate(at),
  'selectedCountryCodes': [code],
  'frontMockupUrl': 'https://example.com/$title.png',
  'shopifyOrderId': shopifyOrderId,
  if (orderGroupId != null) 'orderGroupId': orderGroupId,
  'teeDesign': _tee(code, title, size: size),
};

/// Seeds: a 3-item order (one split shipment = 2 parcels), a newer legacy
/// single order, an older legacy single order, and an unpaid cart.
Future<FakeFirebaseFirestore> _seed({bool split = true}) async {
  final db = FakeFirebaseFirestore();
  final configs = db.collection('users').doc('me').collection('merch_configs');
  await configs
      .doc('a')
      .set(
        _config(
          'Japan',
          DateTime(2026, 12, 10),
          shopifyOrderId: '900',
          orderGroupId: '900',
        ),
      );
  await configs
      .doc('b')
      .set(
        _config(
          'Italy',
          DateTime(2026, 12, 10),
          shopifyOrderId: '900',
          orderGroupId: '900',
          code: 'IT',
          size: 'M',
        ),
      );
  await configs
      .doc('c')
      .set(
        _config(
          'Peru',
          DateTime(2026, 12, 10),
          shopifyOrderId: '900',
          orderGroupId: '900',
          code: 'PE',
        ),
      );
  await configs
      .doc('legacy-new')
      .set(
        _config(
          'Chile',
          DateTime(2026, 12, 12),
          shopifyOrderId: '950',
          code: 'CL',
        ),
      );
  await configs
      .doc('legacy-old')
      .set(
        _config(
          'Spain',
          DateTime(2026, 11, 1),
          shopifyOrderId: '800',
          code: 'ES',
        ),
      );
  await configs
      .doc('unpaid')
      .set(
        _config(
          'Fiji',
          DateTime(2026, 12, 13),
          status: 'cart_created',
          code: 'FJ',
        ),
      );
  await db.collection('merch_orders').doc('900').set({
    'uid': 'me',
    'shopifyOrderId': '900',
    'orderName': '#1023',
    'items': [
      {'configId': 'a', 'quantity': 2},
      {'configId': 'b', 'quantity': 1},
      {'configId': 'c', 'quantity': 1},
    ],
    'configIds': ['a', 'b', 'c'],
    'status': 'submitted',
    'fulfilmentStatus': split ? 'partly_shipped' : 'in_production',
    'shipments': [
      if (split) ...[
        {
          'carrier': 'DHL',
          'trackingNumber': 'T1',
          'trackingUrl': 'https://track.example/1',
          'configIds': ['a'],
        },
        {
          'carrier': 'DHL',
          'trackingNumber': 'T2',
          'trackingUrl': 'https://track.example/2',
          'configIds': ['b'],
        },
      ],
    ],
    'totalPrice': {'amount': '76.5', 'currencyCode': 'AUD'},
    'country': 'AU',
    'createdAt': Timestamp.fromDate(DateTime(2026, 12, 11)),
  });
  // Someone else's order is never read.
  await db.collection('merch_orders').doc('999').set({
    'uid': 'other',
    'shopifyOrderId': '999',
    'configIds': ['x'],
    'status': 'ordered',
    'createdAt': Timestamp.fromDate(DateTime(2026, 12, 13)),
  });
  return db;
}

Widget _app(FakeFirebaseFirestore db, {bool commerce = true}) {
  final user = MockUser(isAnonymous: false, uid: 'me');
  final auth = MockFirebaseAuth(signedIn: true, mockUser: user);
  return ProviderScope(
    overrides: [
      authStateProvider.overrideWith((_) => auth.authStateChanges()),
      commerceEnabledProvider.overrideWithValue(commerce),
      merchOrdersSourceProvider.overrideWithValue(
        FirestoreMerchOrdersSource(db),
      ),
    ],
    child: const MaterialApp(home: MerchOrdersScreen()),
  );
}

Future<void> _pump(WidgetTester tester, FakeFirebaseFirestore db) async {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(db));
  await tester.pumpAndSettle();
}

void main() {
  group('FirestoreMerchOrdersSource', () {
    test(
      'groups an order, keeps legacy orders, skips unpaid, newest first',
      () async {
        final db = await _seed();
        final items = await FirestoreMerchOrdersSource(db).loadItems('me');
        final groups = groupMerchOrders(items);

        expect(groups.map((g) => g.id), ['legacy-new', '900', 'legacy-old']);
        final order = groups[1];
        expect(order.orderName, '#1023');
        expect(order.items.map((i) => i.configId), ['a', 'b', 'c']);
        expect(order.itemCount, 4);
        expect(order.items.first.quantity, 2);
        expect(order.totalPrice!.label, 'AUD 76.50');
        expect(order.shipments, hasLength(2));
        expect(items.any((i) => i.configId == 'unpaid'), isFalse);
        expect(groups[0].header, isNull);
      },
    );

    test('per-item status follows the parcels', () async {
      final db = await _seed();
      final groups = groupMerchOrders(
        await FirestoreMerchOrdersSource(db).loadItems('me'),
      );
      final order = groups.firstWhere((g) => g.id == '900');
      final byId = {for (final i in order.items) i.configId: i};
      expect(order.itemFulfilment(byId['a']!), 'shipped');
      expect(order.itemFulfilment(byId['b']!), 'shipped');
      expect(order.itemFulfilment(byId['c']!), 'in_production');
    });
  });

  group('My orders screen', () {
    testWidgets('a 3-item order is one card with 3 thumbnails', (tester) async {
      await _pump(tester, await _seed(split: false));

      expect(find.byKey(const Key('order-card-900')), findsOneWidget);
      final card = find.byKey(const Key('order-card-900'));
      for (final id in ['a', 'b', 'c']) {
        expect(
          find.descendant(
            of: card,
            matching: find.byKey(Key('order-thumb-$id')),
          ),
          findsOneWidget,
        );
      }
      expect(find.text('Order #1023'), findsOneWidget);
      expect(
        find.descendant(of: card, matching: find.textContaining('4 items')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('Being made')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('order-total-900')), findsOneWidget);
      // No per-item cards for the grouped items.
      expect(find.byKey(const Key('order-card-a')), findsNothing);
    });

    testWidgets('legacy orders still show, mixed newest first', (tester) async {
      await _pump(tester, await _seed());

      expect(find.byKey(const Key('order-card-legacy-new')), findsOneWidget);
      expect(find.byKey(const Key('order-card-legacy-old')), findsOneWidget);
      expect(find.byKey(const Key('order-card-unpaid')), findsNothing);
      final y =
          [
            'order-card-legacy-new',
            'order-card-900',
            'order-card-legacy-old',
          ].map((k) => tester.getTopLeft(find.byKey(Key(k))).dy).toList();
      expect(y[0] < y[1] && y[1] < y[2], isTrue);
      // A legacy single order keeps its list Buy again (M235).
      expect(
        find.byKey(const Key('order-buy-again-legacy-new')),
        findsOneWidget,
      );
    });

    testWidgets('a split shipment: Partly shipped and two Track parcels', (
      tester,
    ) async {
      await _pump(tester, await _seed());

      final card = find.byKey(const Key('order-card-900'));
      expect(
        find.descendant(of: card, matching: find.text('Partly shipped')),
        findsOneWidget,
      );
      await tester.tap(find.text('Order #1023'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('order-track-parcel-0')), findsOneWidget);
      expect(find.byKey(const Key('order-track-parcel-1')), findsOneWidget);
      expect(find.text('DHL · T1'), findsOneWidget);
      expect(find.text('DHL · T2'), findsOneWidget);
      // Each item: details, its own status and Buy again.
      expect(
        tester.widget<Text>(find.byKey(const Key('order-item-details-a'))).data,
        'T-shirt · Black · L · Qty 2',
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('order-item-status-c')),
          matching: find.text('Being made'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('order-item-status-a')),
          matching: find.text('Shipped'),
        ),
        findsOneWidget,
      );
      for (final id in ['a', 'b', 'c']) {
        expect(find.byKey(Key('order-buy-again-$id')), findsOneWidget);
      }
    });
  });
}
