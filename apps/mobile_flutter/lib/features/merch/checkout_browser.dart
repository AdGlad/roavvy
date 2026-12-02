import 'package:flutter/foundation.dart';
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
