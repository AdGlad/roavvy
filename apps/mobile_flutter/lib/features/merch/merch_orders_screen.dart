import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/providers.dart';
import '../commerce_entry/commerce_entry.dart';
import 'local_mockup_preview_screen.dart';
import 'merch_cart_item_card.dart' show cartMockupBackdrop;
import 'merch_order_group.dart';
import 'merch_preset.dart';
import 'merch_template_ranker.dart';

export 'merch_order_group.dart';

// ── Providers ──────────────────────────────────────────────────────────────────

/// Where My orders reads from (M281). Overridden in tests with a fake.
final merchOrdersSourceProvider = Provider<MerchOrdersSource>(
  (ref) => FirestoreMerchOrdersSource(FirebaseFirestore.instance),
);

/// The paid items of the current user's recent orders (ADR-075, M281): each
/// item of a `merch_orders` order, plus legacy single orders. Unpaid configs
/// are never listed. Empty for a signed-out user.
///
/// Auto-disposed, so it reloads every time My orders opens: a plain provider
/// kept the first result for the whole app session, so an order placed after
/// the list was first opened never appeared.
final merchOrdersProvider = FutureProvider.autoDispose<List<MerchOrderSummary>>(
  (ref) async {
    final user = ref.watch(authStateProvider).valueOrNull;
    if (user == null) return const [];
    return ref.watch(merchOrdersSourceProvider).loadItems(user.uid);
  },
);

/// M281: one card per order, newest first.
final merchOrderGroupsProvider = FutureProvider.autoDispose<
  List<MerchOrderGroup>
>((ref) async => groupMerchOrders(await ref.watch(merchOrdersProvider.future)));

// ── Screen ─────────────────────────────────────────────────────────────────────

/// Displays the user's past merch orders from Firestore.
///
/// Entry point: PrivacyAccountScreen → "My orders" tile.
class MerchOrdersScreen extends ConsumerWidget {
  const MerchOrdersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userAsync = ref.watch(authStateProvider);
    final user = userAsync.valueOrNull;

    if (user == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Order History')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: Text(
              'Sign in to view your orders.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Order History')),
      body: const MerchOrdersBody(),
    );
  }
}

/// Body-only orders widget — embeddable in tab views (e.g. MerchShopScreen).
class MerchOrdersBody extends ConsumerWidget {
  const MerchOrdersBody({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userAsync = ref.watch(authStateProvider);
    final user = userAsync.valueOrNull;

    if (user == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            'Sign in to view your orders.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final ordersAsync = ref.watch(merchOrderGroupsProvider);

    return ordersAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Could not load orders: $e')),
      data: (orders) {
        if (orders.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                'Your travel collection is empty.\n\nEvery shirt you order appears '
                'here as a permanent record of your adventures.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.only(bottom: 16),
          itemCount: orders.length,
          itemBuilder: (context, i) => _OrderCard(group: orders[i]),
        );
      },
    );
  }
}

String _formatDate(DateTime dt) {
  const months = [
    '',
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${dt.day} ${months[dt.month]} ${dt.year}';
}

String _itemsLabel(int n) => n == 1 ? '1 item' : '$n items';

String _countriesLabel(int n) => '$n ${n == 1 ? 'country' : 'countries'}';

/// "T-shirt · Black · L · Qty 2" — whatever is known.
String _itemDetails(MerchOrderSummary item) => [
  if (item.garment != null) item.garment!,
  if (item.colour != null) item.colour!,
  if (item.size != null) item.size!,
  'Qty ${item.quantity}',
].join(' · ');

class _OrderCard extends ConsumerWidget {
  const _OrderCard({required this.group});

  final MerchOrderGroup group;

  void _open(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => _OrderDetailScreen(group: group)),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final single = group.items.length == 1;
    final first = group.first;
    // M235: a Signature tee can be bought again while commerce is on. A
    // multi-item order offers it per item, on the order's page.
    final reorder =
        single && CommerceEntry.isAvailable(ref) ? first.reorder : null;
    final subtitle = [
      if (group.orderName != null) group.orderName!,
      if (single && first.countryCount > 0) _countriesLabel(first.countryCount),
      _formatDate(group.createdAt),
      if (!single || group.itemCount > 1) _itemsLabel(group.itemCount),
    ].join(' · ');

    final footer = Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        _StatusBadge(status: group.status, fulfilment: group.fulfilmentStatus),
        if (group.totalPrice != null)
          Text(
            group.totalPrice!.label,
            key: Key('order-total-${group.id}'),
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        if (reorder != null)
          TextButton.icon(
            key: Key('order-buy-again-${first.configId}'),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            onPressed: () => CommerceEntry.openTeeReorder(context, reorder),
            icon: const Icon(Icons.replay, size: 18),
            label: const Text('Buy again'),
          ),
      ],
    );

    final title = Text(
      single
          ? first.productName
          : (group.orderName != null
              ? 'Order ${group.orderName}'
              : 'Your order'),
      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    final sub = Text(
      subtitle,
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );

    return Card(
      key: Key('order-card-${group.id}'),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(context),
        child:
            single
                ? Row(
                  children: [
                    _OrderThumbnail(
                      key: Key('order-thumb-${first.configId}'),
                      url: first.thumbnailUrl,
                      colour: first.colour,
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            title,
                            const SizedBox(height: 2),
                            sub,
                            const SizedBox(height: 8),
                            footer,
                          ],
                        ),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(right: 12),
                      child: Icon(Icons.chevron_right),
                    ),
                  ],
                )
                : Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            title,
                            const SizedBox(height: 2),
                            sub,
                            const SizedBox(height: 8),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  for (final item in group.items)
                                    Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(6),
                                        child: _OrderThumbnail(
                                          key: Key(
                                            'order-thumb-${item.configId}',
                                          ),
                                          url: item.thumbnailUrl,
                                          size: 56,
                                          colour: item.colour,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            footer,
                          ],
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.only(right: 8),
                        child: Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                ),
      ),
    );
  }
}

