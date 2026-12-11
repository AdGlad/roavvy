// M270: where a shirt ships to, what shipping costs and how long it takes.
//
// The buyer picks a ship-to country (defaulting to the phone's region, and
// remembered). The `getShippingQuote` function answers from live data: the
// store's countries (Shopify Markets) and Printful's quote per garment.

import 'package:cloud_functions/cloud_functions.dart';
import 'package:design_studio/design_studio.dart' show GarmentKind;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/commerce/commerce_flag.dart';
import '../../core/country_names.dart';
import 'shopify_pricing_repository.dart' show buyerCountryCode;

/// One garment's shipping to the quote's country.
class GarmentShipping {
  const GarmentShipping({
    required this.ships,
    this.rate,
    this.currency,
    this.minDays,
    this.maxDays,
  });

  factory GarmentShipping.fromJson(Map<String, dynamic>? j) => GarmentShipping(
    ships: j?['ships'] == true,
    rate: j?['rate'] as String?,
    currency: j?['currency'] as String?,
    minDays: (j?['minDays'] as num?)?.toInt(),
    maxDays: (j?['maxDays'] as num?)?.toInt(),
  );

  final bool ships;
  final String? rate;
  final String? currency;
  final int? minDays;
  final int? maxDays;

  /// e.g. "A$7.69" (or "7.69 EUR" for currencies without a symbol here).
  String? get rateLabel {
    final r = rate, c = currency;
    if (r == null || c == null) return null;
    final symbol =
        const {
          'AUD': r'A$',
          'USD': r'US$',
          'NZD': r'NZ$',
          'CAD': r'CA$',
          'GBP': '£',
          'EUR': '€',
          'JPY': '¥',
        }[c];
    return symbol == null ? '$r $c' : '$symbol$r';
  }

  /// e.g. "3–6 days"; null when Printful gave no estimate.
  String? get daysLabel {
    final a = minDays, b = maxDays;
    if (a == null || b == null) return null;
    return a == b ? '$a days' : '$a–$b days';
  }
}

/// The `getShippingQuote` answer for one country.
class ShippingQuote {
  const ShippingQuote({
    required this.country,
    required this.sold,
    required this.dutiesMayApply,
    required this.garments,
    required this.soldCountries,
  });

  factory ShippingQuote.fromJson(Map<String, dynamic> j) {
    final g = (j['garments'] as Map?)?.cast<String, dynamic>() ?? const {};
    return ShippingQuote(
      country: j['country'] as String? ?? '',
      sold: j['sold'] == true,
      dutiesMayApply: j['dutiesMayApply'] == true,
      garments: {
        for (final k in GarmentKind.values)
          k: GarmentShipping.fromJson(
            (g[k.name] as Map?)?.cast<String, dynamic>(),
          ),
      },
      soldCountries: [
        for (final c in (j['soldCountries'] as List? ?? const [])) '$c',
      ],
    );
  }

  final String country;
  final bool sold;
  final bool dutiesMayApply;
  final Map<GarmentKind, GarmentShipping> garments;
  final List<String> soldCountries;

  GarmentShipping garment(GarmentKind k) =>
      garments[k] ?? const GarmentShipping(ships: false);

  /// Why [k] can't be bought here; null when it can.
  String? problem(GarmentKind k) {
    final name = kCountryNames[country] ?? country;
    if (!sold) return "We don't ship to $name yet.";
    if (!garment(k).ships) {
      return "The ${k.label.toLowerCase()} can't be shipped to $name. "
          'Try another shirt.';
    }
    return null;
  }
}

/// The buyer's ship-to country (ISO alpha-2): the phone's region until they
/// pick one, then their pick, remembered.
class ShipToCountry extends StateNotifier<String> {
  ShipToCountry({String? initial}) : super(initial ?? buyerCountryCode()) {
    _load();
  }

  static const _key = 'ship_to_country';

  Future<void> _load() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getString(_key);
      if (saved != null && mounted && saved != state) state = saved;
    } catch (_) {}
  }

  Future<void> set(String country) async {
    state = country;
    try {
      await (await SharedPreferences.getInstance()).setString(_key, country);
    } catch (_) {}
  }
}

final shipToCountryProvider = StateNotifierProvider<ShipToCountry, String>(
  (ref) => ShipToCountry(),
);

/// The quote for [country]; null when it can't be had (offline, commerce
/// off). The server checks again when the cart is created.
final shippingQuoteProvider = FutureProvider.family<ShippingQuote?, String>((
  ref,
  country,
) async {
  if (!ref.watch(commerceEnabledProvider)) return null;
  try {
    final callable = FirebaseFunctions.instance.httpsCallable(
      'getShippingQuote',
      options: HttpsCallableOptions(timeout: const Duration(seconds: 15)),
    );
    final r = await callable.call<Map<String, dynamic>>({
      'countryCode': country,
    });
    return ShippingQuote.fromJson(Map<String, dynamic>.from(r.data));
  } catch (e) {
    debugPrint('[MERCH] ShippingQuoteFailed country=$country $e');
    return null;
  }
});

/// Picks a ship-to country: every country, searchable; ones the store
/// doesn't ship to yet are marked. Pops the ISO code, or null.
Future<String?> showShipToPicker(
  BuildContext context, {
  required String current,
  List<String> sold = const [],
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (sheet) => _ShipToSheet(current: current, sold: sold.toSet()),
);

class _ShipToSheet extends StatefulWidget {
  const _ShipToSheet({required this.current, required this.sold});

  final String current;
  final Set<String> sold;

  @override
  State<_ShipToSheet> createState() => _ShipToSheetState();
}

class _ShipToSheetState extends State<_ShipToSheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final entries =
        kCountryNames.entries
            .where(
              (e) =>
                  _q.isEmpty ||
                  e.value.toLowerCase().contains(_q.toLowerCase()) ||
                  e.key.toLowerCase() == _q.toLowerCase(),
            )
            .toList()
          ..sort((a, b) => a.value.compareTo(b.value));
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                key: const Key('ship-to-search'),
                autofocus: false,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Ship to which country?',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _q = v.trim()),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: entries.length,
                itemBuilder: (context, i) {
                  final e = entries[i];
                  final soldHere =
                      widget.sold.isEmpty || widget.sold.contains(e.key);
                  return ListTile(
                    key: Key('ship-to-${e.key}'),
                    dense: true,
                    title: Text(e.value),
                    subtitle:
                        soldHere
                            ? null
                            : Text(
                              'Not shipping here yet',
                              style: text.bodySmall?.copyWith(color: muted),
                            ),
                    trailing:
                        e.key == widget.current
                            ? const Icon(Icons.check)
                            : null,
                    onTap: () => Navigator.of(context).pop(e.key),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
