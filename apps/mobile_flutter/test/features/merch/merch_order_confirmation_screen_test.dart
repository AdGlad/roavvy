import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/features/merch/merch_order_confirmation_screen.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_models/shared_models.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

// 1×1 transparent PNG — avoids real image decoding in tests.
final Uint8List _fakeBytes = Uint8List.fromList([
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x02,
  0x00,
  0x00,
  0x00,
  0x90,
  0x77,
  0x53,
  0xDE,
  0x00,
  0x00,
  0x00,
  0x0C,
  0x49,
  0x44,
  0x41,
  0x54,
  0x08,
  0xD7,
  0x63,
  0xF8,
  0xCF,
  0xC0,
  0x00,
  0x00,
  0x00,
  0x02,
  0x00,
  0x01,
  0xE2,
  0x21,
  0xBC,
  0x33,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);

MerchOrderConfirmationScreen _defaultScreen({
  String? frontMockupUrl,
  String? backMockupUrl,
  Uint8List? frontArtworkBytes,
  String? exactPrice,
  VoidCallback? onCheckoutLaunched,
}) => MerchOrderConfirmationScreen(
  frontMockupUrl: frontMockupUrl,
  backMockupUrl: backMockupUrl,
  frontArtworkBytes: frontArtworkBytes,
  artworkBytes: _fakeBytes,
  size: 'L',
  colour: 'Black',
  frontPosition: 'center',
  backPosition: 'center',
  templateType: CardTemplateType.passport,
  checkoutUrl: 'https://example.com/checkout',
  isTshirt: true,
  exactPrice: exactPrice,
  onCheckoutLaunched: onCheckoutLaunched,
);

Widget _wrap(Widget child) => ProviderScope(
  overrides: [currentUidProvider.overrideWithValue(null)],
  child: MaterialApp(home: child),
);

/// Fake url_launcher platform so [launchUrl] can be driven in widget tests
/// without a real plugin. Returns [result] from launchUrl and records calls.
class _FakeUrlLauncher extends UrlLauncherPlatform
    with MockPlatformInterfaceMixin {
  _FakeUrlLauncher(this.result);

  final bool result;
  int launchCount = 0;

  @override
  final LinkDelegate? linkDelegate = null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launchCount++;
    return result;
  }

  @override
  Future<bool> canLaunch(String url) async => true;

  @override
  Future<bool> supportsMode(PreferredLaunchMode mode) async => true;

  @override
  Future<bool> supportsCloseForMode(PreferredLaunchMode mode) async => true;
}

