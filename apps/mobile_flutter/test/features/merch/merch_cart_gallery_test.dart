// T4 — MerchCartItemCard + MerchCartStatusBadge widget tests (M141; the
// cart line since M278)

import 'dart:io';

import 'package:design_studio/garment_mockup.dart' show TeeBackdrop;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/merch/cart_previews.dart';
import 'package:mobile_flutter/features/merch/merch_cart_item.dart';
import 'package:mobile_flutter/features/merch/merch_cart_item_card.dart';

// ── Fixture helpers ────────────────────────────────────────────────────────────

MerchCartItem _item({
  String id = 'item-1',
  MerchCartItemStatus status = MerchCartItemStatus.mockupGenerating,
  String? title,
  String? frontMockupUrl,
  String colour = 'White',
}) => MerchCartItem(
  id: id,
  status: status,
  productType: 'tshirt',
  variantId: 'v1',
  templateType: 'passport',
  colour: colour,
  size: 'M',
  frontPosition: 'center',
  backPosition: 'center',
  selectedCountryCodes: const ['GB', 'FR'],
  createdAt: DateTime(2025),
  updatedAt: DateTime(2025),
  title: title,
  frontMockupUrl: frontMockupUrl,
);

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

// ── Tests ─────────────────────────────────────────────────────────────────────

