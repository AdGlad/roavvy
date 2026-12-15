// M293: a discount code entered in the cart, sent with the checkout.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'cart_checkout_service.dart';

/// The code the buyer entered, kept while the app runs so it survives leaving
/// and reopening the cart. Cleared after an order is placed.
final cartDiscountCodeProvider = StateProvider<String?>((ref) => null);

/// What the last preview said about the code, for the cart it priced.
class DiscountPreview {
  const DiscountPreview({
    required this.code,
    required this.cartKey,
    required this.applicable,
    this.subtotal,
    this.total,
  });

  final String code;

  /// [cartSignature] of the cart that was priced; a different cart needs a
  /// new preview.
  final String cartKey;
  final bool applicable;
  final Map<String, dynamic>? subtotal;
  final Map<String, dynamic>? total;

  static DiscountPreview fromResult(
    String code,
    String cartKey,
    CartCheckoutResult r,
  ) => DiscountPreview(
    code: code,
    cartKey: cartKey,
    applicable: r.discount?.applicable ?? false,
    subtotal: r.subtotal,
    total: r.total,
  );

  /// The saving, formatted like "A$119.96", or null when it can't be worked
  /// out (missing amounts or different currencies) or is zero.
  String? get savingLabel {
    final s = _amount(subtotal);
    final t = _amount(total);
    if (s == null || t == null) return null;
    if (subtotal!['currencyCode'] != total!['currencyCode']) return null;
    final saving = s - t;
    if (saving <= 0.004) return null;
    return formatMoney(saving, '${subtotal!['currencyCode']}');
  }

  String? get totalLabel {
    final t = _amount(total);
    return t == null ? null : formatMoney(t, '${total!['currencyCode']}');
  }

  static double? _amount(Map<String, dynamic>? m) =>
      m == null ? null : double.tryParse('${m['amount']}');
}

/// The cart's identity for pricing: every design and its quantity.
String cartSignature(Iterable<({String id, int quantity})> lines) {
  final parts = [for (final l in lines) '${l.id}x${l.quantity}']..sort();
  return parts.join(',');
}

/// "A$12.50", "£3.00", "NZ$1.00"; other currencies as "12.50 EUR".
String formatMoney(double amount, String currency) {
  final v = amount.toStringAsFixed(2);
  return switch (currency) {
    'AUD' => 'A\$$v',
    'NZD' => 'NZ\$$v',
    'USD' => 'US\$$v',
    'CAD' => 'CA\$$v',
    'GBP' => '£$v',
    'EUR' => '€$v',
    _ => '$v $currency',
  };
}

/// Normalises what the buyer typed: trimmed, inner spaces removed, upper case
/// (Shopify matches codes case-insensitively). Empty means none.
String? normaliseDiscountCode(String raw) {
  final c = raw.replaceAll(RegExp(r'\s+'), '').toUpperCase();
  return c.isEmpty ? null : c;
}

/// Asks for a code. Returns the normalised code, or null when cancelled.
Future<String?> askDiscountCode(BuildContext context, {String? initial}) {
  final controller = TextEditingController(text: initial ?? '');
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) {
      void submit() {
        final c = normaliseDiscountCode(controller.text);
        if (c != null) Navigator.of(ctx).pop(c);
      }

      return Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 + MediaQuery.viewInsetsOf(ctx).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Discount code', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(
              key: const Key('cart-discount-field'),
              controller: controller,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => submit(),
              decoration: const InputDecoration(
                hintText: 'Enter code',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('cart-discount-apply'),
              onPressed: submit,
              child: const Text('Apply'),
            ),
          ],
        ),
      );
    },
  );
}