// ── Order detail screen ────────────────────────────────────────────────────────

class _OrderDetailScreen extends ConsumerWidget {
  const _OrderDetailScreen({required this.group});

  final MerchOrderGroup group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final single = group.items.length == 1;
    final order = group.first;
    final commerce = CommerceEntry.isAvailable(ref);
    // M235: a Signature tee is bought again as it was; only a legacy (V1)
    // order offers the legacy "Design again", and only while legacy merch is
    // on (M216). A multi-item order offers Buy again on each item.
    final reorder = single && commerce ? order.reorder : null;
    final canDesignAgain =
        single &&
        order.reorder == null &&
        order.selectedCountryCodes.isNotEmpty &&
        CommerceEntry.isLegacyAvailable(ref);
    final shipments = group.shipments;

    final details = Card.outlined(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Order Details', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            _DetailRow(
              label: 'Status',
              trailing: _StatusBadge(
                status: group.status,
                fulfilment: group.fulfilmentStatus,
              ),
            ),
            if (group.orderName != null) ...[
              const SizedBox(height: 8),
              _DetailRow(label: 'Order', value: group.orderName),
            ],
            const SizedBox(height: 8),
            _DetailRow(label: 'Ordered', value: _formatDate(group.createdAt)),
            if (single) ...[
              const SizedBox(height: 8),
              _DetailRow(
                label: 'Countries',
                value: _countriesLabel(order.countryCount),
              ),
              if (order.garment != null) ...[
                const SizedBox(height: 8),
                _DetailRow(label: 'Garment', value: order.garment),
              ],
              if (order.colour != null) ...[
                const SizedBox(height: 8),
                _DetailRow(label: 'Colour', value: order.colour),
              ],
              if (order.size != null) ...[
                const SizedBox(height: 8),
                _DetailRow(label: 'Size', value: order.size),
              ],
              if (order.quantity > 1) ...[
                const SizedBox(height: 8),
                _DetailRow(label: 'Quantity', value: '${order.quantity}'),
              ],
            ] else ...[
              const SizedBox(height: 8),
              _DetailRow(label: 'Items', value: _itemsLabel(group.itemCount)),
            ],
            if (group.totalPrice != null) ...[
              const SizedBox(height: 8),
              _DetailRow(label: 'Total', value: group.totalPrice!.label),
            ],
            for (final (i, s) in shipments.indexed)
              if (s.trackingLabel != null) ...[
                const SizedBox(height: 8),
                _DetailRow(
                  label: shipments.length > 1 ? 'Parcel ${i + 1}' : 'Tracking',
                  value: s.trackingLabel,
                ),
              ],
          ],
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(
          single
              ? order.productName
              : (group.orderName != null
                  ? 'Order ${group.orderName}'
                  : 'Your order'),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (single) ...[
                    _LargeMockup(url: order.thumbnailUrl, colour: order.colour),
                    const SizedBox(height: 20),
                  ],
                  details,
                  // One Track parcel per parcel (M281): a split shipment
                  // has two.
                  for (final (i, s) in shipments.indexed)
                    if (s.trackingUrl != null) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        key: Key('order-track-parcel-$i'),
                        onPressed:
                            () => launchUrl(
                              Uri.parse(s.trackingUrl!),
                              mode: LaunchMode.externalApplication,
                            ),
                        icon: const Icon(Icons.local_shipping_outlined),
                        label: Text(
                          shipments.length > 1
                              ? 'Track parcel ${i + 1}'
                              : 'Track parcel',
                        ),
                      ),
                    ],
                  if (group.hasProblem) ...[
                    const SizedBox(height: 12),
                    Text(
                      'There’s a problem with this order — we’re on it and '
                      'will email you. Questions: support@roavvy.com',
                      key: const Key('order-problem'),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ],
                  if (!single) ...[
                    const SizedBox(height: 20),
                    Text('Items', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 8),
                    for (final item in group.items)
                      _ItemTile(
                        item: item,
                        fulfilment: group.itemFulfilment(item),
                        status: group.status,
                        canBuyAgain: commerce,
                      ),
                  ],
                ],
              ),
            ),
          ),
          if (reorder != null)
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        key: const Key('order-buy-again'),
                        onPressed:
                            () =>
                                CommerceEntry.openTeeReorder(context, reorder),
                        icon: const Icon(Icons.replay),
                        label: const Text('Buy again'),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Opens this tee as you ordered it. Change the size, '
                      'colour or print before adding it to your cart.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else if (canDesignAgain)
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => _designAgain(context, ref),
                    child: const Text('Design again with these countries'),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _designAgain(BuildContext context, WidgetRef ref) async {
    final selectedCodes = group.first.selectedCountryCodes;
    if (selectedCodes.isEmpty) return;

    final visits = await ref.read(effectiveVisitsProvider.future);
    final trips = await ref.read(tripListProvider.future);
    final allCodes = visits.map((v) => v.countryCode).toList();

    if (!context.mounted) return;

    final ranks = MerchTemplateRanker.rankFor(codeCount: selectedCodes.length);
    final template =
        ranks.firstWhere((r) => !r.exclude, orElse: () => ranks.first).template;

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder:
            (_) => LocalMockupPreviewScreen(
              selectedCodes: selectedCodes,
              allCodes: allCodes,
              trips: trips,
              initialTemplate: template,
              initialPreset: MerchPreset(
                id: 'design_again',
                label: 'My Design',
                config: MerchPresetConfig(
                  layout: template,
                  source: MerchCountrySource.allTime,
                  jitter: 0.4,
                  density: MerchDensity.balanced,
                  stampMode: MerchStampMode.entryExit,
                ),
              ),
            ),
      ),
    );
  }
}

