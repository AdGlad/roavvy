import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/country_names.dart';
import 'signature_tees.dart';

/// The trip memory sheet's one compact tee row (M333, ADR-197: memories
/// first, tees last). Shown only through `CommerceEntry.tripTeeRow`, which
/// wraps it in the commerce gate (ADR-180).
///
/// Offers the journey's two-country tee when one exists ([pair]), otherwise
/// the country's own tee; hidden when neither has a design.
class TripTeeRow extends ConsumerStatefulWidget {
  const TripTeeRow({
    super.key,
    required this.countryCode,
    required this.pair,
    required this.onOpenCountry,
    required this.onOpenPair,
    this.onShown,
  });

  final String countryCode;
  final TeePair? pair;
  final void Function(BuildContext context) onOpenCountry;
  final void Function(BuildContext context, TeePair pair) onOpenPair;

  /// Called once, the first time the row actually shows (M367 analytics).
  final VoidCallback? onShown;

  @override
  ConsumerState<TripTeeRow> createState() => _TripTeeRowState();
}

class _TripTeeRowState extends ConsumerState<TripTeeRow> {
  bool _reportedShown = false;

  @override
  Widget build(BuildContext context) {
    final countryCode = widget.countryCode;
    final onOpenPair = widget.onOpenPair;
    final onOpenCountry = widget.onOpenCountry;
    final cc = countryCode.toUpperCase();
    final p = widget.pair;
    final hasPair =
        p != null && ref.watch(signaturePairTeesProvider(p)).isNotEmpty;
    final hasCountry = ref.watch(signatureTeesProvider(cc)).isNotEmpty;
    if (!hasPair && !hasCountry) return const SizedBox.shrink();
    if (!_reportedShown && widget.onShown != null) {
      _reportedShown = true;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => widget.onShown?.call(),
      );
    }

    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final subtitle = hasPair ? pairTitle(p) : (kCountryNames[cc] ?? cc);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Material(
        key: const Key('trip-tee-row'),
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap:
              () => hasPair ? onOpenPair(context, p) : onOpenCountry(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Icon(Icons.checkroom_outlined, size: 22, color: cs.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: 'Wear this trip  ',
                          style: text.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        TextSpan(
                          text: subtitle,
                          style: text.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(Icons.chevron_right, size: 20, color: cs.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