void main() {
  late Directory previews;
  setUp(() {
    previews = Directory.systemTemp.createTempSync('cart_previews');
    CartPreviews.directory = () async => previews;
    CartPreviews.clear();
  });
  tearDown(() => previews.deleteSync(recursive: true));

  group('M268: the design, dimmed, while Printful works', () {
    MerchCartItem item({String? url}) => MerchCartItem(
      id: 'item-9',
      status: MerchCartItemStatus.mockupGenerating,
      productType: 'tshirt',
      variantId: 'v1',
      templateType: 'passport',
      colour: 'Black',
      size: 'M',
      frontPosition: 'center',
      backPosition: 'center',
      selectedCountryCodes: const ['GB'],
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      frontMockupUrl: url,
    );

    testWidgets('shows the design-page snapshot with the note', (tester) async {
      final image = await tester.runAsync(
        () => createTestImage(width: 40, height: 30),
      );
      CartPreviews.put('item-9', image!);
      await tester.pumpWidget(_wrap(MerchCartItemCard(item: item())));
      await tester.pump();
      expect(find.byKey(const Key('cart-preview-image')), findsOneWidget);
      // M278: a thumbnail carries no note; the line says it instead.
      expect(find.text('Official preview on its way'), findsNothing);
      expect(find.byKey(const Key('cart-item-preparing')), findsOneWidget);
      // The official mockup replaces it.
      await tester.pumpWidget(
        _wrap(MerchCartItemCard(item: item(url: 'https://example.com/m.png'))),
      );
      await tester.pump();
      expect(find.byKey(const Key('cart-preview-image')), findsNothing);
    });

    testWidgets('a snapshot is kept on disk for the next session', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final image = await createTestImage(width: 20, height: 20);
        CartPreviews.put('item-7', image);
        // The write runs in the background.
        for (var i = 0; i < 50; i++) {
          if (File('${previews.path}/item-7.png').existsSync()) break;
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        CartPreviews.clear();
        final bytes = await CartPreviews.load('item-7');
        expect(bytes, isNotNull);
        expect(bytes!.length, greaterThan(0));
      });
    });
  });

  group('MerchCartItemCard', () {
    testWidgets(
      'M265: a just-added item waits for the Printful mockup, then shows it',
      (tester) async {
        MerchCartItem recent({String? url}) => MerchCartItem(
          id: 'item-1',
          status: MerchCartItemStatus.mockupReady,
          productType: 'tshirt',
          variantId: 'v1',
          templateType: 'passport',
          colour: 'Black',
          size: 'M',
          frontPosition: 'center',
          backPosition: 'center',
          selectedCountryCodes: const ['GB'],
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
          frontMockupUrl: url,
        );
        await tester.pumpWidget(_wrap(MerchCartItemCard(item: recent())));
        await tester.pump();
        expect(find.byKey(const Key('cart-mockup-waiting')), findsOneWidget);
        // M268: no design-page snapshot here, so the simple spinner; M278:
        // the line says it's being prepared.
        expect(
          find.byKey(const Key('cart-mockup-waiting-simple')),
          findsOneWidget,
        );
        expect(find.text('Preparing your preview…'), findsOneWidget);

        await tester.pumpWidget(
          _wrap(
            MerchCartItemCard(item: recent(url: 'https://example.com/m.png')),
          ),
        );
        await tester.pump();
        expect(find.byKey(const Key('cart-mockup-waiting')), findsNothing);
        expect(find.text('Preparing your preview…'), findsNothing);
      },
    );

    test('M265: an old item with no mockup stops waiting', () {
      final now = DateTime(2026, 12, 11, 12);
      expect(MockupWaiting.isWaiting(null, now, now: now), isTrue);
      expect(
        MockupWaiting.isWaiting(
          null,
          now.subtract(const Duration(minutes: 4)),
          now: now,
        ),
        isFalse,
      );
      expect(
        MockupWaiting.isWaiting('https://x/m.png', now, now: now),
        isFalse,
      );
    });

    testWidgets('renders fallback title when item.title is null', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(MerchCartItemCard(item: _item())));
      // Default title: "T-shirt · 2 countries" — appears in info area + placeholder
      expect(find.textContaining('T-shirt'), findsAtLeastNWidgets(1));
      expect(find.textContaining('2 countries'), findsAtLeastNWidgets(1));
    });

    testWidgets('renders custom title when set', (tester) async {
      await tester.pumpWidget(
        _wrap(MerchCartItemCard(item: _item(title: 'My Europe Tour'))),
      );
      expect(find.text('My Europe Tour'), findsAtLeastNWidgets(1));
    });

    testWidgets('M278: the stepper reports the new quantity', (tester) async {
      final got = <int>[];
      await tester.pumpWidget(
        _wrap(
          MerchCartItemCard(
            item: _item(status: MerchCartItemStatus.mockupReady),
            onQuantityChanged: got.add,
          ),
        ),
      );
      expect(find.byKey(const Key('qty-value')), findsOneWidget);
      await tester.tap(find.byKey(const Key('qty-plus')));
      // At 1, minus means "remove": it reports 0.
      await tester.tap(find.byKey(const Key('qty-minus')));
      expect(got, [2, 0]);
    });

    testWidgets('M278: Remove is the trash icon, or a swipe', (tester) async {
      var removed = 0;
      await tester.pumpWidget(
        _wrap(
          MerchCartItemCard(
            item: _item(status: MerchCartItemStatus.mockupReady),
            onRemove: () => removed++,
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('cart-remove-item-1')));
      await tester.drag(find.byType(Dismissible), const Offset(-600, 0));
      await tester.pumpAndSettle();
      expect(removed, 2);
      // The cart decides: the row stays until the item really goes.
      expect(find.byType(MerchCartItemCard), findsOneWidget);
    });

    testWidgets('M279: a not-ready item is highlighted', (tester) async {
      await tester.pumpWidget(
        _wrap(MerchCartItemCard(item: _item(), highlighted: true)),
      );
      expect(find.byKey(const Key('cart-item-not-ready')), findsOneWidget);
    });

    test('cartItemPreparing follows the mockup (M269)', () {
      expect(cartItemPreparing(_item()), isTrue);
      expect(
        cartItemPreparing(_item(status: MerchCartItemStatus.mockupReady)),
        isTrue,
      );
      expect(
        cartItemPreparing(
          _item(
            status: MerchCartItemStatus.mockupReady,
            frontMockupUrl: 'https://x/m.png',
          ),
        ),
        isFalse,
      );
    });
  });

  group('MerchCartStatusBadge', () {
    for (final (status, label) in [
      (MerchCartItemStatus.mockupGenerating, 'Generating…'),
      (MerchCartItemStatus.mockupReady, 'Ready to checkout'),
      (MerchCartItemStatus.checkoutStarted, 'Checkout started'),
      (MerchCartItemStatus.purchased, 'Purchased'),
      (MerchCartItemStatus.failed, 'Failed'),
    ]) {
      testWidgets('shows "$label" for $status', (tester) async {
        await tester.pumpWidget(_wrap(MerchCartStatusBadge(status: status)));
        expect(find.text(label), findsOneWidget);
      });
    }
  });

  group('mockup backdrop contrasts with the shirt', () {
    Color backdrop(WidgetTester tester) =>
        tester
            .widget<Container>(find.byKey(const Key('cart-mockup-backdrop')))
            .color!;

    for (final (colour, expected) in [
      ('Black', TeeBackdrop.light),
      ('Blue', TeeBackdrop.light),
      ('Red', TeeBackdrop.light),
      ('White', TeeBackdrop.dark),
      ('Grey', TeeBackdrop.dark),
    ]) {
      testWidgets('$colour shirt', (tester) async {
        await tester.pumpWidget(
          _wrap(
            SingleChildScrollView(
              child: MerchCartItemCard(
                item: _item(
                  colour: colour,
                  frontMockupUrl: 'https://example.com/m.png',
                ),
              ),
            ),
          ),
        );
        expect(backdrop(tester), expected);
      });
    }
  });

  group('tap the mockup to look closer', () {
    Future<void> pumpCard(WidgetTester tester, {VoidCallback? onRemove}) =>
        tester.pumpWidget(
          _wrap(
            SingleChildScrollView(
              child: MerchCartItemCard(
                item: _item(
                  colour: 'Black',
                  status: MerchCartItemStatus.mockupReady,
                  frontMockupUrl: 'https://example.com/m.png',
                ),
                onRemove: onRemove,
              ),
            ),
          ),
        );

    testWidgets('opens a full-screen zoomable viewer', (tester) async {
      var removed = 0;
      await pumpCard(tester, onRemove: () => removed++);
      expect(find.byIcon(Icons.zoom_in), findsOneWidget);

      await tester.tap(find.byKey(const Key('cart-mockup-tap')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('mockup-viewer')), findsOneWidget);
      final zoom = tester.widget<InteractiveViewer>(
        find.byKey(const Key('mockup-viewer-zoom')),
      );
      expect(zoom.maxScale, 5);
      expect(zoom.minScale, 1);
      expect(removed, 0);
      // On the same contrasting backdrop as the card.
      expect(
        tester
            .widget<Scaffold>(find.byKey(const Key('mockup-viewer')))
            .backgroundColor,
        TeeBackdrop.light,
      );
    });

    testWidgets('close returns to the cart', (tester) async {
      await pumpCard(tester);
      await tester.tap(find.byKey(const Key('cart-mockup-tap')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('mockup-viewer-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('mockup-viewer')), findsNothing);
      expect(find.byType(MerchCartItemCard), findsOneWidget);
    });

    testWidgets('no mockup yet: nothing to open', (tester) async {
      await tester.pumpWidget(_wrap(MerchCartItemCard(item: _item())));
      expect(find.byKey(const Key('cart-mockup-tap')), findsNothing);
    });
  });
}
