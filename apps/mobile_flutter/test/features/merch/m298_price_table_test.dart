// M298 / M299 (ADR-192): the price table from getMerchPrices, the price of
// exactly one shirt, and the sides rule shared with the server.
import 'package:design_studio/design_studio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/merch/merch_cart_item.dart';
import 'package:mobile_flutter/features/merch/merch_cart_screen.dart';
import 'package:mobile_flutter/features/merch/print_sides.dart';
import 'package:mobile_flutter/features/merch/shopify_pricing_repository.dart';

/// What a current server returns for an Australian buyer (pricing.json).
Map<String, dynamic> pricingResponse() {
  Map<String, String> band(List<String> sizes, String low, String high) => {
    for (final s in sizes) s: s == '2XL' ? high : low,
  };
  const tee = ['S', 'M', 'L', 'XL', '2XL'];
  const women = ['XS', 'S', 'M', 'L', 'XL', '2XL'];
  return {
    'tshirtPrice': {'amount': '49.99', 'currencyCode': 'AUD'},
    'posterPrice': null,
    'markFreePrice': {'amount': '5.0', 'currencyCode': 'AUD'},
    'tankPrice': {'amount': '49.99', 'currencyCode': 'AUD'},
    'ribPrice': {'amount': '59.99', 'currencyCode': 'AUD'},
    'currency': 'AUD',
    'garments': {
      'tee': {
        'one': band(tee, '39.99', '44.99'),
        'both': band(tee, '49.99', '54.99'),
      },
      'tank': {
        'one': band(women, '39.99', '44.99'),
        'both': band(women, '49.99', '54.99'),
      },
      'rib': {
        'one': band(women, '49.99', '54.99'),
        'both': band(women, '59.99', '64.99'),
      },
    },
    'markFree': '5.0',
  };
}

MerchCartItem cartItem({
  String productType = 'tshirt',
  String size = 'L',
  String front = 'center',
  String back = 'none',
  bool markFree = false,
  int quantity = 1,
}) => MerchCartItem(
  id: 'i-$productType-$size-$front-$back',
  status: MerchCartItemStatus.mockupReady,
  productType: productType,
  variantId: 'gid://shopify/ProductVariant/1',
  templateType: 'grid',
  colour: 'Black',
  size: size,
  frontPosition: front,
  backPosition: back,
  selectedCountryCodes: const ['JP'],
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  quantity: quantity,
  markFree: markFree,
);

