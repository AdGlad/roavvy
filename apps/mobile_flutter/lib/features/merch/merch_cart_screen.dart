import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/commerce/commerce_flag.dart';
import '../../core/providers.dart';
import 'checkout_browser.dart';
import 'checkout_order_watch.dart';
import 'merch_cart_item.dart';
import 'merch_cart_item_card.dart';
import 'merch_cart_repository.dart';
import 'merch_order_confirmation_screen.dart';
import 'merch_post_purchase_screen.dart';
import 'merch_variant_lookup.dart';
import '../../core/env/app_env.dart';

// ── Providers ─────────────────────────────────────────────────────────────────

/// Real-time stream of active (non-purchased) cart items for the current user (M120).
/// Uses a Firestore snapshot stream so the cart updates automatically when items
/// are added or updated (e.g. after createMerchCart completes).
final merchCartProvider = StreamProvider<List<MerchCartItem>>((ref) {
  // No cart listener at all in a commerce-off session (ADR-180, M187).
  if (!ref.watch(commerceEnabledProvider)) {
    return Stream.value(const <MerchCartItem>[]);
  }
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const <MerchCartItem>[]);
  return MerchCartRepository(FirebaseFirestore.instance).watchActive(uid);
});

/// Count of active cart items — used for the nav-bar badge (M120).
final merchCartCountProvider = Provider<int>((ref) {
  return ref.watch(merchCartProvider).valueOrNull?.length ?? 0;
});

// ── Screen ────────────────────────────────────────────────────────────────────

/// Displays in-progress and saved merch designs for the current user.
///
/// Entry points: profile screen tile, merch confirmation screen.
class MerchCartScreen extends ConsumerWidget {
  const MerchCartScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(currentUidProvider);

    if (uid == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Your Cart')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: Text(
              'Sign in to view your saved designs.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    final cartAsync = ref.watch(merchCartProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Your Cart')),
      body: cartAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not load cart: $e')),
        data: (items) {
          if (items.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'No designs saved yet.\n\nCreate your first shirt from an achievement '
                  'or a Memory Pulse — it takes less than a minute.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.only(bottom: 16),
            itemCount: items.length,
            itemBuilder:
                (context, i) => MerchCartItemCard(
                  item: items[i],
                  uid: uid,
                  // M269: no checkout until Printful's mockup is in.
                  onCheckout:
                      canCheckOut(items[i])
                          ? () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder:
                                  (_) => CartItemCheckoutScreen(item: items[i]),
                            ),
                          )
                          : null,
                ),
          );
        },
      ),
    );
  }
}

/// Whether [item] can go to checkout (M269): ready, with a checkout link,
/// and Printful's official mockup received.
bool canCheckOut(MerchCartItem item) =>
    (item.status == MerchCartItemStatus.mockupReady ||
        item.status == MerchCartItemStatus.checkoutStarted) &&
    (item.frontMockupUrl?.isNotEmpty ?? false);

/// Opens the checkout page; true when it opened. Tests inject a fake.
typedef CheckoutLauncher = Future<bool> Function(Uri uri);

Future<bool> _openInApp(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.inAppBrowserView);

// ── Cart item checkout screen ─────────────────────────────────────────────────

/// Minimal screen that shows the saved cart item and launches checkout.
///
/// Reached by tapping a `mockupReady` cart item.
class CartItemCheckoutScreen extends ConsumerStatefulWidget {
  const CartItemCheckoutScreen({
    super.key,
    required this.item,
    this.firestore,
    this.launch = _openInApp,
    this.paymentWait = const Duration(minutes: 10),
    this.printWait = const Duration(seconds: 90),
  });

  final MerchCartItem item;

  /// Defaults to [FirebaseFirestore.instance]; tests pass a fake.
  final FirebaseFirestore? firestore;
  final CheckoutLauncher launch;

  /// How long to wait for the payment, then for Printful (M269).
  final Duration paymentWait;
  final Duration printWait;

  @override
  ConsumerState<CartItemCheckoutScreen> createState() =>
      _CartItemCheckoutScreenState();
}

