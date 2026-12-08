import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/country_names.dart';
import 'pair_tees_screen.dart';
import 'signature_tee_widgets.dart';
import 'signature_tees.dart';

/// "My tees" (M200): signature tees for every country visited, the most
/// recently discovered first. Tapping one opens its product page.
///
/// Opened only through `CommerceEntry.openMyTees`.
class MyTeesScreen extends ConsumerWidget {
  const MyTeesScreen({
    super.key,
    required this.onOpenTee,
    this.onOpenPairs,
    this.onOpenCart,
    this.title = 'My tees',
  });

  final void Function(BuildContext context, String countryCode) onOpenTee;

  /// Opens the "Two countries" chooser (M213). Null hides that row.
  final void Function(BuildContext context)? onOpenPairs;

  /// Opens the cart from the app bar (M216, the "Tees" tab). Null hides it.
  final void Function(BuildContext context)? onOpenCart;

  /// The app bar title: "My tees" when pushed, "Tees" as the tab (M216).
  final String title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tees = ref.watch(myTeesProvider);
    final catalogLoading = ref.watch(signatureCatalogProvider).isLoading;
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          const CheckForDesignsButton(),
          if (onOpenCart case final openCart?)
            IconButton(
              key: const Key('tees-cart'),
              tooltip: 'Cart',
              icon: const Icon(Icons.shopping_bag_outlined),
              onPressed: () => openCart(context),
            ),
        ],
      ),
      // M257: one year range for every design, at the top of the Tees tab.
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const TeeYearsBar(),
          Expanded(child: _body(context, ref, tees, catalogLoading, cs, text)),
        ],
      ),
    );
  }

  Widget _body(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<String>> tees,
    bool catalogLoading,
    ColorScheme cs,
    TextTheme text,
  ) {
    return tees.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => const Center(child: Text("Couldn't load your tees.")),
      data: (codes) {
        if (codes.isEmpty) {
          if (catalogLoading) {
            return const Center(child: CircularProgressIndicator());
          }
          final years = ref.watch(teeYearsProvider);
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                years != null
                    ? 'No trips in $years. Widen the years to see more '
                        'countries.'
                    : 'Every country you visit gets its own tees. '
                        'Scan your photos to find yours.',
                key: const Key('my-tees-empty'),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        final pairs = onOpenPairs;
        final grid = GridView.builder(
          padding: const EdgeInsets.all(16),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 0.78,
          ),
          itemCount: codes.length,
          itemBuilder: (context, i) {
            final cc = codes[i];
            return Material(
              key: Key('my-tee-$cc'),
              color: cs.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => onOpenTee(context, cc),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    children: [
                      Expanded(child: SignatureTeeArt(countryCode: cc)),
                      const SizedBox(height: 8),
                      Text(
                        kCountryNames[cc] ?? cc,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
        if (pairs == null) return grid;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: PairTeesCard(onOpen: pairs),
            ),
            Expanded(child: grid),
          ],
        );
      },
    );
  }
}

/// M257: the Tees tab's year range — a dual-ended slider over the years the
/// traveller's trips started in. Narrowing it keeps only countries visited in
/// those years (here, in the group chooser and its suggested journeys) and
/// dates every passport design's stamps from those years' trips.
class TeeYearsBar extends ConsumerWidget {
  const TeeYearsBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final years = ref.watch(tripYearsProvider);
    if (years.length < 2) return const SizedBox.shrink();
    final first = years.first, last = years.last;
    final chosen = ref.watch(teeYearsProvider);
    final range = chosen ?? PassportYears(first, last);
    final text = Theme.of(context).textTheme;
    return Padding(
      key: const Key('tee-years'),
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Years', style: text.labelLarge),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  chosen == null ? 'All years ($range)' : '$range',
                  key: const Key('tee-years-label'),
                  style: text.bodyMedium,
                ),
              ),
              if (chosen != null)
                TextButton(
                  key: const Key('tee-years-reset'),
                  onPressed:
                      () => ref.read(teeYearsProvider.notifier).state = null,
                  child: const Text('All years'),
                ),
            ],
          ),
          RangeSlider(
            key: const Key('tee-years-slider'),
            min: first.toDouble(),
            max: last.toDouble(),
            divisions: last - first,
            values: RangeValues(range.from.toDouble(), range.to.toDouble()),
            labels: RangeLabels('${range.from}', '${range.to}'),
            onChanged: (v) {
              final from = v.start.round(), to = v.end.round();
              ref.read(teeYearsProvider.notifier).state =
                  from == first && to == last ? null : PassportYears(from, to);
            },
          ),
        ],
      ),
    );
  }
}

/// "Check for new designs" (M243): downloads new tee designs from Storage
/// now instead of waiting for the hourly check, and says what it found.
class CheckForDesignsButton extends ConsumerWidget {
  const CheckForDesignsButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final checking = ref.watch(signaturePackSyncProvider);
    return IconButton(
      key: const Key('tees-refresh-designs'),
      tooltip: 'Check for new designs',
      icon:
          checking
              ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
              : const Icon(Icons.refresh),
      onPressed:
          checking
              ? null
              : () async {
                final messenger = ScaffoldMessenger.maybeOf(context);
                final result =
                    await ref
                        .read(signaturePackSyncProvider.notifier)
                        .refresh();
                messenger
                  ?..hideCurrentSnackBar()
                  ..showSnackBar(SnackBar(content: Text(result.message)));
              },
    );
  }
}
