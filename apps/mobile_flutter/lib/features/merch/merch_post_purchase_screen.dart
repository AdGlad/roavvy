import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'merch_cart_item_card.dart' show cartMockupBackdrop;
import 'merch_orders_screen.dart';
import 'merch_variant_lookup.dart';
import 'tee_on_its_way.dart';

/// One design in a whole-cart order (M279), for the thank-you screen.
class PurchasedLine {
  const PurchasedLine({
    required this.title,
    required this.detail,
    this.quantity = 1,
    this.frontMockupUrl,
    this.colour,
  });

  final String title;

  /// e.g. `T-shirt · Black · L`.
  final String detail;
  final int quantity;
  final String? frontMockupUrl;

  /// The shirt colour: the mockup sits on a contrasting backdrop (light
  /// behind a dark shirt, dark behind a light one) so the shirt stands out.
  final String? colour;
}

/// Post-purchase celebration screen shown after the user returns from Shopify
/// checkout (ADR-074).
///
/// Optimistic — assumes purchase completed. Shopify sends the real confirmation
/// email; this screen is a celebration prompt. Blocks back navigation so the
/// user must tap "Back to my map" to return cleanly to the map.
class MerchPostPurchaseScreen extends StatefulWidget {
  const MerchPostPurchaseScreen({
    super.key,
    required this.product,
    required this.countryCount,
    this.frontMockupUrl,
    this.designTitle,
    this.items = const [],
    this.orderName,
    this.note,
    this.onTrackOrders,
    this.shareMoment,
  });

  final MerchProduct product;
  final int countryCount;

  /// Printful photorealistic front mockup URL. When non-null, shown above the
  /// celebration content so the user sees their design immediately.
  final String? frontMockupUrl;

  /// MerchStory-generated design title (e.g. "The Grand Tour"). Shown below
  /// the mockup image when non-null.
  final String? designTitle;

  /// Every design in the order (M279). When not empty, the screen lists them
  /// all instead of the single mockup, and offers "Track in My Orders".
  final List<PurchasedLine> items;

  /// The order number, e.g. `#1042`, when known.
  final String? orderName;

  /// A line about the order that the buyer must read, e.g. a partial print
  /// failure (M279).
  final String? note;

  /// Opens My Orders; null pushes [MerchOrdersScreen].
  final VoidCallback? onTrackOrders;

  /// M367: the "My Roavvy tee is on its way" share moment. Null follows
  /// `ux_v3_structure` ([teeShareMomentOn]).
  final bool? shareMoment;

  @override
  State<MerchPostPurchaseScreen> createState() =>
      _MerchPostPurchaseScreenState();
}

class _MerchPostPurchaseScreenState extends State<MerchPostPurchaseScreen> {
  late final ConfettiController _confetti;
  final GlobalKey _shareCardKey = GlobalKey();
  bool? _shareMomentResolved;

