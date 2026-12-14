import 'dart:async';
import 'dart:typed_data';

import 'package:design_studio/garment_mockup.dart' show TeeBackdrop;
import 'package:flutter/material.dart';

import 'cart_previews.dart';
import 'merch_cart_item.dart';

// ── Cart line (M278) ───────────────────────────────────────────────────────────

/// The store's name for a cart item's garment.
String cartGarmentLabel(String productType) => switch (productType) {
  'tshirt' => 'T-shirt',
  'tank' => 'Racerback tank',
  'rib_tank' => 'Micro-rib tank',
  'poster' => 'Poster',
  _ => 'T-shirt',
};

/// Whether [item] is still waiting for Printful's official mockup (M269):
/// it can't be checked out until it arrives.
bool cartItemPreparing(MerchCartItem item) =>
    item.status == MerchCartItemStatus.mockupGenerating ||
    ((item.status == MerchCartItemStatus.mockupReady ||
            item.status == MerchCartItemStatus.checkoutStarted) &&
        !(item.frontMockupUrl?.isNotEmpty ?? false));

/// One line of the cart (M278): the mockup thumbnail (or the dimmed design
/// while Printful works, M268), the design title, garment · colour · size,
/// the line price, a quantity stepper and Remove.
///
/// The card writes nothing itself: [onQuantityChanged] gets the new quantity
/// (0 means the buyer stepped below 1, so the cart asks to remove it) and
/// [onRemove] removes it. Tapping the picture opens the full-screen preview.
class MerchCartItemCard extends StatelessWidget {
  const MerchCartItemCard({
    super.key,
    required this.item,
    this.linePrice,
    this.onQuantityChanged,
    this.onRemove,
    this.highlighted = false,
  });

  final MerchCartItem item;

  /// Unit price × quantity, formatted; null when the price isn't known.
  final String? linePrice;
  final ValueChanged<int>? onQuantityChanged;
  final VoidCallback? onRemove;

  /// The server said this item isn't ready for checkout (M279 `notReady`).
  final bool highlighted;

  String _defaultTitle() {
    final n = item.selectedCountryCodes.length;
    return '${item.isTshirt ? 'T-shirt' : cartGarmentLabel(item.productType)} · '
        '$n ${n == 1 ? 'country' : 'countries'}';
  }

  String _optionsLabel() {
    final garment = cartGarmentLabel(item.productType);
    if (item.productType == 'poster') return '$garment · ${item.size}';
    return '$garment · ${item.colour} · ${item.size}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = item.title ?? _defaultTitle();
    final preparing = cartItemPreparing(item);
    final failed = item.status == MerchCartItemStatus.failed;

    final card = Card(
      key: Key('cart-item-${item.id}'),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      clipBehavior: Clip.antiAlias,
      shape:
          highlighted
              ? RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: theme.colorScheme.error, width: 2),
              )
              : null,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 96,
                height: 120,
                child: _MockupImage(
                  url: item.frontMockupUrl,
                  title: title,
                  colour: item.colour,
                  addedAt: item.createdAt,
                  itemId: item.id,
                  height: 120,
                  compact: true,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _optionsLabel(),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (preparing && !failed) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Preparing your preview…',
                      key: const Key('cart-item-preparing'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                  if (failed) ...[
                    const SizedBox(height: 4),
                    Text(
                      "Couldn't prepare this design",
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ],
                  if (highlighted) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Not ready for checkout yet: remove it or try again '
                      'shortly.',
                      key: const Key('cart-item-not-ready'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      if (!failed && onQuantityChanged != null)
                        QuantityStepper(
                          key: Key('cart-qty-${item.id}'),
                          value: item.quantity,
                          onChanged: onQuantityChanged!,
                        ),
                      const Spacer(),
                      if (!failed && linePrice != null)
                        Text(
                          linePrice!,
                          key: Key('cart-line-price-${item.id}'),
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              key: Key('cart-remove-${item.id}'),
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Remove',
              onPressed: onRemove,
              iconSize: 20,
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
      ),
    );

    if (onRemove == null) return card;
    return Dismissible(
      key: Key('dismiss-${item.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        color: Colors.red,
        child: const Icon(Icons.delete_outline, color: Colors.white),
      ),
      // The cart removes it (with Undo); the stream-driven list then drops the
      // row, so Dismissible never removes it from the tree itself.
      confirmDismiss: (_) async {
        onRemove?.call();
        return false;
      },
      child: card,
    );
  }
}

/// − n + for a cart line (M278): 1–[kMaxCartQuantity]. Stepping below 1
/// reports 0, which the cart turns into "Remove this item?".
class QuantityStepper extends StatelessWidget {
  const QuantityStepper({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget button(IconData icon, String tip, VoidCallback? onTap, Key key) =>
        IconButton(
          key: key,
          icon: Icon(icon, size: 18),
          tooltip: tip,
          onPressed: onTap,
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          padding: EdgeInsets.zero,
        );
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          button(
            value <= 1 ? Icons.delete_outline : Icons.remove,
            value <= 1 ? 'Remove' : 'Fewer',
            () => onChanged(value - 1),
            const Key('qty-minus'),
          ),
          Semantics(
            label: 'Quantity $value',
            child: SizedBox(
              width: 24,
              child: Text(
                '$value',
                key: const Key('qty-value'),
                textAlign: TextAlign.center,
                style: theme.textTheme.titleSmall,
              ),
            ),
          ),
          button(
            Icons.add,
            'More',
            value >= kMaxCartQuantity ? null : () => onChanged(value + 1),
            const Key('qty-plus'),
          ),
        ],
      ),
    );
  }
}

