import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/country_names.dart';
import 'my_tees_screen.dart' show TeeYearsBar;
import 'signature_tee_widgets.dart';
import 'signature_tees.dart';

/// Opens the tee page for a pair or group (the first on the left). Supplied
/// by `CommerceEntry`, so every tap goes through the commerce seam.
typedef OpenPairTee = void Function(BuildContext context, TeeGroup pair);

/// "Countries together" (M213; any count M241): choose two or more
/// countries for one shirt.
///
/// Suggested groups come first ([pairSuggestionsProvider]: a whole journey,
/// countries from the same journey, then the two most visited); below them
/// the traveller can pick two or more of their countries — up to the most
/// any design takes ([groupMaxCountriesProvider]) — in order, with a button
/// that reverses it. The group opens on the signature tee page, which offers
/// every design for that many countries.
///
/// Opened only through `CommerceEntry.openPairTees`.
class PairTeesScreen extends ConsumerStatefulWidget {
  const PairTeesScreen({super.key, required this.onOpenPair});

  final OpenPairTee onOpenPair;

  @override
  ConsumerState<PairTeesScreen> createState() => _PairTeesScreenState();
}

class _PairTeesScreenState extends ConsumerState<PairTeesScreen> {
  /// The picked countries, in print order (first = left).
  final List<String> _picked = [];

  /// Adds or removes [cc]. Full ([max] picked): the oldest pick makes way.
  void _toggle(String cc, int max) => setState(() {
    if (_picked.remove(cc)) return;
    while (_picked.length >= max && _picked.isNotEmpty) {
      _picked.removeAt(0);
    }
    _picked.add(cc);
  });

  /// Picks every country, oldest first, up to [max] (M245: the whole rack).
  /// M260: only the countries in the Tees tab's years.
  void _pickAll(List<String> countries, int max) => setState(() {
    _picked
      ..clear()
      ..addAll(countries.reversed.take(max));
  });

  void _clear() => setState(_picked.clear);

  void _swap() => setState(() {
    if (_picked.length < 2) return;
    final r = _picked.reversed.toList();
    _picked
      ..clear()
      ..addAll(r);
  });

  @override
  Widget build(BuildContext context) {
    final countries = ref.watch(pairCountriesProvider);
    // M260: countries outside the Tees tab's years are greyed out, and a
    // pick the range no longer covers is dropped.
    final scope = ref.watch(teeYearsScopeProvider);
    final pruned = prunePicks(_picked, scope);
    if (pruned.length != _picked.length) {
      _picked
        ..clear()
        ..addAll(pruned);
    }
    final inRange = [
      for (final cc in countries)
        if (scope.contains(cc)) cc,
    ];
    final suggestions = ref.watch(pairSuggestionsProvider);
    final hasPacks = ref.watch(pairPacksProvider).isNotEmpty;
    final max = ref.watch(groupMaxCountriesProvider).clamp(2, 1000);
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    String name(String cc) => kCountryNames[cc] ?? cc;

    return Scaffold(
      appBar: AppBar(
        title: Text(max > 2 ? 'Countries together' : 'Two countries'),
      ),
      // M260: the Tees tab's years, where group designs are chosen too.
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const TeeYearsBar(),
          Expanded(
            child: _body(
              context,
              countries,
              inRange,
              scope,
              suggestions,
              hasPacks,
              max,
              cs,
              text,
              name,
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(
    BuildContext context,
    List<String> countries,
    List<String> inRange,
    TeeYearsScope scope,
    List<TeeGroup> suggestions,
    bool hasPacks,
    int max,
    ColorScheme cs,
    TextTheme text,
    String Function(String) name,
  ) {
    return !hasPacks || countries.length < 2
        ? const Center(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: Text(
              'These tees need two or more countries. '
              'Scan your photos to find yours.',
              textAlign: TextAlign.center,
            ),
          ),
        )
        : ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            if (suggestions.isNotEmpty) ...[
              Text('Suggested', style: text.titleMedium),
              const SizedBox(height: 8),
              SizedBox(
                height: 172,
                child: ListView.separated(
                  key: const Key('pair-suggestions'),
                  scrollDirection: Axis.horizontal,
                  itemCount: suggestions.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (context, i) {
                    final p = suggestions[i];
                    return _PairTile(
                      key: Key('pair-suggestion-${p.codes.join('-')}'),
                      pair: p,
                      onTap: () => widget.onOpenPair(context, p),
                    );
                  },
                ),
              ),
              const SizedBox(height: 20),
            ],
            Text(
              max > 2 ? 'Pick two or more' : 'Pick any two',
              style: text.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              max > 2
                  ? 'Up to $max. The first prints on the left.'
                  : 'The first prints on the left.',
              style: text.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _picked.isEmpty
                        ? (max > 2
                            ? 'Choose two or more countries'
                            : 'Choose two countries')
                        : _picked.length == 1
                        ? '${name(_picked[0])} & …'
                        : groupTitle(_picked),
                    key: const Key('pair-picked'),
                    style: text.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('pair-swap'),
                  tooltip: _picked.length > 2 ? 'Reverse order' : 'Swap sides',
                  onPressed: _picked.length >= 2 ? _swap : null,
                  icon: const Icon(Icons.swap_horiz),
                ),
                FilledButton(
                  key: const Key('pair-open'),
                  onPressed:
                      _picked.length >= 2
                          ? () => widget.onOpenPair(context, TeeGroup(_picked))
                          : null,
                  child: const Text('See tees'),
                ),
              ],
            ),
            if (max > 2)
              Row(
                children: [
                  TextButton.icon(
                    key: const Key('pair-pick-all'),
                    onPressed:
                        inRange.length < 2
                            ? null
                            : () => _pickAll(inRange, max),
                    icon: const Icon(Icons.select_all),
                    label: Text(
                      inRange.length > max
                          ? 'First $max countries'
                          : 'All my countries',
                    ),
                  ),
                  TextButton(
                    key: const Key('pair-clear'),
                    onPressed: _picked.isEmpty ? null : _clear,
                    child: const Text('Clear'),
                  ),
                ],
              ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final cc in countries)
                  FilterChip(
                    key: Key('pair-pick-$cc'),
                    label: Text(
                      _picked.contains(cc)
                          ? '${_picked.indexOf(cc) + 1}. ${name(cc)}'
                          : name(cc),
                    ),
                    tooltip: scope.greyedCaption(cc),
                    selected: _picked.contains(cc),
                    showCheckmark: false,
                    // M260: greyed out and disabled outside the years.
                    onSelected:
                        scope.contains(cc) ? (_) => _toggle(cc, max) : null,
                  ),
              ],
            ),
          ],
        );
  }
}

