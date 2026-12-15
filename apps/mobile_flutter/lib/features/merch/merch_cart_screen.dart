import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/commerce/commerce_flag.dart';
import '../../core/env/app_env.dart';
import '../../core/providers.dart';
import 'cart_checkout_service.dart';
import 'cart_discount.dart';
import 'checkout_browser.dart';
import 'checkout_order_watch.dart';
import 'merch_cart_item.dart';
import 'merch_cart_item_card.dart';
import 'merch_cart_repository.dart';
import 'merch_order_confirmation_screen.dart' show MerchCustomProductWarning;
import 'merch_post_purchase_screen.dart';
import 'merch_variant_lookup.dart';
import 'shipping_quote.dart' show shipToCountryProvider;
import 'shopify_pricing_repository.dart';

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

/// Count of designs in the cart — the nav-bar badge (M120) and the 10-item
/// limit (M278). Failed items sit apart and don't count.
final merchCartCountProvider = Provider<int>((ref) {
  final items = ref.watch(merchCartProvider).valueOrNull ?? const [];
  return items.where((i) => i.status != MerchCartItemStatus.failed).length;
});

/// Whether [item] can go to checkout (M269): ready, with Printful's official
/// mockup received.
bool canCheckOut(MerchCartItem item) =>
    (item.status == MerchCartItemStatus.mockupReady ||
        item.status == MerchCartItemStatus.checkoutStarted) &&
    (item.frontMockupUrl?.isNotEmpty ?? false);

/// Opens the checkout page; true when it opened. Tests inject a fake.
typedef CheckoutLauncher = Future<bool> Function(Uri uri);

Future<bool> _openInApp(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.inAppBrowserView);

// ── Prices (M278) ─────────────────────────────────────────────────────────────

/// One of [item], from `getMerchPrices`: the garment's price plus the
/// mark-free add-on when the mark was removed. Null when unknown.
Map<String, dynamic>? cartUnitMoney(MerchPrices prices, MerchCartItem item) {
  final base = switch (item.productType) {
    'tank' => prices.tankMoney,
    'rib_tank' => prices.ribMoney,
    _ => prices.tshirtMoney,
  };
  final amount = _amount(base);
  if (base == null || amount == null) return null;
  var total = amount;
  if (item.markFree) {
    final extra = _amount(prices.markFreeMoney);
    if (extra == null ||
        prices.markFreeMoney?['currencyCode'] != base['currencyCode']) {
      return null;
    }
    total += extra;
  }
  return {'amount': total, 'currencyCode': base['currencyCode']};
}

double? _amount(Map<String, dynamic>? m) =>
    double.tryParse(m?['amount']?.toString() ?? '');

/// The line price, unit × quantity, formatted; null when unknown.
String? cartLinePrice(MerchPrices prices, MerchCartItem item) {
  final unit = cartUnitMoney(prices, item);
  if (unit == null) return null;
  return MerchPrices.formatMoney({
    'amount': ((unit['amount'] as double) * item.quantity).toStringAsFixed(2),
    'currencyCode': unit['currencyCode'],
  });
}

/// Σ unit × quantity over [items], formatted; null when any price is unknown
/// or the currencies differ — never a guessed total.
String? cartSubtotal(MerchPrices prices, List<MerchCartItem> items) {
  if (items.isEmpty) return null;
  double sum = 0;
  String? currency;
  for (final i in items) {
    final unit = cartUnitMoney(prices, i);
    if (unit == null) return null;
    currency ??= unit['currencyCode'] as String?;
    if (unit['currencyCode'] != currency) return null;
    sum += (unit['amount'] as double) * i.quantity;
  }
  return MerchPrices.formatMoney({
    'amount': sum.toStringAsFixed(2),
    'currencyCode': currency,
  });
}

/// Units in [items] (quantities added up).
int cartUnits(Iterable<MerchCartItem> items) =>
    items.fold(0, (n, i) => n + i.quantity);

String _itemsLabel(int n) => '$n ${n == 1 ? 'item' : 'items'}';

String _cartTitle(MerchCartItem i) {
  final t = i.title;
  if (t != null && t.isNotEmpty) return t;
  return cartGarmentLabel(i.productType);
}

// ── Screen ────────────────────────────────────────────────────────────────────

