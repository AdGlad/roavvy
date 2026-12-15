import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Closes the in-app checkout browser (SFSafariViewController on iOS) once the
/// purchase is confirmed, so the traveller lands back in Roavvy instead of on
/// the store's website after Shopify's thank-you page.
///
/// Best-effort: if the platform cannot close it, or it is already closed,
/// nothing happens.
Future<void> closeCheckoutBrowser() async {
  try {
    if (await supportsCloseForLaunchMode(LaunchMode.inAppBrowserView)) {
      await closeInAppWebView();
    }
  } catch (e) {
    debugPrint('[checkout] closeInAppWebView failed: $e');
  }
}

const _channel = MethodChannel('roavvy/checkout_browser');

/// Whether the in-app checkout browser is still on screen (M294), or null when
/// the platform can't say (not iOS, or an older build). The cart polls this
/// while it waits for a payment: once the browser has gone without an order,
/// the traveller is taken back to their cart.
typedef CheckoutBrowserOpen = Future<bool?> Function();

Future<bool?> isCheckoutBrowserOpen() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return null;
  try {
    return await _channel.invokeMethod<bool>('isOpen');
  } catch (e) {
    return null;
  }
}