void main() {
  group('sides: the server rule (pricing.sidesOf)', () {
    test('a cart line: both only when front AND back print', () {
      expect(printSidesOfCartItem(cartItem()), PrintSides.one);
      expect(
        printSidesOfCartItem(cartItem(front: 'none', back: 'center')),
        PrintSides.one,
      );
      expect(
        printSidesOfCartItem(cartItem(front: 'left_chest', back: 'center')),
        PrintSides.both,
      );
    });

    test('a layout: the mark (label or on the back) never counts', () {
      const chest = ZonePrint(PrintZone.leftChest);
      const back = ZonePrint(PrintZone.fullBack);
      // Front only: the mark prints as the outside label — still one side.
      expect(
        printSidesOfLayout(const PrintLayout(front: chest)),
        PrintSides.one,
      );
      expect(
        printSidesOfLayout(const PrintLayout(front: chest, brandMark: false)),
        PrintSides.one,
      );
      expect(printSidesOfLayout(const PrintLayout(back: back)), PrintSides.one);
      expect(
        printSidesOfLayout(const PrintLayout(front: chest, back: back)),
        PrintSides.both,
      );
    });
  });

  group('MerchPrices: the table', () {
    final p = MerchPrices.fromJson(pricingResponse());

    test('parses garment × sides × size in the buyer currency', () {
      expect(p.currency, 'AUD');
      expect(p.hasTableFor('tshirt'), isTrue);
      expect(p.hasTableFor('rib_tank'), isTrue);
      expect(p.markFreeAmount, 5.0);
      expect(p.priceFor('tshirt', size: 'L'), 'AU\$39.99');
      expect(
        p.priceFor('tshirt', size: 'L', sides: PrintSides.both),
        'AU\$49.99',
      );
      expect(p.priceFor('tshirt', size: '2XL'), 'AU\$44.99');
      expect(
        p.priceFor('tshirt', size: '2XL', sides: PrintSides.both),
        'AU\$54.99',
      );
      expect(p.priceFor('tshirt', size: 'M', markFree: true), 'AU\$44.99');
      expect(
        p.priceFor('rib_tank', size: 'XS', sides: PrintSides.both),
        'AU\$59.99',
      );
      expect(p.priceFor('tank', size: 'XS'), 'AU\$39.99');
    });

    test('no size chosen yet: the cheapest size', () {
      expect(p.priceFor('tshirt'), 'AU\$39.99');
      expect(p.priceFor('tshirt', sides: PrintSides.both), 'AU\$49.99');
    });

    test('a size the table lacks is unknown, never guessed', () {
      expect(p.priceFor('tshirt', size: 'XS'), isNull);
    });

    test('deltas: back print, dearer sizes, the mark', () {
      expect(p.backPrintDelta('tshirt', size: 'L'), closeTo(10, 1e-9));
      expect(p.backPrintDelta('tshirt', size: '2XL'), closeTo(10, 1e-9));
      final sizes = p.sizeDeltas('tshirt');
      expect(sizes.keys, ['2XL']);
      expect(sizes['2XL'], closeTo(5, 1e-9));
      expect(MerchPrices.formatDelta(10, 'AUD'), '+AU\$10.00');
      expect(MerchPrices.formatDelta(-10, 'AUD'), 'Save AU\$10.00');
      expect(p.markFreeSurcharge, '+AU\$5.00');
    });

    test("what's included adds up to the price", () {
      final b =
          p.breakdownFor(
            'tshirt',
            size: '2XL',
            sides: PrintSides.both,
            markFree: true,
          )!;
      expect(b.base, closeTo(39.99, 1e-9));
      expect(b.backPrint, closeTo(10, 1e-9));
      expect(b.sizeExtra, closeTo(5, 1e-9));
      expect(b.markFree, 5.0);
      expect(MerchPrices.formatAmount(b.total, b.currency), 'AU\$59.99');

      final one = p.breakdownFor('tshirt', size: 'L')!;
      expect(one.backPrint, isNull);
      expect(one.sizeExtra, closeTo(0, 1e-9));
      expect(one.markFree, isNull);
      expect(MerchPrices.formatAmount(one.total, one.currency), 'AU\$39.99');
    });
  });

  group('MerchPrices: an older server (no table)', () {
    final p = MerchPrices.fromJson({
      'tshirtPrice': {'amount': '39.0', 'currencyCode': 'AUD'},
      'markFreePrice': {'amount': '5.0', 'currencyCode': 'AUD'},
      'ribPrice': {'amount': '45.0', 'currencyCode': 'AUD'},
    });

    test('falls back to the single price, sides and size ignored', () {
      expect(p.hasTableFor('tshirt'), isFalse);
      expect(p.currency, isNull);
      expect(
        p.priceFor('tshirt', size: '2XL', sides: PrintSides.both),
        'AU\$39.00',
      );
      expect(p.priceFor('tshirt', markFree: true), 'AU\$44.00');
      expect(p.priceFor('rib_tank', size: 'XS'), 'AU\$45.00');
      expect(p.priceFor('tank'), isNull);
    });

    test('no option deltas or breakdown', () {
      expect(p.backPrintDelta('tshirt'), isNull);
      expect(p.sizeDeltas('tshirt'), isEmpty);
      expect(p.breakdownFor('tshirt'), isNull);
      expect(p.markFreeSurcharge, '+AU\$5.00');
    });
  });

  group('M299: cart lines and subtotal', () {
    final p = MerchPrices.fromJson(pricingResponse());

    test('the acceptance cart totals A\$159.97', () {
      final items = [
        cartItem(size: 'L'),
        cartItem(size: '2XL', front: 'left_chest', back: 'center'),
        cartItem(
          productType: 'rib_tank',
          size: 'M',
          front: 'center',
          back: 'center',
          markFree: true,
        ),
      ];
      expect(items.map((i) => cartLinePrice(p, i)), [
        'AU\$39.99',
        'AU\$54.99',
        'AU\$64.99',
      ]);
      expect(cartSubtotal(p, items), 'AU\$159.97');
    });

    test('a line is its unit price × quantity', () {
      final i = cartItem(back: 'center', quantity: 3);
      expect(cartLinePrice(p, i), 'AU\$149.97');
      expect(cartSubtotal(p, [i]), 'AU\$149.97');
    });
  });
}
