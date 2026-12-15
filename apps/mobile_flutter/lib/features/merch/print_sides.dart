// M298 / M299 (ADR-192): how many sides a design prints, for its price.
//
// The same rule as the server's `sidesOf` (apps/functions/src/pricing):
// `both` when the front AND the back print, otherwise `one`. The Roavvy
// mark never counts — neither the outside label of a front-only tee nor the
// mark drawn into a back that prints anyway.
//
// The app only shows prices; Shopify charges what the server picked from the
// stored print files.

import 'package:design_studio/design_studio.dart' show PrintLayout;

import 'merch_cart_item.dart';

/// One printed side or two: the price ladder's step (+A$10 for the second).
enum PrintSides {
  one,
  both;

  /// "Front & back" or "One side".
  String get label => this == both ? 'Front & back' : 'One side';
}

/// `both` only when [front] and [back] both print.
PrintSides printSidesOf({required bool front, required bool back}) =>
    front && back ? PrintSides.both : PrintSides.one;

/// The sides of a tee layout: a side prints when it has a zone. The mark
/// ([PrintLayout.brandMark]) never makes a back print.
PrintSides printSidesOfLayout(PrintLayout layout) =>
    printSidesOf(front: layout.front != null, back: layout.back != null);

/// The sides of a cart line: each face's position is `'none'` when it prints
/// nothing (studio_v2_cart_service writes them from the print files).
PrintSides printSidesOfCartItem(MerchCartItem item) => printSidesOf(
  front: _prints(item.frontPosition),
  back: _prints(item.backPosition),
);

bool _prints(String position) => position.isNotEmpty && position != 'none';