  bool get _shareMoment => _shareMomentResolved ?? false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shareMomentResolved ??= widget.shareMoment ?? teeShareMomentOn(context);
  }

  String? get _mockupUrl =>
      widget.frontMockupUrl ??
      (widget.items.isEmpty ? null : widget.items.first.frontMockupUrl);

  Future<void> _shareTee(BuildContext btnCtx) {
    final box = btnCtx.findRenderObject() as RenderBox?;
    final origin =
        box != null && box.hasSize
            ? box.localToGlobal(Offset.zero) & box.size
            : null;
    return shareTeeOnItsWay(context, _shareCardKey, origin: origin);
  }

  /// M367: Share first, then Track (when there are items), then Back to
  /// Roavvy.
  Widget _shareMomentActions(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      key: const Key('post-purchase-actions'),
      color: theme.colorScheme.surface,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Builder(
                builder:
                    (btnCtx) => SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        key: const Key('tee-on-its-way-share'),
                        icon: const Icon(Icons.ios_share),
                        label: const Text('Share'),
                        onPressed: () => _shareTee(btnCtx),
                      ),
                    ),
              ),
              if (widget.items.isNotEmpty) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    key: const Key('post-purchase-track'),
                    onPressed:
                        widget.onTrackOrders ??
                        () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const MerchOrdersScreen(),
                          ),
                        ),
                    child: const Text('Track in My Orders'),
                  ),
                ),
              ],
              TextButton(
                key: const Key('post-purchase-map'),
                onPressed: _backToMap,
                child: const Text('Back to Roavvy'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _confetti = ConfettiController(duration: const Duration(seconds: 4));
    final reduceMotion =
        WidgetsBinding
            .instance
            .platformDispatcher
            .accessibilityFeatures
            .reduceMotion;
    if (!reduceMotion) {
      _confetti.play();
    }
  }

  @override
  void dispose() {
    _confetti.dispose();
    super.dispose();
  }

  void _shareOrder(BuildContext context) {
    final box = context.findRenderObject() as RenderBox?;
    final origin =
        box != null
            ? box.localToGlobal(Offset.zero) & box.size
            : Rect.fromLTWH(0, 0, 1, 1);
    final title = widget.designTitle;
    final shareText =
        title != null
            ? 'Just had my "$title" shirt made — '
                "${widget.countryCount} countries I've visited, "
                'designed with Roavvy 🌍'
            : 'Just ordered a ${widget.product.name} with all '
                "${widget.countryCount} countries I've visited — "
                'made with Roavvy 🌍';
    Share.share(shareText, sharePositionOrigin: origin);
  }

  void _backToMap() => Navigator.of(context).popUntil((route) => route.isFirst);

  /// Track, Back to my map and Share, pinned to the bottom of the screen.
  Widget _actions(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      key: const Key('post-purchase-actions'),
      color: theme.colorScheme.surface,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.items.isNotEmpty) ...[
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    key: const Key('post-purchase-track'),
                    onPressed:
                        widget.onTrackOrders ??
                        () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const MerchOrdersScreen(),
                          ),
                        ),
                    child: const Text('Track in My Orders'),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              // With Track as the main action, the others step back so the
              // bar stays short.
              SizedBox(
                width: double.infinity,
                child:
                    widget.items.isNotEmpty
                        ? OutlinedButton(
                          key: const Key('post-purchase-map'),
                          onPressed: _backToMap,
                          child: const Text('Back to my map'),
                        )
                        : FilledButton(
                          key: const Key('post-purchase-map'),
                          onPressed: _backToMap,
                          child: const Text('Back to my map'),
                        ),
              ),
              Builder(
                builder:
                    (btnCtx) => TextButton(
                      key: const Key('post-purchase-share'),
                      onPressed: () => _shareOrder(btnCtx),
                      child: const Text('Share my design'),
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final n = widget.countryCount;
    final noun = n == 1 ? 'country' : 'countries';

    return PopScope(
      canPop: false,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const Text('Order placed'),
        ),
        // The actions are pinned below the scrolling content, so they're
        // always on screen however long the order is.
        bottomNavigationBar:
            _shareMoment ? _shareMomentActions(context) : _actions(context),
        body: Stack(
          alignment: Alignment.topCenter,
          children: [
            // Confetti burst from top centre
            ConfettiWidget(
              confettiController: _confetti,
              blastDirectionality: BlastDirectionality.explosive,
              emissionFrequency: 0.05,
              numberOfParticles: 20,
              gravity: 0.1,
              colors: const [
                Color(0xFFFFB300),
                Color(0xFF4CAF50),
                Color(0xFF2196F3),
                Color(0xFFE91E63),
              ],
            ),

            // Main content
            SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(32, 24, 32, 24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_shareMoment) ...[
                      TeeOnItsWayCard(
                        boundaryKey: _shareCardKey,
                        mockupUrl: _mockupUrl,
                        colour:
                            widget.items.isEmpty
                                ? null
                                : widget.items.first.colour,
                      ),
                      const SizedBox(height: 24),
                    ],
                    if (!_shareMoment && widget.frontMockupUrl != null) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          color: cartMockupBackdrop(
                            widget.items.isEmpty
                                ? null
                                : widget.items.first.colour,
                          ),
                          child: Image.network(
                            widget.frontMockupUrl!,
                            width: 280,
                            height: 280,
                            fit: BoxFit.contain,
                            loadingBuilder: (_, child, progress) {
                              if (progress == null) return child;
                              return const SizedBox(
                                width: 280,
                                height: 280,
                                child: Center(
                                  child: CircularProgressIndicator(),
                                ),
                              );
                            },
                            errorBuilder:
                                (ctx, __, ___) => Icon(
                                  Icons.dry_cleaning_outlined,
                                  size: 80,
                                  color: Theme.of(ctx).colorScheme.onSurface
                                      .withValues(alpha: 0.30),
                                ),
                          ),
                        ),
                      ),
                      if (widget.designTitle != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          widget.designTitle!,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                      const SizedBox(height: 24),
                    ],
                    if (widget.items.isNotEmpty) ...[
                      _OrderLines(items: widget.items),
                      const SizedBox(height: 24),
                    ],
                    if (!_shareMoment) ...[
                      const Text('🎉', style: TextStyle(fontSize: 56)),
                      const SizedBox(height: 16),
                      Text(
                        'Your order is on its way!',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (widget.orderName != null) ...[
                      Text(
                        'Order ${widget.orderName}',
                        key: const Key('post-purchase-order-name'),
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                    ],
                    Text(
                      widget.items.isNotEmpty
                          ? "You'll receive a confirmation email shortly.\n"
                              '${_itemsSentence(widget.items)} being made.'
                          : "You'll receive a confirmation email shortly.\n"
                              'Your ${widget.product.name} is being made with '
                              'your $n $noun.',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    if (widget.note != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        key: const Key('post-purchase-note'),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          widget.note!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onErrorContainer,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Your 3 items are" / "Your shirt is".
String _itemsSentence(List<PurchasedLine> items) {
  final units = items.fold<int>(0, (a, i) => a + i.quantity);
  return units == 1 ? 'Your shirt is' : 'Your $units items are';
}

/// Every design in the order, with its quantity (M279).
class _OrderLines extends StatelessWidget {
  const _OrderLines({required this.items});

  final List<PurchasedLine> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      key: const Key('post-purchase-items'),
      children: [
        for (final i in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 56,
                    height: 56,
                    child:
                        i.frontMockupUrl == null
                            ? ColoredBox(
                              color: theme.colorScheme.surfaceContainerHighest,
                              child: const Icon(Icons.dry_cleaning_outlined),
                            )
                            : Container(
                              color: cartMockupBackdrop(i.colour),
                              child: Image.network(
                                i.frontMockupUrl!,
                                fit: BoxFit.contain,
                                errorBuilder:
                                    (_, __, ___) =>
                                        const Icon(Icons.dry_cleaning_outlined),
                              ),
                            ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        i.title,
                        style: theme.textTheme.titleSmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        i.detail,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Text('×${i.quantity}', style: theme.textTheme.titleSmall),
              ],
            ),
          ),
      ],
    );
  }
}
