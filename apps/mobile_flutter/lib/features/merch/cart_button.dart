import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'merch_cart_screen.dart' show merchCartCountProvider;

/// The cart icon for an app bar (M265), with the number of items waiting in
/// the cart.
class CartButton extends ConsumerWidget {
  const CartButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(merchCartCountProvider);
    return IconButton(
      tooltip:
          count == 0 ? 'Cart' : 'Cart, $count ${count == 1 ? 'item' : 'items'}',
      onPressed: onPressed,
      icon: Badge(
        isLabelVisible: count > 0,
        label: Text('$count'),
        child: const Icon(Icons.shopping_bag_outlined),
      ),
    );
  }
}
