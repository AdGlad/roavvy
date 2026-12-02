// M234 — the mark-free add-on's price, and the tee price with it.
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/merch/shopify_pricing_repository.dart';

void main() {
  test(
    'dev: the add-on is sold; the tee price adds it when the mark is removed',
    () {
      final p = MerchPrices.fromJson({
        'tshirtPrice': {'amount': '39.0', 'currencyCode': 'AUD'},
        'posterPrice': null,
        'markFreePrice': {'amount': '5.0', 'currencyCode': 'AUD'},
      });
      expect(p.markFreeAvailable, isTrue);
      expect(p.markFreeSurcharge, '+AU\$5.00');
      expect(p.teePrice(markFree: false), 'AU\$39.00');
      expect(p.teePrice(markFree: true), 'AU\$44.00');
    },
  );

  test('prod (no add-on product yet): the mark cannot be removed', () {
    final p = MerchPrices.fromJson({
      'tshirtPrice': {'amount': '39.0', 'currencyCode': 'AUD'},
      'posterPrice': null,
      'markFreePrice': null,
    });
    expect(p.markFreeAvailable, isFalse);
    expect(p.markFreeSurcharge, isNull);
    expect(p.teePrice(markFree: false), 'AU\$39.00');
    // Never a guessed total.
    expect(p.teePrice(markFree: true), isNull);
  });

  test('an older backend without the field reads as unavailable', () {
    final p = MerchPrices.fromJson({
      'tshirtPrice': {'amount': '39.0', 'currencyCode': 'AUD'},
    });
    expect(p.markFreeAvailable, isFalse);
    expect(MerchPrices.unknown.markFreeAvailable, isFalse);
  });

  test('different currencies are never added together', () {
    final p = MerchPrices.fromJson({
      'tshirtPrice': {'amount': '39.0', 'currencyCode': 'AUD'},
      'markFreePrice': {'amount': '5.0', 'currencyCode': 'USD'},
    });
    expect(p.teePrice(markFree: true), isNull);
  });
}