// ── Mockup image ───────────────────────────────────────────────────────────────

class _MockupImage extends StatelessWidget {
  const _MockupImage({
    this.url,
    required this.title,
    this.colour,
    this.addedAt,
    this.itemId,
    this.height = 300,
    this.compact = false,
  });

  final String? url;
  final String title;
  final double height;

  /// A small thumbnail: no notes over the picture (they're in the row).
  final bool compact;

  /// The cart item, for its design-page snapshot (M268).
  final String? itemId;

  /// When the item went into the cart: while Printful's mockup is still on
  /// its way, a recent item shows [MockupWaiting] instead of a blank (M265).
  final DateTime? addedAt;

  /// The shirt colour as the store names it (Black, White, Blue, Red, Grey).
  final String? colour;

  /// Store colours that are dark enough to vanish on the dark cart card.
  static const _darkShirts = {'black', 'blue', 'navy', 'red', 'dark heather'};

  /// The same backdrops the tee pages use: light stone behind a dark shirt,
  /// charcoal behind a light one, so every shirt reads.
  static Color backdropFor(String? colour) =>
      _darkShirts.contains(colour?.trim().toLowerCase())
          ? TeeBackdrop.light
          : TeeBackdrop.dark;

  @override
  Widget build(BuildContext context) {
    // Printful's mockup is a square front-and-back collage. Show all of it:
    // cropping to a short strip (BoxFit.cover) cut the back print off at the
    // collar and made a correct placement look wrong.
    final height = this.height;
    final pad = compact ? 4.0 : 8.0;
    final theme = Theme.of(context);
    final u = url;
    if (u != null && u.isNotEmpty) {
      final backdrop = backdropFor(colour);
      // Tap the picture (not the rest of the card) to look closer.
      return GestureDetector(
        key: const Key('cart-mockup-tap'),
        behavior: HitTestBehavior.opaque,
        onTap:
            () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                fullscreenDialog: true,
                builder:
                    (_) => MockupViewerScreen(
                      url: u,
                      title: title,
                      backdrop: backdrop,
                    ),
              ),
            ),
        child: Container(
          key: const Key('cart-mockup-backdrop'),
          color: backdrop,
          padding: EdgeInsets.all(pad),
          child: Stack(
            children: [
              Hero(
                tag: 'cart-mockup-$u',
                child: Image.network(
                  u,
                  height: height - 2 * pad,
                  width: double.infinity,
                  fit: BoxFit.contain,
                  loadingBuilder:
                      (_, child, progress) =>
                          progress == null
                              ? child
                              : SizedBox(
                                height: height - 2 * pad,
                                child: const Center(
                                  child: CircularProgressIndicator(),
                                ),
                              ),
                  errorBuilder:
                      (_, __, ___) => _placeholder(theme, height - 2 * pad),
                ),
              ),
              Positioned(
                right: 4,
                bottom: 4,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.45),
                    shape: BoxShape.circle,
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(compact ? 3 : 6),
                    child: Icon(
                      Icons.zoom_in,
                      size: compact ? 14 : 20,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (MockupWaiting.isWaiting(url, addedAt)) {
      return MockupWaiting(
        addedAt: addedAt!,
        itemId: itemId,
        height: height,
        backdrop: backdropFor(colour),
        compact: compact,
        orElse: _placeholder(theme, height),
      );
    }
    return _placeholder(theme, height);
  }

  Widget _placeholder(ThemeData theme, double height) {
    return Container(
      height: height,
      width: double.infinity,
      color: theme.colorScheme.surfaceContainerHighest,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.dry_cleaning_outlined,
            size: 48,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          if (!compact) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                title,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Status badge ───────────────────────────────────────────────────────────────

/// Shared status badge for [MerchCartItemStatus] — used by [MerchCartItemCard]
/// and any other widget needing the same enum-based colour mapping.
class MerchCartStatusBadge extends StatelessWidget {
  const MerchCartStatusBadge({super.key, required this.status});

  final MerchCartItemStatus status;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      MerchCartItemStatus.mockupGenerating => ('Generating…', Colors.orange),
      MerchCartItemStatus.mockupReady => (
        'Ready to checkout',
        const Color(0xFF2E7D32),
      ),
      MerchCartItemStatus.checkoutStarted => ('Checkout started', Colors.blue),
      MerchCartItemStatus.purchased => ('Purchased', Colors.green),
      MerchCartItemStatus.failed => ('Failed', Colors.red),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

// ── Full-screen mockup viewer ──────────────────────────────────────────────────

/// The cart mockup, full screen on its contrasting backdrop. Pinch (or
/// double-tap) to zoom up to 5x and pan around the print; swipe down or tap
/// the close button to go back.
class MockupViewerScreen extends StatefulWidget {
  const MockupViewerScreen({
    super.key,
    required this.url,
    required this.title,
    required this.backdrop,
  });

  final String url;
  final String title;
  final Color backdrop;

  @override
  State<MockupViewerScreen> createState() => _MockupViewerScreenState();
}

class _MockupViewerScreenState extends State<MockupViewerScreen>
    with SingleTickerProviderStateMixin {
  static const double _maxScale = 5;
  static const double _doubleTapScale = 2.5;

  final _controller = TransformationController();
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  Animation<Matrix4>? _zoom;
  TapDownDetails? _doubleTapAt;

  @override
  void initState() {
    super.initState();
    _anim.addListener(() {
      final z = _zoom;
      if (z != null) _controller.value = z.value;
    });
  }

  @override
  void dispose() {
    _anim.dispose();
    _controller.dispose();
    super.dispose();
  }

  bool get _zoomedIn => _controller.value.getMaxScaleOnAxis() > 1.01;

  void _toggleZoom() {
    final Matrix4 target;
    if (_zoomedIn) {
      target = Matrix4.identity();
    } else {
      final p = _doubleTapAt?.localPosition ?? Offset.zero;
      target =
          Matrix4.identity()
            ..translateByDouble(
              -p.dx * (_doubleTapScale - 1),
              -p.dy * (_doubleTapScale - 1),
              0,
              1,
            )
            ..scaleByDouble(_doubleTapScale, _doubleTapScale, 1, 1);
    }
    _zoom = Matrix4Tween(
      begin: _controller.value,
      end: target,
    ).animate(CurvedAnimation(parent: _anim, curve: Curves.easeOut));
    _anim.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final onBackdrop =
        widget.backdrop.computeLuminance() > 0.5
            ? Colors.black87
            : Colors.white;
    return Scaffold(
      key: const Key('mockup-viewer'),
      backgroundColor: widget.backdrop,
      appBar: AppBar(
        backgroundColor: widget.backdrop,
        foregroundColor: onBackdrop,
        elevation: 0,
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        leading: IconButton(
          key: const Key('mockup-viewer-close'),
          icon: const Icon(Icons.close),
          tooltip: 'Close',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: GestureDetector(
                onDoubleTapDown: (d) => _doubleTapAt = d,
                onDoubleTap: _toggleZoom,
                // Swipe down to close, only when not zoomed in (when zoomed,
                // a drag pans the picture instead).
                onVerticalDragEnd: (d) {
                  if (!_zoomedIn && (d.primaryVelocity ?? 0) > 600) {
                    Navigator.of(context).pop();
                  }
                },
                child: InteractiveViewer(
                  key: const Key('mockup-viewer-zoom'),
                  transformationController: _controller,
                  minScale: 1,
                  maxScale: _maxScale,
                  child: Center(
                    child: Hero(
                      tag: 'cart-mockup-${widget.url}',
                      child: Image.network(
                        widget.url,
                        fit: BoxFit.contain,
                        loadingBuilder:
                            (_, child, p) =>
                                p == null
                                    ? child
                                    : const Center(
                                      child: CircularProgressIndicator(),
                                    ),
                        errorBuilder:
                            (_, __, ___) => Icon(
                              Icons.broken_image_outlined,
                              size: 48,
                              color: onBackdrop,
                            ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 12, top: 4),
              child: Text(
                'Pinch or double-tap to zoom',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: onBackdrop.withValues(alpha: 0.7),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The backdrop behind a [colour] shirt's mockup (M269): light stone behind
/// a dark shirt, charcoal behind a light one — the cart's, everywhere.
Color cartMockupBackdrop(String? colour) => _MockupImage.backdropFor(colour);

// ── Waiting for Printful's mockup (M265) ──────────────────────────────────────

/// Shown in place of the shirt picture while Printful makes the official
/// mockup, which usually takes a few seconds after the tee goes in the cart.
/// After [patience] it gives way to [orElse], so a mockup that never comes
/// doesn't leave the animation running for ever.
class MockupWaiting extends StatefulWidget {
  const MockupWaiting({
    super.key,
    required this.addedAt,
    required this.orElse,
    this.height = 300,
    this.backdrop,
    this.itemId,
    this.compact = false,
  });

  final DateTime addedAt;

  /// A thumbnail: just the dimmed design (or a small spinner), no notes.
  final bool compact;

  /// The cart item: its design-page snapshot shows, dimmed, while waiting
  /// (M268). Without one, a small spinner and one line.
  final String? itemId;
  final Widget orElse;
  final double height;
  final Color? backdrop;

  /// How long to wait before showing the plain placeholder instead.
  static const patience = Duration(minutes: 3);

  /// True while [url] hasn't arrived and the item is recent.
  static bool isWaiting(String? url, DateTime? addedAt, {DateTime? now}) =>
      (url == null || url.isEmpty) &&
      addedAt != null &&
      (now ?? DateTime.now()).difference(addedAt) < patience;

  @override
  State<MockupWaiting> createState() => _MockupWaitingState();
}

class _MockupWaitingState extends State<MockupWaiting> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final left =
        MockupWaiting.patience - DateTime.now().difference(widget.addedAt);
    if (left > Duration.zero) {
      _timer = Timer(left, () {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!MockupWaiting.isWaiting(null, widget.addedAt)) return widget.orElse;
    final light = (widget.backdrop ?? TeeBackdrop.light) == TeeBackdrop.light;
    final ink = light ? const Color(0xFF1D2326) : Colors.white;
    final text = Theme.of(context).textTheme;
    // M268 (owner's pick): the shirt they made, dimmed, with a small note;
    // the official mockup replaces it when it comes.
    final simple = Center(
      key: const Key('cart-mockup-waiting-simple'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: ink),
          ),
          if (!widget.compact) ...[
            const SizedBox(height: 12),
            Text(
              'Preparing your preview…',
              style: text.bodyMedium?.copyWith(color: ink),
            ),
          ],
        ],
      ),
    );
    final id = widget.itemId;
    return Container(
      key: const Key('cart-mockup-waiting'),
      height: widget.height,
      width: double.infinity,
      color: widget.backdrop ?? TeeBackdrop.light,
      child: Semantics(
        liveRegion: true,
        label: 'Your design. The official Printful preview is on its way.',
        child:
            id == null
                ? simple
                : _DesignWhileWaiting(
                  cartItemId: id,
                  ink: ink,
                  light: light,
                  compact: widget.compact,
                  orElse: simple,
                ),
      ),
    );
  }
}

/// The design-page snapshot of [cartItemId], dimmed, with "Official preview
/// on its way" at the bottom (M268); [orElse] when there's no snapshot.
class _DesignWhileWaiting extends StatefulWidget {
  const _DesignWhileWaiting({
    required this.cartItemId,
    required this.ink,
    required this.light,
    required this.orElse,
    this.compact = false,
  });

  final bool compact;
  final String cartItemId;
  final Color ink;
  final bool light;
  final Widget orElse;

  @override
  State<_DesignWhileWaiting> createState() => _DesignWhileWaitingState();
}

class _DesignWhileWaitingState extends State<_DesignWhileWaiting> {
  Uint8List? _saved;

  @override
  void initState() {
    super.initState();
    if (CartPreviews.image(widget.cartItemId) == null) {
      CartPreviews.load(widget.cartItemId).then((b) {
        if (b != null && mounted) setState(() => _saved = b);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final image = CartPreviews.image(widget.cartItemId);
    final saved = _saved;
    final Widget? shirt =
        image != null
            ? RawImage(image: image, fit: BoxFit.contain)
            : saved != null
            ? Image.memory(saved, fit: BoxFit.contain, gaplessPlayback: true)
            : null;
    if (shirt == null) return widget.orElse;
    final ink = widget.ink;
    return Stack(
      fit: StackFit.expand,
      children: [
        Opacity(
          key: const Key('cart-preview-image'),
          opacity: 0.55,
          child: shirt,
        ),
        if (!widget.compact)
          Positioned(
            left: 0,
            right: 0,
            bottom: 12,
            child: Center(
              child: Container(
                key: const Key('cart-mockup-pill'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: (widget.light ? Colors.white : const Color(0xFF1D2326))
                      .withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.8,
                        color: ink,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Official preview on its way',
                      style: Theme.of(
                        context,
                      ).textTheme.labelMedium?.copyWith(color: ink),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
