import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/providers.dart';
import '../commerce_entry/commerce_entry.dart';
import '../studio_v2_commerce/signature_tees/tee_reorder.dart';
import 'local_mockup_preview_screen.dart';
import 'merch_preset.dart';
import 'merch_template_ranker.dart';

// ── Data model ─────────────────────────────────────────────────────────────────

/// Summary of a single merch order read from Firestore (ADR-075).
///
/// Only app-layer fields — not shared across packages.
class MerchOrderSummary {
  const MerchOrderSummary({
    required this.configId,
    required this.productName,
    required this.countryCount,
    required this.createdAt,
    required this.status,
    this.selectedCountryCodes = const [],
    this.thumbnailUrl,
    this.reorder,
    this.fulfilmentStatus,
    this.carrier,
    this.trackingNumber,
    this.trackingUrl,
  });

  /// M273: where the parcel is, written by the server from Printful's events:
  /// in_production, shipped, delivered, returned, failed, on_hold, canceled.
  /// Null until Printful reports anything.
  final String? fulfilmentStatus;

  /// M273: the shipment's carrier and tracking, once shipped.
  final String? carrier;
  final String? trackingNumber;
  final String? trackingUrl;

  /// M273: Printful reported a problem the traveller can't fix themselves.
  bool get hasProblem => const {
    'failed',
    'on_hold',
    'canceled',
    'returned',
  }.contains(fulfilmentStatus);

  /// "Buy again" (M235): the Signature tee this order was, ready to reopen.
  /// Null for an order that isn't one (legacy V1 merch).
  final TeeReorder? reorder;

  final String configId;
  final String productName;
  final int countryCount;
  final DateTime createdAt;

  /// Raw status string from Firestore (e.g. 'cart_created', 'ordered').
  final String status;

  /// Country codes from the original order — used for "Design again" (M120).
  final List<String> selectedCountryCodes;

  /// Front mockup URL — shown as thumbnail in the collection card (M141).
  final String? thumbnailUrl;

  /// [cartItem] is the order's cart item (`cartItems/{id}`), when it still
  /// exists: older orders keep their Signature tee details only there.
  factory MerchOrderSummary.fromDoc(
    String id,
    Map<String, dynamic> data, {
    Map<String, dynamic>? cartItem,
  }) {
    final reorder = TeeReorder.fromSaved(config: data, cartItem: cartItem);
    // Use stored design title if available; fall back to product type name.
    final variantId = data['variantId'] as String? ?? '';
    final productName =
        reorder?.title ??
        data['title'] as String? ??
        data['designTitle'] as String? ??
        (variantId.contains('Poster') ? 'Travel Poster' : 'Travel T-shirt');

    final codesRaw = data['selectedCountryCodes'];
    final codes = codesRaw is List ? codesRaw.cast<String>() : <String>[];
    final countryCount = codes.length;

    DateTime createdAt;
    final ts = data['createdAt'];
    if (ts is Timestamp) {
      createdAt = ts.toDate();
    } else {
      createdAt = DateTime(2025);
    }

    return MerchOrderSummary(
      configId: id,
      productName: productName,
      countryCount: countryCount,
      createdAt: createdAt,
      status: data['status'] as String? ?? 'pending',
      selectedCountryCodes: codes,
      thumbnailUrl: data['frontMockupUrl'] as String?,
      reorder: reorder,
      fulfilmentStatus: data['fulfilmentStatus'] as String?,
      carrier: data['carrier'] as String?,
      trackingNumber: data['trackingNumber'] as String?,
      trackingUrl: data['trackingUrl'] as String?,
    );
  }
}

// ── Provider ───────────────────────────────────────────────────────────────────

/// Reads up to 20 merch configs for the current user from Firestore (ADR-075).
///
/// Returns an empty list for anonymous or unauthenticated users.
///
/// Auto-disposed, so it reloads every time My orders opens: a plain provider
/// kept the first result for the whole app session, so an order placed after
/// the list was first opened never appeared.
final merchOrdersProvider = FutureProvider.autoDispose<List<MerchOrderSummary>>(
  (ref) async {
    final userAsync = ref.watch(authStateProvider);
    final user = userAsync.valueOrNull;
    if (user == null) return const [];

    final userDoc = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid);
    final snapshot =
        await userDoc
            .collection('merch_configs')
            .orderBy('createdAt', descending: true)
            .limit(20)
            .get();

    // M235: an order's cart item shares its id. Orders from before M235 keep
    // their Signature tee details (design, shirt, size) only there, so Buy
    // again reads them from it. Best-effort: without them an order simply has
    // no Buy again.
    final cartItems = <String, Map<String, dynamic>>{};
    try {
      final cart = await userDoc.collection('cartItems').limit(100).get();
      for (final d in cart.docs) {
        cartItems[d.id] = d.data();
      }
    } catch (e) {
      debugPrint('[MERCH] orders: cart items unavailable: $e');
    }

    return snapshot.docs
        .map(
          (doc) => MerchOrderSummary.fromDoc(
            doc.id,
            doc.data(),
            cartItem: cartItems[doc.id],
          ),
        )
        .toList();
  },
);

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

    final ordersAsync = ref.watch(merchOrdersProvider);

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
          itemBuilder: (context, i) => _OrderCard(order: orders[i]),
        );
      },
    );
  }
}

class _OrderCard extends ConsumerWidget {
  const _OrderCard({required this.order});