/// The full-size mockup with pinch-to-zoom, for a single-item order.
class _LargeMockup extends StatelessWidget {
  const _LargeMockup({this.url, this.colour});

  final String? url;

  /// The shirt's colour (see [_OrderThumbnail.colour]).
  final String? colour;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final u = url;
    if (u == null) {
      return Container(
        height: 200,
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(
          Icons.dry_cleaning_outlined,
          size: 64,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        color: cartMockupBackdrop(colour),
        child: AspectRatio(
          aspectRatio: 3 / 4,
          child: InteractiveViewer(
            panEnabled: false,
            minScale: 1.0,
            maxScale: 4.0,
            child: Image.network(
              u,
              fit: BoxFit.contain,
              loadingBuilder:
                  (_, child, p) =>
                      p == null
                          ? child
                          : const Center(child: CircularProgressIndicator()),
              errorBuilder:
                  (_, __, ___) => Container(
                    color: theme.colorScheme.surfaceContainerHighest,
                    child: Icon(
                      Icons.dry_cleaning_outlined,
                      size: 80,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One item of a multi-item order: its mockup, garment, colour, size,
/// quantity and own status, and Buy again (M235).
class _ItemTile extends StatelessWidget {
  const _ItemTile({
    required this.item,
    required this.fulfilment,
    required this.status,
    required this.canBuyAgain,
  });

  final MerchOrderSummary item;
  final String? fulfilment;
  final String status;
  final bool canBuyAgain;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reorder = canBuyAgain ? item.reorder : null;
    return Card.outlined(
      key: Key('order-item-${item.configId}'),
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _OrderThumbnail(
            url: item.thumbnailUrl,
            size: 96,
            colour: item.colour,
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.productName,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _itemDetails(item),
                    key: Key('order-item-details-${item.configId}'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      _StatusBadge(
                        key: Key('order-item-status-${item.configId}'),
                        status: status,
                        fulfilment: fulfilment,
                      ),
                      if (reorder != null)
                        TextButton.icon(
                          key: Key('order-buy-again-${item.configId}'),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          onPressed:
                              () => CommerceEntry.openTeeReorder(
                                context,
                                reorder,
                              ),
                          icon: const Icon(Icons.replay, size: 18),
                          label: const Text('Buy again'),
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

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, this.value, this.trailing});

  final String label;
  final String? value;
  final Widget? trailing;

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
        trailing ??
            Flexible(
              child: Text(
                value ?? '',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
      ],
    );
  }
}

class _OrderThumbnail extends StatelessWidget {
  const _OrderThumbnail({super.key, this.url, this.size = 80, this.colour});

  final String? url;
  final double size;

  /// The shirt's colour: the mockup sits on the cart's backdrop for it
  /// (light stone behind a dark shirt, charcoal behind a light one).
  final String? colour;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final u = url;
    if (u != null && u.isNotEmpty) {
      return Container(
        width: size,
        height: size,
        color: cartMockupBackdrop(colour),
        child: Image.network(
          u,
          width: size,
          height: size,
          // contain, like the cart: a front + back collage isn't cropped.
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => _placeholder(theme),
        ),
      );
    }
    return _placeholder(theme);
  }

  Widget _placeholder(ThemeData theme) => Container(
    width: size,
    height: size,
    color: theme.colorScheme.surfaceContainerHighest,
    child: Icon(
      Icons.dry_cleaning_outlined,
      color: theme.colorScheme.onSurfaceVariant,
      size: size * 0.35,
    ),
  );
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({super.key, required this.status, this.fulfilment});

  final String status;

  /// M273: the parcel's state, which wins over the order status once known.
  final String? fulfilment;

  @override
  Widget build(BuildContext context) {
    final (label, color) = _resolveFulfilment(fulfilment) ?? _resolve(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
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

  static (String, Color)? _resolveFulfilment(String? fulfilment) =>
      switch (fulfilment) {
        'in_production' => ('Being made', const Color(0xFFFFB300)),
        'partly_shipped' => ('Partly shipped', Colors.blue),
        'shipped' => ('Shipped', Colors.blue),
        'delivered' => ('Delivered', Colors.green),
        'canceled' => ('Cancelled', Colors.red),
        'failed' || 'on_hold' || 'returned' => ('Problem', Colors.red),
        _ => null,
      };

  static (String, Color) _resolve(String status) {
    if (status.endsWith('_error')) return ('Error', Colors.red);
    // M281: an order (merch_orders) whose print files failed.
    if (status == 'partial' || status == 'failed') {
      return ('Problem', Colors.red);
    }
    if (const {
      'ordered',
      'submitted',
      'print_file_submitted',
    }.contains(status)) {
      return ('Processing', const Color(0xFFFFB300));
    }
    return ('In progress', Colors.grey);
  }
}
