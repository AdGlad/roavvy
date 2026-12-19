import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';

/// Countries in the world, as used everywhere the app says "N / 195".
const int kWorldCountryCount = 195;

/// "17% of the world": all-time visited countries over [kWorldCountryCount],
/// rounded. A first country shows "<1%" rather than "0%".
String worldShareLabel(int countryCount) {
  if (countryCount <= 0) return '0% of the world';
  final pct = (countryCount * 100 / kWorldCountryCount).round();
  if (pct < 1) return '<1% of the world';
  return '${pct.clamp(1, 100)}% of the world';
}

/// Small chip next to the Map level chip (M364, `ux_v3_progress`). Counts
/// all-time countries (not the year filter). Hidden with no countries.
class WorldShareChip extends ConsumerWidget {
  const WorldShareChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count =
        (ref.watch(effectiveVisitsProvider).valueOrNull ?? const []).length;
    if (count == 0) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return Container(
      key: const Key('map_world_share_chip'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: cs.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        worldShareLabel(count),
        style: TextStyle(
          color: cs.onSurface,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
