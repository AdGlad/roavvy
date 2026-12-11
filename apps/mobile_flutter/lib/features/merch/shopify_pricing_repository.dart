import 'shipping_quote.dart' show shipToCountryProvider;
import 'dart:io';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/commerce/commerce_flag.dart';

/// Shown wherever a real Shopify price isn't available. We never invent or
/// default an amount that could disagree with the Shopify checkout — the exact
/// total is confirmed there.
const String kPriceConfirmedAtCheckout = 'Price confirmed at checkout';

/// Prices returned by the `getMerchPrices` Firebase function.
class MerchPrices {
  const MerchPrices({
    this.tshirtFromPrice,
    this.posterFromPrice,
    this.tshirtMoney,
    this.markFreeMoney,
    this.tankMoney,
    this.ribMoney,
  });

  /// Live Shopify "from" price (buyer currency), e.g. "AU$29.99", or **null**
  /// when unknown — callers must show [kPriceConfirmedAtCheckout], never a
  /// hardcoded amount.
  final String? tshirtFromPrice;
  final String? posterFromPrice;

  /// The raw Shopify Money behind [tshirtFromPrice].
  final Map<String, dynamic>? tshirtMoney;

  /// The mark-free add-on's price (M234: removing the Roavvy mark), or null
  /// when this store doesn't sell it — then the mark can't be removed.
  final Map<String, dynamic>? markFreeMoney;

  /// Unknown prices — while loading or when the Shopify fetch fails. Deliberately
  /// carries no amount so nothing is ever guessed.
  /// M252: the women's tank's "from" price; null where the store has no
  /// tank (the app then doesn't offer it).
  final Map<String, dynamic>? tankMoney;

  bool get tankAvailable => formatMoney(tankMoney) != null;

  /// M253: the women's micro-rib tank's "from" price; null where the store
  /// has none.
  final Map<String, dynamic>? ribMoney;

  bool get ribAvailable => formatMoney(ribMoney) != null;

  static const unknown = MerchPrices();

  /// Whether the mark-free option can be sold (its price is known).
  bool get markFreeAvailable => formatMoney(markFreeMoney) != null;

  /// What removing the mark adds, e.g. `+AU$5.00`; null when unavailable.
  String? get markFreeSurcharge {
    final m = formatMoney(markFreeMoney);
    return m == null ? null : '+$m';
  }

  /// The tee's price as shown, with the mark-free add-on when [markFree].
  /// Null (show [kPriceConfirmedAtCheckout]) when either part is unknown or
  /// the two are in different currencies — never a guessed total.
  String? teePrice({
    required bool markFree,
    bool tank = false,
    bool rib = false,
  }) {
    final base = rib ? ribMoney : (tank ? tankMoney : null);
    if (!markFree) {
      return rib || tank ? formatMoney(base) : tshirtFromPrice;
    }
    final a = rib || tank ? base : tshirtMoney, b = markFreeMoney;
    if (a == null || b == null) return null;
    if (a['currencyCode'] != b['currencyCode']) return null;
    final x = double.tryParse(a['amount']?.toString() ?? '');
    final y = double.tryParse(b['amount']?.toString() ?? '');
    if (x == null || y == null) return null;
    return formatMoney({
      'amount': (x + y).toStringAsFixed(2),
      'currencyCode': a['currencyCode'],
    });
  }

  static Map<String, dynamic>? _money(Object? m) =>
      m is Map ? Map<String, dynamic>.from(m) : null;

  static MerchPrices fromJson(Map<String, dynamic> data) => MerchPrices(
    tshirtFromPrice: formatMoney(data['tshirtPrice']),
    posterFromPrice: formatMoney(data['posterPrice']),
    tshirtMoney: _money(data['tshirtPrice']),
    markFreeMoney: _money(data['markFreePrice']),
    tankMoney: _money(data['tankPrice']),
    ribMoney: _money(data['ribPrice']),
  );

  /// Formats a Shopify Money map (`{amount, currencyCode}`) into a display
  /// string like "AU$29.99". Returns null when the map is missing/malformed.
  static String? formatMoney(Object? money) {
    if (money is! Map) return null;
    final amount = double.tryParse(money['amount']?.toString() ?? '');
    if (amount == null) return null;
    final currency = money['currencyCode']?.toString() ?? 'GBP';
    return '${_symbol(currency)}${amount.toStringAsFixed(2)}';
  }

  static String _symbol(String currencyCode) {
    return switch (currencyCode) {
      'GBP' => '£',
      'EUR' => '€',
      'USD' => '\$',
      'CAD' => 'CA\$',
      'AUD' => 'AU\$',
      'NZD' => 'NZ\$',
      'SGD' => 'SG\$',
      'HKD' => 'HK\$',
      _ => '$currencyCode ',
    };
  }
}

/// The buyer's ISO 3166-1 alpha-2 country code from the device locale, used to
/// present prices and the Shopify checkout in the buyer's currency (M195).
/// e.g. "en_AU" → "AU", "en-US" → "US". Falls back to "AU" (the default
/// market) when the locale has no region; the backend applies the same default.
String buyerCountryCode() {
  final locale = Platform.localeName; // e.g. "en_AU" or "en-AU"
  final parts = locale.split(RegExp(r'[_\-]'));
  if (parts.length >= 2) {
    final code = parts.last.toUpperCase();
    if (RegExp(r'^[A-Z]{2}$').hasMatch(code)) return code;
  }
  return 'AU';
}

/// Fetches live product prices from Shopify via the `getMerchPrices` Cloud
/// Function. The buyer's country is inferred from the device locale so
/// prices are returned in the correct presentment currency (e.g. AUD for AU).
///
/// Cached for the lifetime of the provider — re-fetched on app restart.
final shopifyPricingProvider = FutureProvider<MerchPrices>((ref) async {
  // No price fetch in a commerce-off session (ADR-180, M187).
  if (!ref.watch(commerceEnabledProvider)) return MerchPrices.unknown;
  try {
    final callable = FirebaseFunctions.instance.httpsCallable(
      'getMerchPrices',
      options: HttpsCallableOptions(timeout: const Duration(seconds: 10)),
    );
    final result = await callable.call<Map<String, dynamic>>({
      // M270: prices in the ship-to country's currency.
      'countryCode': ref.watch(shipToCountryProvider),
    });
    return MerchPrices.fromJson(result.data);
  } catch (_) {
    return MerchPrices.unknown;
  }
});