class _CartItemCheckoutScreenState
    extends ConsumerState<CartItemCheckoutScreen> {
  bool _confirmed = false;

  /// Null while reviewing; otherwise where the checkout has got to (M269).
  CheckoutStage? _stage;
  StreamSubscription<CheckoutStage>? _watch;

  FirebaseFirestore get _db => widget.firestore ?? FirebaseFirestore.instance;
  MerchCartRepository get _repo => MerchCartRepository(_db);

  @override
  void initState() {
    super.initState();
    // A returning `checkoutStarted` item means a previous checkout was
    // abandoned (purchased items are filtered out of the cart). Recover it:
    // pre-confirm so "Proceed to Checkout" is enabled without forcing the user
    // to re-tick the confirmation box, and revert the stuck status back to
    // `mockupReady` so the item is not stranded forever (M194).
    if (widget.item.status == MerchCartItemStatus.checkoutStarted) {
      _confirmed = true;
      final uid = ref.read(currentUidProvider);
      if (uid != null) {
        _repo
            .markCheckoutAbandoned(uid, widget.item.id)
            .catchError((e) => debugPrint('[cart] markCheckoutAbandoned: $e'));
      }
    }
  }

  @override
  void dispose() {
    _watch?.cancel();
    super.dispose();
  }

  Uri? _checkoutUri(MerchCartItem item) {
    final url = item.checkoutUrl;
    if (url == null) return null;
    final base = Uri.parse(url);
    return base.replace(
      queryParameters: {
        ...base.queryParameters,
        'return_to': '${AppEnv.current.urlScheme}://return',
      },
    );
  }

  Future<void> _launchCheckout(MerchCartItem item) async {
    final uri = _checkoutUri(item);
    final uid = ref.read(currentUidProvider);
    if (uri == null || uid == null) return;
    setState(() => _stage = CheckoutStage.awaitingPayment);
    _repo
        .markCheckoutStarted(uid, item.id)
        .catchError((e) => debugPrint('[cart] markCheckoutStarted: $e'));
    final launched = await widget.launch(uri);
    if (!mounted) return;
    if (!launched) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Could not open checkout')));
      await _abandon(quiet: true);
      return;
    }
    // Follow the order: paid in Shopify, then accepted by Printful.
    await _watch?.cancel();
    _watch = CheckoutOrderWatch(
      firestore: _db,
      uid: uid,
      itemId: item.id,
      configId: item.merchConfigId,
      paymentWait: widget.paymentWait,
      printWait: widget.printWait,
    ).watch().listen(_onStage);
  }

  Future<void> _reopen(MerchCartItem item) async {
    final uri = _checkoutUri(item);
    if (uri == null) return;
    final ok = await widget.launch(uri);
    if (!ok && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Could not open checkout')));
    }
    // After "we didn't see a payment", watch again.
    if (ok && _stage == CheckoutStage.paymentNotSeen && mounted) {
      final uid = ref.read(currentUidProvider);
      if (uid == null) return;
      setState(() => _stage = CheckoutStage.awaitingPayment);
      await _watch?.cancel();
      _watch = CheckoutOrderWatch(
        firestore: _db,
        uid: uid,
        itemId: item.id,
        configId: item.merchConfigId,
        paymentWait: widget.paymentWait,
        printWait: widget.printWait,
      ).watch().listen(_onStage);
    }
  }

  Future<void> _onStage(CheckoutStage stage) async {
    if (!mounted) return;
    setState(() => _stage = stage);
    if (stage == CheckoutStage.sendingToPrint) {
      // Paid: bring the traveller back from Shopify's page into the app.
      await closeCheckoutBrowser();
    }
    if (stage == CheckoutStage.submitted && mounted) {
      final item = widget.item;
      final product = item.isTshirt ? MerchProduct.tshirt : MerchProduct.poster;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder:
              (_) => MerchPostPurchaseScreen(
                product: product,
                countryCount: item.selectedCountryCodes.length,
                frontMockupUrl: item.frontMockupUrl,
                designTitle: item.title,
              ),
        ),
      );
    }
  }

  /// The traveller didn't finish paying: stop waiting, put the item back
  /// in the cart as ready, and say no order was placed.
  Future<void> _abandon({bool quiet = false}) async {
    // Paid after all (the confirmation was on its way)? Then don't undo it.
    final uid0 = ref.read(currentUidProvider);
    if (uid0 != null) {
      try {
        final snap =
            await _db
                .collection('users')
                .doc(uid0)
                .collection('cartItems')
                .doc(widget.item.id)
                .get();
        if (snap.data()?['status'] == 'purchased') {
          if (mounted) setState(() => _stage = CheckoutStage.sendingToPrint);
          return;
        }
      } catch (_) {}
    }
    // The screen goes back first; clean-up runs behind it.
    final watch = _watch;
    _watch = null;
    if (!mounted) return;
    setState(() => _stage = null);
    unawaited(watch?.cancel());
    final uid = ref.read(currentUidProvider);
    if (uid != null) {
      _repo
          .markCheckoutAbandoned(uid, widget.item.id)
          .catchError((e) => debugPrint('[cart] markCheckoutAbandoned: $e'));
    }
    unawaited(closeCheckoutBrowser());
    if (!quiet) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          key: Key('checkout-abandoned'),
          content: Text(
            'No order was placed. Your shirt is still in your cart.',
          ),
        ),
      );
    }
  }

  Widget _status(
    ThemeData theme,
    MerchCartItem item, {
    required Widget icon,
    required String title,
    required String body,
    List<Widget> actions = const [],
  }) => Scaffold(
    body: SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: icon),
              const SizedBox(height: 24),
              Text(
                title,
                key: const Key('checkout-status-title'),
                style: theme.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                body,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              if (actions.isNotEmpty) const SizedBox(height: 28),
              ...actions,
            ],
          ),
        ),
      ),
    ),
  );

  void _home() => Navigator.of(context).popUntil((route) => route.isFirst);

  Widget? _stageScreen(ThemeData theme, MerchCartItem item) {
    const spinner = SizedBox(
      width: 36,
      height: 36,
      child: CircularProgressIndicator(),
    );
    Icon icon(IconData i, Color c) => Icon(i, size: 48, color: c);
    switch (_stage) {
      case null:
        return null;
      case CheckoutStage.awaitingPayment:
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _abandon();
          },
          child: _status(
            theme,
            item,
            icon: spinner,
            title: 'Finish paying in the checkout',
            body:
                "We'll confirm your order here as soon as the payment goes "
                'through.',
            actions: [
              FilledButton(
                key: const Key('checkout-reopen'),
                onPressed: () => _reopen(item),
                child: const Text('Back to checkout'),
              ),
              const SizedBox(height: 8),
              TextButton(
                key: const Key('checkout-abandon'),
                onPressed: _abandon,
                child: const Text("I didn't finish – back to my cart"),
              ),
            ],
          ),
        );
      case CheckoutStage.sendingToPrint:
        return PopScope(
          canPop: false,
          child: _status(
            theme,
            item,
            icon: spinner,
            title: 'Payment received',
            body: 'Sending your shirt to print…',
          ),
        );
      case CheckoutStage.submitted:
        return _status(
          theme,
          item,
          icon: icon(Icons.check_circle_rounded, theme.colorScheme.primary),
          title: 'Order placed',
          body: 'Your shirt is on its way to print.',
        );
      case CheckoutStage.printFailed:
        return _status(
          theme,
          item,
          icon: icon(Icons.error_outline, theme.colorScheme.error),
          title: "Paid, but your shirt didn't reach the printer",
          body:
              "Your payment went through, but we couldn't send your shirt to "
              "print. Please don't order again: reply to your order "
              "confirmation email and we'll sort it out.",
          actions: [
            FilledButton(onPressed: _home, child: const Text('Back to Roavvy')),
          ],
        );
      case CheckoutStage.printUnconfirmed:
        return _status(
          theme,
          item,
          icon: icon(Icons.schedule, theme.colorScheme.primary),
          title: 'Payment received',
          body:
              "Your order is still being sent to print. You'll get an email "
              "when it's confirmed, and it will show in My orders.",
          actions: [FilledButton(onPressed: _home, child: const Text('Done'))],
        );
      case CheckoutStage.paymentNotSeen:
        return _status(
          theme,
          item,
          icon: icon(Icons.info_outline, theme.colorScheme.onSurfaceVariant),
          title: "We haven't received your order",
          body:
              "If you paid, you'll get an email from the store and the order "
              'will show in My orders. If not, your shirt is still in your '
              'cart.',
          actions: [
            FilledButton(
              key: const Key('checkout-reopen'),
              onPressed: () => _reopen(item),
              child: const Text('Back to checkout'),
            ),
            const SizedBox(height: 8),
            TextButton(
              key: const Key('checkout-abandon'),
              onPressed: () async {
                await _abandon(quiet: true);
                if (mounted) Navigator.of(context).pop();
              },
              child: const Text('Back to my cart'),
            ),
          ],
        );
    }
  }

  static String _positionLabel(String position) => switch (position) {
    'center' => 'Centre',
    'left_chest' => 'Left Chest',
    'right_chest' => 'Right Chest',
    'upper_back' => 'Upper Back',
    'back_neck' => 'Back Neck',
    _ => 'None',
  };

  @override
  Widget build(BuildContext context) {
    // M265: follow the live item, so Printful's mockup appears here when it
    // arrives instead of staying on the copy this screen was opened with.
    final item =
        ref
            .watch(merchCartProvider)
            .whenOrNull(
              data:
                  (items) =>
                      items.where((i) => i.id == widget.item.id).firstOrNull,
            ) ??
        widget.item;
    final theme = Theme.of(context);
    final hasMockup = item.frontMockupUrl?.isNotEmpty ?? false;
    final canCheckout = item.checkoutUrl != null && hasMockup;

    final stageScreen = _stageScreen(theme, item);
    if (stageScreen != null) return stageScreen;

    return Scaffold(
      appBar: AppBar(title: const Text('Continue to Checkout')),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Mockup preview — pinch to zoom up to 4×
                  if (item.frontMockupUrl != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        key: const Key('checkout-mockup-backdrop'),
                        // M269: the cart's backdrop, so a black shirt reads.
                        color: cartMockupBackdrop(item.colour),
                        child: AspectRatio(
                          aspectRatio: 3 / 4,
                          child: InteractiveViewer(
                            panEnabled: false,
                            minScale: 1.0,
                            maxScale: 4.0,
                            child: Image.network(
                              item.frontMockupUrl!,
                              fit: BoxFit.contain,
                              errorBuilder:
                                  (_, __, ___) => const Center(
                                    child: Icon(Icons.broken_image_outlined),
                                  ),
                              loadingBuilder:
                                  (_, child, p) =>
                                      p == null
                                          ? child
                                          : const Center(
                                            child: CircularProgressIndicator(),
                                          ),
                            ),
                          ),
                        ),
                      ),
                    )
                  else
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: MockupWaiting(
                        addedAt: item.createdAt,
                        itemId: item.id,
                        height: 260,
                        backdrop: cartMockupBackdrop(item.colour),
                        orElse: Container(
                          height: 200,
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Center(
                            child: Icon(
                              Icons.dry_cleaning_outlined,
                              size: 64,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 20),
                  // Order summary
                  Card.outlined(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Order Details',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 12),
                          if (item.isTshirt) ...[
                            _Row(label: 'Colour', value: item.colour),
                            const SizedBox(height: 8),
                            _Row(label: 'Size', value: item.size),
                            const SizedBox(height: 8),
                            _Row(
                              label: 'Front print',
                              value: _positionLabel(item.frontPosition),
                            ),
                            const SizedBox(height: 8),
                            _Row(
                              label: 'Back print',
                              value: _positionLabel(item.backPosition),
                            ),
                          ] else
                            _Row(label: 'Size', value: item.size),
                          const SizedBox(height: 8),
                          _Row(
                            label: 'Countries',
                            value: '${item.selectedCountryCodes.length}',
                          ),
                          const SizedBox(height: 8),
                          // M270: the address decides it, in Shopify.
                          const _Row(
                            label: 'Shipping',
                            value: 'Calculated at checkout',
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  CheckboxListTile(
                    value: _confirmed,
                    onChanged: (v) => setState(() => _confirmed = v ?? false),
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text(
                      "I'm happy with my design and ready to order.",
                    ),
                  ),
                  const SizedBox(height: 16),
                  const MerchCustomProductWarning(),
                ],
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!hasMockup && item.checkoutUrl != null) ...[
                    Text(
                      key: const Key('checkout-waiting-mockup'),
                      'Checkout opens as soon as the official Printful '
                      'preview is ready.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                  ] else if (!canCheckout) ...[
                    Text(
                      "This design isn't ready for checkout yet. "
                      'Please regenerate it from your cart and try again.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                  ],
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Go Back'),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed:
                              (_confirmed && canCheckout)
                                  ? () => _launchCheckout(item)
                                  : null,
                          child: const Text('Proceed to Checkout'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        SizedBox(
          width: 88,
          child: Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Text(
          value,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