/// The cart (M278): every design with its quantity, a subtotal, one
/// **Checkout** for everything (M279) and **Continue shopping**.
///
/// Entry points: CommerceEntry.openCart, the shop's cart icon.
class MerchCartScreen extends ConsumerStatefulWidget {
  const MerchCartScreen({
    super.key,
    this.firestore,
    this.launch = _openInApp,
    this.checkoutService,
    this.onContinueShopping,
    this.paymentWait = const Duration(minutes: 10),
    this.printWait = const Duration(seconds: 90),
    this.browserOpen = isCheckoutBrowserOpen,
    this.browserClosedGrace = const Duration(seconds: 20),
  });

  /// Defaults to [FirebaseFirestore.instance]; tests pass a fake.
  final FirebaseFirestore? firestore;
  final CheckoutLauncher launch;

  /// Defaults to the real `createCartCheckout`; tests pass a fake.
  final CartCheckoutService? checkoutService;

  /// "Continue shopping" and the empty cart's "Design a tee": to Tees
  /// (CommerceEntry passes it). Null just goes back.
  final void Function(BuildContext context)? onContinueShopping;

  /// How long to wait for the payment, then for Printful (M269).
  final Duration paymentWait;
  final Duration printWait;

  /// M294: whether the checkout browser is still open (null: can't tell).
  final CheckoutBrowserOpen browserOpen;

  /// After the browser closes without an order, how long to wait for the
  /// order confirmation before taking the traveller back to the cart.
  final Duration browserClosedGrace;

  @override
  ConsumerState<MerchCartScreen> createState() => _MerchCartScreenState();
}

/// The checkout in progress: one session, the items it covers.
class _Session {
  const _Session(this.id, this.uri, this.items);

  final String id;
  final Uri uri;
  final List<MerchCartItem> items;
}

class _MerchCartScreenState extends ConsumerState<MerchCartScreen> {
  /// Config ids the server said aren't ready (M279), highlighted.
  Set<String> _notReady = const {};
  bool _busy = false;
  bool _recovered = false;

  _Session? _session;

  /// M293: the last price preview for the entered code, and its state.
  DiscountPreview? _preview;
  bool _checkingCode = false;

  /// The cart a preview last failed for, so a failure isn't retried in a loop.
  String? _previewFailedKey;

  /// Null while shopping; otherwise where the checkout has got to (M269).
  CheckoutProgress? _progress;
  StreamSubscription<CheckoutProgress>? _watch;

  /// M294: polls whether the checkout browser is open while waiting to pay,
  /// and the grace period once it has closed.
  Timer? _browserPoll;
  Timer? _closedGrace;
  bool _browserClosed = false;

  FirebaseFirestore get _db => widget.firestore ?? FirebaseFirestore.instance;
  MerchCartRepository get _repo => MerchCartRepository(_db);
  CartCheckoutService get _service =>
      widget.checkoutService ?? CartCheckoutService();

  @override
  void dispose() {
    _stopBrowserWatch();
    _watch?.cancel();
    super.dispose();
  }