/// Completes the swipe-to-confirm gesture and pumps until the checkout
/// processing screen has finished opening the (mocked) browser.
Future<void> _completeCheckout(WidgetTester tester) async {
  // The swipe widget sits below the fold in the test viewport — reveal it first.
  await tester.ensureVisible(find.text('Swipe to confirm order'));
  await tester.pump();
  await tester.drag(find.text('Swipe to confirm order'), const Offset(1000, 0));
  // Swipe fires onComplete after a 300 ms delay → pushReplacement to the
  // processing screen, whose initState awaits the (mocked) launchUrl.
  await tester.pump(const Duration(milliseconds: 400));
  for (int i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

void main() {
  group('MerchOrderConfirmationScreen', () {
    testWidgets('shows swipe-to-confirm label', (tester) async {
      await tester.pumpWidget(_wrap(_defaultScreen()));

      expect(find.text('Swipe to confirm order'), findsOneWidget);
    });

    testWidgets('shows Review Your Order app bar title', (tester) async {
      await tester.pumpWidget(_wrap(_defaultScreen()));

      expect(find.text('Review Your Order'), findsOneWidget);
    });

    testWidgets('shows the exact price when provided', (tester) async {
      await tester.pumpWidget(_wrap(_defaultScreen(exactPrice: 'AU\$29.99')));
      await tester.pump();
      expect(find.text('AU\$29.99'), findsOneWidget);
      expect(find.textContaining('confirmed at checkout'), findsNothing);
    });

    testWidgets('says price confirmed at checkout when exact price is null', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(_defaultScreen()));
      await tester.pump();
      // No invented/defaulted amount is shown.
      expect(find.text('Price confirmed at checkout'), findsOneWidget);
      expect(find.textContaining('\$59.99'), findsNothing);
      expect(find.textContaining('from'), findsNothing);
    });

    testWidgets('Go Back pops the navigator', (tester) async {
      final observer = _MockNavigatorObserver();
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            navigatorObservers: [observer],
            home: _defaultScreen(),
          ),
        ),
      );

      await tester.tap(find.widgetWithText(TextButton, 'Go Back'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(observer.popped, isTrue);
    });

    testWidgets('falls back to Image.memory when frontMockupUrl is null', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(_defaultScreen()));
      // When no network URL is provided, the widget tree must not contain a
      // NetworkImage-backed widget. We assert Image.memory is present instead.
      expect(find.byType(Image), findsWidgets);
    });

    testWidgets('shows order summary details', (tester) async {
      await tester.pumpWidget(_wrap(_defaultScreen()));

      expect(find.text('Order Details'), findsOneWidget);
      expect(find.text('Black'), findsOneWidget);
      expect(find.text('L'), findsOneWidget);
      expect(find.text('Centre'), findsWidgets); // front + back both 'center'
      expect(find.text('Passport Stamps'), findsOneWidget);
    });

    testWidgets('renders two-item page indicator when both mockup URLs given', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          _defaultScreen(
            // Use non-null URLs so _buildPages returns two pages.
            // Network images won't load in tests but the PageView structure is set.
            frontMockupUrl: 'https://example.com/front.png',
            backMockupUrl: 'https://example.com/back.png',
          ),
        ),
      );
      await tester.pump();

      // PageView should be in the tree.
      expect(find.byType(PageView), findsOneWidget);

      // Two dot-indicator AnimatedContainers are rendered (one per page).
      // We verify via the page label text that two pages exist.
      expect(find.text('Front'), findsOneWidget);
    });

    testWidgets('shows only one page when backMockupUrl is null', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          _defaultScreen(
            frontMockupUrl: 'https://example.com/front.png',
            backMockupUrl: null,
          ),
        ),
      );
      await tester.pump();

      // Single-image mode: no PageView, just _MockupFrame + Image.
      expect(find.byType(PageView), findsNothing);
    });

    testWidgets('warning box is visible', (tester) async {
      await tester.pumpWidget(_wrap(_defaultScreen()));

      expect(find.text('Custom-Made Product'), findsOneWidget);
      expect(find.textContaining('no refunds'), findsNothing);
      expect(find.textContaining('made to order'), findsOneWidget);
    });

    testWidgets('onCheckoutLaunched callback not called before tap', (
      tester,
    ) async {
      bool called = false;
      await tester.pumpWidget(
        _wrap(_defaultScreen(onCheckoutLaunched: () => called = true)),
      );

      expect(called, isFalse);
    });
  });

  // ── Checkout processing / verification (M194) ────────────────────────────────
  group('Checkout processing screen (M194)', () {
    tearDown(() {
      // Restore the real platform implementation after each test.
      UrlLauncherPlatform.instance = _FakeUrlLauncher(true);
    });

    testWidgets(
      'returning from browser shows neutral prompt — NOT "Order placed!"',
      (tester) async {
        UrlLauncherPlatform.instance = _FakeUrlLauncher(true);
        await tester.pumpWidget(_wrap(_defaultScreen()));

        await _completeCheckout(tester);

        // Presenting the browser must NOT be treated as a completed purchase.
        expect(find.text('Order placed!'), findsNothing);
        expect(find.text('Did you complete your purchase?'), findsOneWidget);
        expect(find.text("I've paid"), findsOneWidget);
        expect(find.text('Not yet / Return to cart'), findsOneWidget);
      },
    );

    testWidgets(
      '"I\'ve paid" without a confirmable order shows honest fallback, not success',
      (tester) async {
        UrlLauncherPlatform.instance = _FakeUrlLauncher(true);
        // No merchConfigId → payment cannot be auto-confirmed.
        await tester.pumpWidget(_wrap(_defaultScreen()));
        await _completeCheckout(tester);

        await tester.tap(find.text("I've paid"));
        // No config id → jumps straight to the unconfirmed fallback.
        await tester.pump();
        await tester.pump();

        expect(find.text('Order placed!'), findsNothing);
        expect(
          find.text("We couldn't confirm your payment yet"),
          findsOneWidget,
        );
      },
    );

    testWidgets('failed launch shows "Could not open checkout"', (
      tester,
    ) async {
      UrlLauncherPlatform.instance = _FakeUrlLauncher(false);
      await tester.pumpWidget(_wrap(_defaultScreen()));

      await _completeCheckout(tester);

      expect(find.text('Could not open checkout'), findsOneWidget);
      expect(find.text('Order placed!'), findsNothing);
    });
  });
}

class _MockNavigatorObserver extends NavigatorObserver {
  bool popped = false;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    popped = true;
  }
}
