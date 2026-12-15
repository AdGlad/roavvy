import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/merch/merch_post_purchase_screen.dart';
import 'package:mobile_flutter/features/merch/merch_variant_lookup.dart';

Widget _wrap(Widget child) => MaterialApp(home: child);

void main() {
  group('MerchPostPurchaseScreen', () {
    testWidgets('renders product name and country count (tshirt)', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const MerchPostPurchaseScreen(
            product: MerchProduct.tshirt,
            countryCount: 23,
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Your order is on its way!'), findsOneWidget);
      expect(find.textContaining('Roavvy Test Tee'), findsOneWidget);
      expect(find.textContaining('23 countries'), findsOneWidget);
    });

    testWidgets('renders product name and country count (poster)', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const MerchPostPurchaseScreen(
            product: MerchProduct.poster,
            countryCount: 1,
          ),
        ),
      );
      await tester.pump();

      expect(find.textContaining('Roavvy Travel Poster'), findsOneWidget);
      // singular country
      expect(find.textContaining('1 country'), findsOneWidget);
    });

    testWidgets('shows Back to my map and Share my order buttons', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const MerchPostPurchaseScreen(
            product: MerchProduct.tshirt,
            countryCount: 5,
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Back to my map'), findsOneWidget);
      expect(find.text('Share my design'), findsOneWidget);
    });

    testWidgets('has no back button in AppBar', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: const Scaffold(body: Text('root')),
          routes: {
            '/post':
                (_) => const MerchPostPurchaseScreen(
                  product: MerchProduct.tshirt,
                  countryCount: 3,
                ),
          },
        ),
      );
      await tester.pumpWidget(
        _wrap(
          const MerchPostPurchaseScreen(
            product: MerchProduct.tshirt,
            countryCount: 3,
          ),
        ),
      );
      await tester.pump();

      // automaticallyImplyLeading: false means no back arrow
      expect(find.byType(BackButton), findsNothing);
    });
  });

  group('M279: a whole-cart order', () {
    testWidgets('lists every item, the order number and Track', (tester) async {
      var tracked = 0;
      await tester.pumpWidget(
        _wrap(
          MerchPostPurchaseScreen(
            product: MerchProduct.tshirt,
            countryCount: 3,
            orderName: '#1042',
            onTrackOrders: () => tracked++,
            items: const [
              PurchasedLine(title: 'Japan', detail: 'T-shirt · Black · L'),
              PurchasedLine(
                title: 'Peru',
                detail: 'Racerback tank · White · S',
                quantity: 2,
              ),
            ],
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Japan'), findsOneWidget);
      expect(find.text('Peru'), findsOneWidget);
      expect(find.text('×2'), findsOneWidget);
      expect(find.text('Order #1042'), findsOneWidget);
      expect(
        find.textContaining('Your 3 items are being made'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Track in My Orders'));
      await tester.tap(find.text('Track in My Orders'));
      expect(tracked, 1);
    });

    testWidgets('a note the buyer must read is shown', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const MerchPostPurchaseScreen(
            product: MerchProduct.tshirt,
            countryCount: 1,
            note: "We're printing 1 of 2; we'll contact you about Peru.",
            items: [PurchasedLine(title: 'Japan', detail: 'T-shirt')],
          ),
        ),
      );
      await tester.pump();
      expect(
        find.text("We're printing 1 of 2; we'll contact you about Peru."),
        findsOneWidget,
      );
    });
  });

  group('M293: the actions stay on screen', () {
    testWidgets('Track is visible without scrolling on a small phone', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(375, 667));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _wrap(
          MerchPostPurchaseScreen(
            product: MerchProduct.tshirt,
            countryCount: 9,
            orderName: '#1030',
            items: [
              for (var i = 0; i < 4; i++)
                PurchasedLine(
                  title: 'Design $i',
                  detail: 'T-shirt · Black · L',
                ),
            ],
          ),
        ),
      );
      await tester.pump();
      final track = find.byKey(const Key('post-purchase-track'));
      expect(track, findsOneWidget);
      final r = tester.getRect(track);
      expect(r.bottom, lessThanOrEqualTo(667));
      expect(r.top, greaterThanOrEqualTo(0));
      expect(
        tester.getRect(find.text('Share my design')).bottom,
        lessThanOrEqualTo(667),
      );
    });
  });
}