/// A suggested pair: its default design on a shirt and its name.
class _PairTile extends StatelessWidget {
  const _PairTile({super.key, required this.pair, required this.onTap});

  final TeeGroup pair;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: '${pairTitle(pair)} tee',
      child: Material(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 128,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                children: [
                  Expanded(
                    child: SignatureTeeArt(
                      countryCode: pair.a,
                      groupWith: pair.rest,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    pairTitle(pair),
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The "Two countries" row at the top of My tees: opens the pair chooser.
/// Builds nothing unless a two-country design exists and the traveller has
/// two countries ([pairTeesAvailableProvider]).
class PairTeesCard extends ConsumerWidget {
  const PairTeesCard({super.key, required this.onOpen});

  final void Function(BuildContext context) onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(pairTeesAvailableProvider)) return const SizedBox.shrink();
    final suggestions = ref.watch(pairSuggestionsProvider);
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final first = suggestions.isEmpty ? null : suggestions.first;
    return Material(
      key: const Key('pair-tees-card'),
      color: cs.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onOpen(context),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              if (first != null)
                SizedBox(
                  width: 72,
                  height: 80,
                  child: SignatureTeeArt(
                    countryCode: first.a,
                    pairWith: first.b,
                  ),
                ),
              if (first != null) const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Two countries',
                      style: text.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      first == null
                          ? 'Two flags, one shirt'
                          : 'Two flags, one shirt · ${pairTitle(first)}',
                      style: text.bodyMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

/// The trip sheet's pair tee: for a trip whose journey reached two or more
/// countries, this trip's country with its neighbour on the journey
/// ([journeyPairFor]). Builds nothing otherwise, or without a pair design.
class TripPairTeeCard extends ConsumerWidget {
  const TripPairTeeCard({
    super.key,
    required this.pair,
    required this.onOpen,
    this.padding = const EdgeInsets.fromLTRB(16, 0, 16, 16),
  });

  final TeePair? pair;
  final OpenPairTee onOpen;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = pair;
    if (p == null) return const SizedBox.shrink();
    if (ref.watch(signaturePairTeesProvider(p)).isEmpty) {
      return const SizedBox.shrink();
    }
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: padding,
      child: Material(
        key: Key('trip-pair-tee-${p.a}-${p.b}'),
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onOpen(context, p),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                SizedBox(
                  width: 72,
                  height: 80,
                  child: SignatureTeeArt(countryCode: p.a, pairWith: p.b),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'One tee, two countries',
                        style: text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        pairTitle(p),
                        style: text.bodyMedium?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
