import 'shipping_quote.dart' show shipToCountryProvider;
import 'dart:io';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/commerce/commerce_flag.dart';
import 'print_sides.dart';

export 'print_sides.dart' show PrintSides;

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
    this.currency,
    this.table = const {},
    this.markFreeAmount,
  });

  /// M297 / ADR-192: the buyer's currency for [table] and [markFreeAmount]
  /// (e.g. `AUD`); null from an older server.
  final String? currency;

  /// M297: garment (`tee` | `tank` | `rib`) → sides → shirt size → price, in
  /// [currency]. Empty from an older server, which has only the "from"
  /// prices (then every price falls back to them).
  final Map<String, Map<PrintSides, Map<String, double>>> table;

  /// M297: the mark-free add-on in [currency], from the table; null when this
  /// store doesn't sell it (or an older server).
  final double? markFreeAmount;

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
  /// From the table when the server sent one (M297).
  String? get markFreeSurcharge {
    if (currency != null && markFreeAmount != null) {
      return formatDelta(markFreeAmount!, currency!);
    }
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

  static MerchPrices fromJson(Map<String, dynamic> data) {
    final currency = data['currency'];
    final table = <String, Map<PrintSides, Map<String, double>>>{};
    final garments = data['garments'];
    if (currency is String && garments is Map) {
      for (final g in garments.entries) {
        final bySides = g.value;
        if (bySides is! Map) continue;
        final row = <PrintSides, Map<String, double>>{};
        for (final sides in PrintSides.values) {
          final bySize = bySides[sides.name];
          if (bySize is! Map) continue;
          final cells = <String, double>{
            for (final c in bySize.entries)
              if (double.tryParse('${c.value}') case final v?) '${c.key}': v,
          };
          if (cells.isNotEmpty) row[sides] = cells;
        }
        if (row.isNotEmpty) table['${g.key}'] = row;
      }
    }
    return MerchPrices(
      tshirtFromPrice: formatMoney(data['tshirtPrice']),
      posterFromPrice: formatMoney(data['posterPrice']),
      tshirtMoney: _money(data['tshirtPrice']),
      markFreeMoney: _money(data['markFreePrice']),
      tankMoney: _money(data['tankPrice']),
      ribMoney: _money(data['ribPrice']),
      currency: table.isEmpty ? null : currency as String,
      table: table,
      markFreeAmount:
          table.isEmpty ? null : double.tryParse('${data['markFree']}'),
    );
  }

  // ── M298 / M299: the price of exactly this shirt ──────────────────────────

  /// The table's garment key for a cart/GarmentKind `productType`.
  static String garmentKeyOf(String productType) => switch (productType) {
    'tshirt' => 'tee',
    'rib_tank' => 'rib',
    _ => productType,
  };

  /// Whether [productType] is priced from the table (a current server).
  bool hasTableFor(String productType) =>
      currency != null && table[garmentKeyOf(productType)] != null;

  /// The garment's price for [sides] at [size]; with no size chosen yet, the
  /// cheapest size (the "from" price). Null when unknown.
  double? _cell(String productType, String? size, PrintSides sides) {
    final bySize = table[garmentKeyOf(productType)]?[sides];
    if (bySize == null || bySize.isEmpty) return null;
    if (size != null) return bySize[size];
    return bySize.values.reduce((a, b) => a < b ? a : b);
  }

  /// What one of [productType] costs with these options, in the buyer's
  /// currency, or null when unknown (show [kPriceConfirmedAtCheckout]).
  ///
  /// From the table when the server sent one; otherwise (an older server)
  /// the single "from" price plus the mark-free add-on, as before M298.
  ({double amount, String currency})? unitPrice(
    String productType, {
    String? size,
    PrintSides sides = PrintSides.one,
    bool markFree = false,
  }) {
    if (hasTableFor(productType)) {
      final base = _cell(productType, size, sides);
      if (base == null) return null;
      if (!markFree) return (amount: base, currency: currency!);
      final extra = markFreeAmount;
      if (extra == null) return null;
      return (amount: base + extra, currency: currency!);
    }
    final base = switch (productType) {
      'tank' => tankMoney,
      'rib_tank' => ribMoney,
      _ => tshirtMoney,
    };
    final amount = double.tryParse(base?['amount']?.toString() ?? '');
    if (base == null || amount == null) return null;
    final code = base['currencyCode']?.toString() ?? 'GBP';
    if (!markFree) return (amount: amount, currency: code);
    final b = markFreeMoney;
    final extra = double.tryParse(b?['amount']?.toString() ?? '');
    if (b == null || extra == null || b['currencyCode'] != code) return null;
    return (amount: amount + extra, currency: code);
  }

  /// [unitPrice], formatted (e.g. "AU$49.99"); null when unknown.
  String? priceFor(
    String productType, {
    String? size,
    PrintSides sides = PrintSides.one,
    bool markFree = false,
  }) {
    // An older server: exactly what the page showed before M298.
    if (!hasTableFor(productType)) {
      return teePrice(
        markFree: markFree,
        tank: productType == 'tank',
        rib: productType == 'rib_tank',
      );
    }
    final p = unitPrice(
      productType,
      size: size,
      sides: sides,
      markFree: markFree,
    );
    return p == null ? null : formatAmount(p.amount, p.currency);
  }

  /// What the second printed side adds at [size] (e.g. 10.0), or null when
  /// unknown or nothing (an older server: no per-option prices).
  double? backPrintDelta(String productType, {String? size}) {
    if (!hasTableFor(productType)) return null;
    final one = _cell(productType, size, PrintSides.one);
    final both = _cell(productType, size, PrintSides.both);
    if (one == null || both == null) return null;
    final d = both - one;
    return d.abs() < 0.005 ? null : d;
  }

  /// Each size priced above the cheapest one, with what it adds for [sides]
  /// (e.g. `{'2XL': 5.0}`). Empty with an older server.
  Map<String, double> sizeDeltas(
    String productType, {
    PrintSides sides = PrintSides.one,
  }) {
    if (!hasTableFor(productType)) return const {};
    final cheapest = _cell(productType, null, sides);
    final bySize = table[garmentKeyOf(productType)]?[sides];
    if (cheapest == null || bySize == null) return const {};
    return {
      for (final e in bySize.entries)
        if (e.value - cheapest > 0.005) e.key: e.value - cheapest,
    };
  }

  /// The itemised price for the "What's included" sheet; null with an older
  /// server or when any part is unknown. Its lines add up to [unitPrice].
  PriceBreakdown? breakdownFor(
    String productType, {
    String? size,
    PrintSides sides = PrintSides.one,
    bool markFree = false,
  }) {
    if (!hasTableFor(productType)) return null;
    final base = _cell(productType, null, PrintSides.one);
    final cheapest = _cell(productType, null, sides);
    final chosen = _cell(productType, size, sides);
    if (base == null || cheapest == null || chosen == null) return null;
    if (markFree && markFreeAmount == null) return null;
    return PriceBreakdown(
      currency: currency!,
      base: base,
      backPrint: sides == PrintSides.both ? cheapest - base : null,
      size: size,
      sizeExtra: chosen - cheapest,
      markFree: markFree ? markFreeAmount : null,
    );
  }

  /// "AU$10.00" from an amount in [currencyCode].
  static String formatAmount(double amount, String currencyCode) =>
      '${_symbol(currencyCode)}${amount.toStringAsFixed(2)}';

  /// An option's price difference: "+AU$10.00", or "Save AU$10.00" when it
  /// costs less.
  static String formatDelta(double delta, String currencyCode) =>
      delta < 0
          ? 'Save ${formatAmount(-delta, currencyCode)}'
          : '+${formatAmount(delta, currencyCode)}';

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

/// The price of one shirt, line by line (M298 "What's included"). Lines that
/// add nothing are null (or zero for [sizeExtra]).
class PriceBreakdown {
  const PriceBreakdown({
    required this.currency,
    required this.base,
    required this.backPrint,
    required this.size,
    required this.sizeExtra,
    required this.markFree,
  });

  final String currency;

  /// The garment with one print, at its cheapest size.
  final double base;

  /// The second printed side; null when only one side prints.
  final double? backPrint;

  /// The chosen size (null: not chosen yet) and what it adds.
  final String? size;
  final double sizeExtra;

  /// The mark-free add-on; null when the mark stays.
  final double? markFree;

  double get total => base + (backPrint ?? 0) + sizeExtra + (markFree ?? 0);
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