  final MerchOrderSummary order;

  static String _fmt(DateTime dt) {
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final date = _fmt(order.createdAt);
    final n = order.countryCount;
    final noun = n == 1 ? 'country' : 'countries';
    // M235: a Signature tee can be bought again while commerce is on.
    final reorder = CommerceEntry.isAvailable(ref) ? order.reorder : null;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap:
            () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => _OrderDetailScreen(order: order),
              ),
            ),
        child: Row(
          children: [
            _OrderThumbnail(url: order.thumbnailUrl),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      order.productName,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$n $noun · $date',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        _StatusBadge(
                          status: order.status,
                          fulfilment: order.fulfilmentStatus,
                        ),
                        if (reorder != null)
                          TextButton.icon(
                            key: Key('order-buy-again-${order.configId}'),
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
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
            const Padding(
              padding: EdgeInsets.only(right: 12),
              child: Icon(Icons.chevron_right),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Order detail screen ────────────────────────────────────────────────────────

class _OrderDetailScreen extends ConsumerWidget {
  const _OrderDetailScreen({required this.order});

  final MerchOrderSummary order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final n = order.countryCount;
    final noun = n == 1 ? 'country' : 'countries';
    // M235: a Signature tee is bought again as it was; only a legacy (V1)
    // order offers the legacy "Design again", and only while legacy merch is
    // on (M216).
    final reorder = CommerceEntry.isAvailable(ref) ? order.reorder : null;
    final canDesignAgain =
        order.reorder == null &&
        order.selectedCountryCodes.isNotEmpty &&
        CommerceEntry.isLegacyAvailable(ref);

    return Scaffold(
      appBar: AppBar(title: Text(order.productName)),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Full-size mockup with pinch-to-zoom
                  if (order.thumbnailUrl != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: AspectRatio(
                        aspectRatio: 3 / 4,
                        child: InteractiveViewer(
                          panEnabled: false,
                          minScale: 1.0,
                          maxScale: 4.0,
                          child: Image.network(
                            order.thumbnailUrl!,
                            fit: BoxFit.contain,
                            loadingBuilder:
                                (_, child, p) =>
                                    p == null
                                        ? child
                                        : const Center(
                                          child: CircularProgressIndicator(),
                                        ),
                            errorBuilder:
                                (_, __, ___) => Container(
                                  color:
                                      theme.colorScheme.surfaceContainerHighest,
                                  child: Icon(
                                    Icons.dry_cleaning_outlined,
                                    size: 80,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                          ),
                        ),
                      ),
                    )
                  else
                    Container(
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
                    ),
                  const SizedBox(height: 20),
                  // Order details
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
                          _DetailRow(
                            label: 'Status',
                            trailing: _StatusBadge(
                              status: order.status,
                              fulfilment: order.fulfilmentStatus,
                            ),
                          ),
                          if (order.trackingNumber != null) ...[
                            const SizedBox(height: 8),
                            _DetailRow(
                              label: 'Tracking',
                              value: [
                                if (order.carrier != null) order.carrier!,
                                order.trackingNumber!,
                              ].join(' · '),
                            ),
                          ],
                          const SizedBox(height: 8),
                          _DetailRow(
                            label: 'Ordered',
                            value: _formatDate(order.createdAt),
                          ),
                          const SizedBox(height: 8),
                          _DetailRow(label: 'Countries', value: '$n $noun'),
                        ],
                      ),
                    ),
                  ),
                  if (order.trackingUrl != null &&
                      const {
                        'shipped',
                        'delivered',
                      }.contains(order.fulfilmentStatus)) ...[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      key: const Key('order-track-parcel'),
                      onPressed:
                          () => launchUrl(
                            Uri.parse(order.trackingUrl!),
                            mode: LaunchMode.externalApplication,
                          ),
                      icon: const Icon(Icons.local_shipping_outlined),
                      label: const Text('Track parcel'),
                    ),
                  ],
                  if (order.hasProblem) ...[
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
    final selectedCodes = order.selectedCountryCodes;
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
            Text(
              value ?? '',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
      ],
    );
  }
}

class _OrderThumbnail extends StatelessWidget {
  const _OrderThumbnail({this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    const size = 80.0;
    final theme = Theme.of(context);
    final u = url;
    if (u != null && u.isNotEmpty) {
      return SizedBox(
        width: size,
        height: size,
        child: Image.network(
          u,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _placeholder(theme, size),
        ),
      );
    }
    return _placeholder(theme, size);
  }

  Widget _placeholder(ThemeData theme, double size) => Container(
    width: size,
    height: size,
    color: theme.colorScheme.surfaceContainerHighest,
    child: Icon(
      Icons.dry_cleaning_outlined,
      color: theme.colorScheme.onSurfaceVariant,
      size: 28,
    ),
  );
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status, this.fulfilment});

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
        'shipped' => ('Shipped', Colors.blue),
        'delivered' => ('Delivered', Colors.green),
        'canceled' => ('Cancelled', Colors.red),
        'failed' || 'on_hold' || 'returned' => ('Problem', Colors.red),
        _ => null,
      };

  static (String, Color) _resolve(String status) {
    if (status.endsWith('_error')) return ('Error', Colors.red);
    if (status == 'ordered' || status == 'print_file_submitted') {
      return ('Processing', const Color(0xFFFFB300));
    }
    return ('In progress', Colors.grey);
  }
}