  void _snack(String text, {Key? key, SnackBarAction? action, Duration? d}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          key: key,
          content: Text(text),
          action: action,
          duration: d ?? const Duration(seconds: 4),
        ),
      );
  }

  void _continueShopping() {
    final go = widget.onContinueShopping;
    if (go != null) {
      go(context);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  /// A `checkoutStarted` item with no checkout running here was abandoned
  /// earlier (M194, M279): put it back to ready, once per visit.
  void _recoverStale(String uid, List<MerchCartItem> items) {
    if (_recovered || _session != null) return;
    _recovered = true;
    final stale = [
      for (final i in items)
        if (i.status == MerchCartItemStatus.checkoutStarted) i.id,
    ];
    if (stale.isEmpty) return;
    try {
      _repo
          .markAllCheckoutAbandoned(uid, stale)
          .catchError((Object e) => debugPrint('[cart] recover: $e'));
    } catch (e) {
      debugPrint('[cart] recover: $e');
    }
  }

  // ── Quantity and remove (M278) ──────────────────────────────────────────

  Future<void> _setQuantity(String uid, MerchCartItem item, int q) async {
    if (q < 1) {
      final remove = await showDialog<bool>(
        context: context,
        builder:
            (ctx) => AlertDialog(
              title: const Text('Remove this item?'),
              content: Text('${_cartTitle(item)} will leave your cart.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: const Text('Keep'),
                ),
                FilledButton(
                  key: const Key('cart-confirm-remove'),
                  onPressed: () => Navigator.of(ctx).pop(true),
                  child: const Text('Remove'),
                ),
              ],
            ),
      );
      if (remove == true) await _remove(uid, item);
      return;
    }
    try {
      await _repo.setQuantity(uid, item.id, q);
    } catch (e) {
      debugPrint('[cart] setQuantity: $e');
      _snack("Couldn't change the quantity. Try again.");
    }
  }

  /// Removes at once, with Undo for 5 s (M278).
  Future<void> _remove(String uid, MerchCartItem item) async {
    final Map<String, dynamic>? data;
    try {
      data = await _repo.remove(uid, item.id);
    } catch (e) {
      debugPrint('[cart] remove: $e');
      _snack("Couldn't remove it. Try again.");
      return;
    }
    if (!mounted) return;
    setState(() {
      _notReady = {..._notReady}..remove(cartConfigId(item));
    });
    _snack(
      'Removed ${_cartTitle(item)}',
      key: const Key('cart-removed'),
      d: const Duration(seconds: 5),
      action:
          data == null
              ? null
              : SnackBarAction(
                key: const Key('cart-undo'),
                label: 'Undo',
                onPressed: () {
                  _repo
                      .restore(uid, item.id, data!)
                      .catchError(
                        (Object e) => debugPrint('[cart] restore: $e'),
                      );
                },
              ),
    );
  }

  // ── Checkout (M279) ──────────────────────────────────────────────────────

  Uri _withReturn(String url) {
    final base = Uri.parse(url);
    return base.replace(
      queryParameters: {
        ...base.queryParameters,
        'return_to': '${AppEnv.current.urlScheme}://return',
      },
    );
  }

  Future<void> _checkout(String uid, List<MerchCartItem> items) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _notReady = const {};
    });
    final CartCheckoutResult result;
    try {
      result = await _service.start(
        items,
        buyerCountry: ref.read(shipToCountryProvider),
        discountCode: ref.read(cartDiscountCodeProvider),
      );
    } on CartCheckoutException catch (e) {
      if (mounted) setState(() => _busy = false);
      _snack(e.message, key: const Key('cart-checkout-error'));
      return;
    }
    if (!mounted) return;
    if (!result.ready) {
      final ids = result.notReady.toSet();
      setState(() {
        _busy = false;
        _notReady = ids;
      });
      _snack(
        ids.isEmpty
            ? "We couldn't start the checkout. Try again."
            : ids.length == 1
            ? "1 item isn't ready for checkout yet."
            : "${ids.length} items aren't ready for checkout yet.",
        key: const Key('cart-not-ready'),
      );
      return;
    }

    final session = _Session(
      result.sessionId!,
      _withReturn(result.checkoutUrl!),
      List.of(items),
    );
    _repo
        .markAllCheckoutStarted(uid, [for (final i in items) i.id])
        .catchError((Object e) => debugPrint('[cart] markStarted: $e'));
    setState(() {
      _busy = false;
      _session = session;
      _progress = const CheckoutProgress(CheckoutStage.awaitingPayment);
    });
    final launched = await widget.launch(session.uri);
    if (!mounted) return;
    if (!launched) {
      _snack('Could not open checkout');
      await _abandon(quiet: true);
      return;
    }
    await _follow(uid, session);
    _watchBrowser();
  }

  // ── Browser closed without paying (M294) ───────────────────────────────────

  void _stopBrowserWatch() {
    _browserPoll?.cancel();
    _browserPoll = null;
    _closedGrace?.cancel();
    _closedGrace = null;
  }

  /// While waiting for the payment, notice when Shopify's page is closed. If
  /// no order arrives within [MerchCartScreen.browserClosedGrace], it was
  /// closed without paying: back to the cart (`_abandon` re-checks the
  /// session first, so a payment that did go through is never undone).
  void _watchBrowser() {
    _stopBrowserWatch();
    _browserClosed = false;
    var checking = false;
    _browserPoll = Timer.periodic(const Duration(seconds: 1), (t) async {
      if (!mounted || _progress?.stage != CheckoutStage.awaitingPayment) {
        t.cancel();
        return;
      }
      if (checking) return;
      checking = true;
      final open = await widget.browserOpen();
      checking = false;
      if (open == null) {
        t.cancel(); // This platform can't tell; the payment wait still runs.
        return;
      }
      if (open || !mounted) return;
      t.cancel();
      setState(() => _browserClosed = true);
      _closedGrace = Timer(widget.browserClosedGrace, () {
        if (mounted && _progress?.stage == CheckoutStage.awaitingPayment) {
          _abandon();
        }
      });
    });
  }

  Future<void> _follow(String uid, _Session session) async {
    await _watch?.cancel();
    _watch = CheckoutOrderWatch(
      firestore: _db,
      uid: uid,
      sessionId: session.id,
      paymentWait: widget.paymentWait,
      printWait: widget.printWait,
    ).watch().listen(_onProgress);
  }

  Future<void> _reopen() async {
    final session = _session;
    final uid = ref.read(currentUidProvider);
    if (session == null || uid == null) return;
    _stopBrowserWatch();
    setState(() => _browserClosed = false);
    final ok = await widget.launch(session.uri);
    if (!mounted) return;
    if (!ok) {
      _snack('Could not open checkout');
      return;
    }
    // After "we didn't see a payment", watch again.
    if (_progress?.stage == CheckoutStage.paymentNotSeen) {
      setState(
        () => _progress = const CheckoutProgress(CheckoutStage.awaitingPayment),
      );
      await _follow(uid, session);
    }
    _watchBrowser();
  }

  Future<void> _onProgress(CheckoutProgress p) async {
    if (!mounted) return;
    if (p.stage != CheckoutStage.awaitingPayment) _stopBrowserWatch();
    setState(() => _progress = p);
    if (p.stage == CheckoutStage.sendingToPrint) {
      // Paid: bring the traveller back from Shopify's page into the app.
      await closeCheckoutBrowser();
    }
    if ((p.stage == CheckoutStage.submitted ||
            p.stage == CheckoutStage.partial) &&
        mounted) {
      await _thankYou(p);
    }
  }

  Future<void> _thankYou(CheckoutProgress p) async {
    // M293: the order is placed, so the code has been used for it.
    ref.read(cartDiscountCodeProvider.notifier).state = null;
    _preview = null;
    final items = _session?.items ?? const <MerchCartItem>[];
    final failed = [
      for (final i in items)
        if (p.failedConfigIds.contains(cartConfigId(i))) i,
    ];
    String? note;
    if (p.stage == CheckoutStage.partial) {
      final names = failed.map(_cartTitle).toList();
      final printing = items.length - failed.length;
      note =
          names.isEmpty
              ? "Some of your order couldn't be sent to print. We'll contact "
                  'you about it.'
              : "We're printing $printing of ${items.length}; we'll contact "
                  'you about ${_joinNames(names)}.';
    }
    final codes = {for (final i in items) ...i.selectedCountryCodes};
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder:
            (_) => MerchPostPurchaseScreen(
              product: MerchProduct.tshirt,
              countryCount: codes.length,
              orderName: p.orderName,
              note: note,
              items: [
                for (final i in items)
                  PurchasedLine(
                    title: _cartTitle(i),
                    detail:
                        '${cartGarmentLabel(i.productType)} · ${i.colour} · '
                        '${i.size}',
                    quantity: i.quantity,
                    frontMockupUrl: i.frontMockupUrl,
                  ),
              ],
            ),
      ),
    );
  }

  static String _joinNames(List<String> names) {
    if (names.length == 1) return names.single;
    return '${names.sublist(0, names.length - 1).join(', ')} and '
        '${names.last}';
  }

  /// The traveller didn't finish paying: stop waiting, put the items back as
  /// ready, and say no order was placed. The session stays `open`; the next
  /// Checkout makes a fresh one (M279).
  Future<void> _abandon({bool quiet = false}) async {
    final session = _session;
    final uid = ref.read(currentUidProvider);
    // Paid after all (the confirmation was on its way)? Then don't undo it.
    if (session != null && uid != null) {
      try {
        final snap =
            await _db
                .collection('users')
                .doc(uid)
                .collection('checkoutSessions')
                .doc(session.id)
                .get();
        final status = snap.data()?['status'];
        if (status != null && status != 'open') {
          if (mounted && _progress?.stage == CheckoutStage.awaitingPayment) {
            setState(
              () =>
                  _progress = CheckoutProgress(
                    CheckoutStage.sendingToPrint,
                    shopifyOrderId: _progress?.shopifyOrderId,
                  ),
            );
          }
          return;
        }
      } catch (_) {}
    }
    final watch = _watch;
    _watch = null;
    _stopBrowserWatch();
    if (!mounted) return;
    setState(() {
      _progress = null;
      _session = null;
      _browserClosed = false;
    });
    unawaited(watch?.cancel());
    if (uid != null && session != null) {
      _repo
          .markAllCheckoutAbandoned(uid, [for (final i in session.items) i.id])
          .catchError((Object e) => debugPrint('[cart] abandon: $e'));
    }
    unawaited(closeCheckoutBrowser());
    if (!quiet) {
      _snack(
        'No order was placed. Your items are still in your cart.',
        key: const Key('checkout-abandoned'),
      );
    }
  }

  // ── Checkout stage screens (M269) ────────────────────────────────────────

  Widget _status(
    ThemeData theme, {
    required Widget icon,
    required String title,
    required String body,
    List<Widget> actions = const [],
  }) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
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

  Widget? _stageScreen(ThemeData theme) {
    const spinner = SizedBox(
      width: 36,
      height: 36,
      child: CircularProgressIndicator(),
    );
    Icon icon(IconData i, Color c) => Icon(i, size: 48, color: c);
    final units = cartUnits(_session?.items ?? const []);
    final what = units == 1 ? 'shirt' : 'order';
    switch (_progress?.stage) {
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
            icon: spinner,
            title:
                _browserClosed
                    ? 'Checking for your order…'
                    : 'Finish paying in the checkout',
            body:
                _browserClosed
                    ? "If you paid, we'll confirm it in a moment. If not, "
                        "you'll be back in your cart."
                    : "We'll confirm your order here as soon as the payment "
                        'goes through.',
            actions: [
              FilledButton(
                key: const Key('checkout-reopen'),
                onPressed: _reopen,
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
            icon: spinner,
            title: 'Payment received',
            body: 'Sending your $what to print…',
          ),
        );
      case CheckoutStage.submitted:
      case CheckoutStage.partial:
        // The thank-you screen replaces this one.
        return _status(
          theme,
          icon: icon(Icons.check_circle_rounded, theme.colorScheme.primary),
          title: 'Order placed',
          body: 'Your $what is on its way to print.',
        );
      case CheckoutStage.printFailed:
        return _status(
          theme,
          icon: icon(Icons.error_outline, theme.colorScheme.error),
          title: "Paid, but your $what didn't reach the printer",
          body:
              "Your payment went through, but we couldn't send your $what "
              "to print. Please don't order again: reply to your order "
              "confirmation email and we'll sort it out.",
          actions: [
            FilledButton(onPressed: _home, child: const Text('Back to Roavvy')),
          ],
        );
      case CheckoutStage.printUnconfirmed:
        return _status(
          theme,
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
          icon: icon(Icons.info_outline, theme.colorScheme.onSurfaceVariant),
          title: "We haven't received your order",
          body:
              "If you paid, you'll get an email from the store and the order "
              'will show in My orders. If not, your items are still in your '
              'cart.',
          actions: [
            FilledButton(
              key: const Key('checkout-reopen'),
              onPressed: _reopen,
              child: const Text('Back to checkout'),
            ),
            const SizedBox(height: 8),
            TextButton(
              key: const Key('checkout-abandon'),
              onPressed: () => _abandon(quiet: true),
              child: const Text('Back to my cart'),
            ),
          ],
        );
    }
  }

  // ── Discount code (M293) ─────────────────────────────────────────────────

  static String _cartKey(List<MerchCartItem> items) => cartSignature([
    for (final i in items) (id: cartConfigId(i), quantity: i.quantity),
  ]);

  Future<void> _enterCode(List<MerchCartItem> active) async {
    final code = await askDiscountCode(
      context,
      initial: ref.read(cartDiscountCodeProvider),
    );
    if (code == null || !mounted) return;
    ref.read(cartDiscountCodeProvider.notifier).state = code;
    setState(() {
      _preview = null;
      _previewFailedKey = null;
    });
    await _priceWithCode(active, announce: true);
  }

  void _removeCode() {
    ref.read(cartDiscountCodeProvider.notifier).state = null;
    setState(() {
      _preview = null;
      _previewFailedKey = null;
    });
  }

  /// Prices [active] with the entered code. Only when every item is ready:
  /// the server won't price a cart it couldn't check out.
  Future<void> _priceWithCode(
    List<MerchCartItem> active, {
    bool announce = false,
  }) async {
    final code = ref.read(cartDiscountCodeProvider);
    if (code == null || _checkingCode) return;
    if (active.isEmpty || active.any((i) => !canCheckOut(i))) return;
    final key = _cartKey(active);
    setState(() => _checkingCode = true);
    try {
      final r = await _service.preview(
        active,
        buyerCountry: ref.read(shipToCountryProvider),
        discountCode: code,
      );
      if (!mounted) return;
      if (ref.read(cartDiscountCodeProvider) != code) return;
      if (r.notReady.isNotEmpty) {
        setState(() => _previewFailedKey = key);
        return;
      }
      final p = DiscountPreview.fromResult(code, key, r);
      setState(() => _preview = p);
      if (announce) {
        _snack(
          p.applicable
              ? 'Code applied${p.savingLabel != null ? ': you save ${p.savingLabel}' : ''}.'
              : "That code doesn't apply to this cart.",
          key: const Key('cart-discount-result'),
        );
      }
    } on CartCheckoutException catch (e) {
      if (!mounted) return;
      setState(() => _previewFailedKey = key);
      if (announce) _snack(e.message, key: const Key('cart-discount-error'));
    } finally {
      if (mounted) setState(() => _checkingCode = false);
    }
  }

  /// The discount row in the footer: "Add a discount code", or the code with
  /// what it does to this cart.
  Widget _discountRow(ThemeData theme, List<MerchCartItem> active) {
    final code = ref.watch(cartDiscountCodeProvider);
    if (code == null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const Key('cart-discount-add'),
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
          ),
          onPressed: _busy ? null : () => _enterCode(active),
          icon: const Icon(Icons.local_offer_outlined, size: 18),
          label: const Text('Add a discount code'),
        ),
      );
    }

    final key = _cartKey(active);
    final p =
        (_preview != null && _preview!.code == code && _preview!.cartKey == key)
            ? _preview
            : null;
    final ready = active.every(canCheckOut);
    // A cart that changed since its preview is priced again.
    if (p == null && ready && !_checkingCode && _previewFailedKey != key) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _priceWithCode(active);
      });
    }

    final ok = Colors.green.shade700;
    final String status;
    Color? colour;
    if (_checkingCode || (p == null && ready && _previewFailedKey != key)) {
      status = 'Checking…';
    } else if (p == null) {
      status = 'Applied at checkout';
    } else if (p.applicable) {
      status = p.savingLabel != null ? '−${p.savingLabel}' : 'Applied';
      colour = ok;
    } else {
      status = "Doesn't apply to this cart";
      colour = theme.colorScheme.error;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            InputChip(
              key: const Key('cart-discount-chip'),
              avatar: const Icon(Icons.local_offer, size: 16),
              label: Text(code),
              visualDensity: VisualDensity.compact,
              onPressed: _busy ? null : () => _enterCode(active),
              onDeleted: _busy ? null : _removeCode,
              deleteButtonTooltipMessage: 'Remove code',
            ),
            const Spacer(),
            Flexible(
              child: Text(
                status,
                key: const Key('cart-discount-status'),
                textAlign: TextAlign.end,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colour ?? theme.colorScheme.onSurfaceVariant,
                  fontWeight: colour == ok ? FontWeight.bold : null,
                ),
              ),
            ),
          ],
        ),
        if (p != null && p.applicable && p.totalLabel != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                Text(
                  'Total before shipping',
                  style: theme.textTheme.titleSmall,
                ),
                const Spacer(),
                Text(
                  p.totalLabel!,
                  key: const Key('cart-discount-total'),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  // ── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(currentUidProvider);
    final theme = Theme.of(context);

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

    final stage = _stageScreen(theme);
    if (stage != null) return stage;

    final cartAsync = ref.watch(merchCartProvider);
    final prices =
        ref.watch(shopifyPricingProvider).valueOrNull ?? MerchPrices.unknown;

    return Scaffold(
      appBar: AppBar(title: const Text('Your Cart')),
      body: cartAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not load cart: $e')),
        data: (items) {
          _recoverStale(uid, items);
          final active = [
            for (final i in items)
              if (i.status != MerchCartItemStatus.failed) i,
          ];
          final failed = [
            for (final i in items)
              if (i.status == MerchCartItemStatus.failed) i,
          ];
          if (active.isEmpty && failed.isEmpty) return _empty(theme);
          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(top: 6, bottom: 16),
                  children: [
                    for (final i in active)
                      MerchCartItemCard(
                        item: i,
                        linePrice: cartLinePrice(prices, i),
                        highlighted: _notReady.contains(cartConfigId(i)),
                        onQuantityChanged: (q) => _setQuantity(uid, i, q),
                        onRemove: () => _remove(uid, i),
                      ),
                    if (failed.isNotEmpty) ...[
                      Padding(
                        key: const Key('cart-failed-group'),
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                        child: Text(
                          "Couldn't prepare",
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: theme.colorScheme.error,
                          ),
                        ),
                      ),
                      for (final i in failed)
                        MerchCartItemCard(
                          item: i,
                          onRemove: () => _remove(uid, i),
                        ),
                    ],
                    if (active.isNotEmpty)
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: MerchCustomProductWarning(),
                      ),
                  ],
                ),
              ),
              if (active.isNotEmpty) _footer(theme, uid, active, prices),
            ],
          );
        },
      ),
    );
  }

  Widget _empty(ThemeData theme) => Center(
    key: const Key('cart-empty'),
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.shopping_bag_outlined,
            size: 56,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 16),
          Text('Your cart is empty', style: theme.textTheme.titleLarge),
          const SizedBox(height: 20),
          FilledButton(
            key: const Key('cart-design-tee'),
            onPressed: _continueShopping,
            child: const Text('Design a tee'),
          ),
        ],
      ),
    ),
  );

  /// The pinned summary (M278).
  Widget _footer(
    ThemeData theme,
    String uid,
    List<MerchCartItem> active,
    MerchPrices prices,
  ) {
    final units = cartUnits(active);
    final preparing = active.where((i) => !canCheckOut(i)).length;
    final tooMany = active.length > kMaxCartItems;
    final canGo = preparing == 0 && !tooMany && !_busy;
    final subtotal = cartSubtotal(prices, active);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Material(
      key: const Key('cart-footer'),
      elevation: 8,
      color: theme.colorScheme.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text('Subtotal', style: theme.textTheme.titleMedium),
                  const Spacer(),
                  Text(
                    subtotal ?? kPriceConfirmedAtCheckout,
                    key: const Key('cart-subtotal'),
                    style:
                        subtotal == null
                            ? muted
                            : theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              _discountRow(theme, active),
              const SizedBox(height: 4),
              Text(
                'Shipping calculated at checkout',
                key: const Key('cart-shipping'),
                style: muted,
              ),
              if (units >= 2) ...[
                const SizedBox(height: 2),
                Text(
                  'Ships together: extra items cost less to ship.',
                  key: const Key('cart-saving-hint'),
                  style: muted,
                ),
              ],
              if (preparing > 0) ...[
                const SizedBox(height: 8),
                Text(
                  preparing == 1
                      ? '1 item is still being prepared'
                      : '$preparing items are still being prepared',
                  key: const Key('cart-preparing-note'),
                  style: theme.textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
              ] else if (tooMany) ...[
                const SizedBox(height: 8),
                Text(
                  'A cart holds up to $kMaxCartItems designs. Remove some to '
                  'check out.',
                  style: theme.textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: 10),
              FilledButton(
                key: const Key('cart-checkout'),
                onPressed: canGo ? () => _checkout(uid, active) : null,
                child:
                    _busy
                        ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                        : Text('Checkout (${_itemsLabel(units)})'),
              ),
              TextButton(
                key: const Key('cart-continue'),
                onPressed: _continueShopping,
                child: const Text('Continue shopping'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
