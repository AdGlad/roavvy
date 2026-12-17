import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../celebration/celebration_mode.dart';

/// Settings → Celebrations: Full / Calm / Off (M329).
class CelebrationModeTile extends ConsumerWidget {
  const CelebrationModeTile({super.key});

  static String _subtitle(CelebrationMode m) => switch (m) {
    CelebrationMode.full => 'Haptics, sound and sparkles',
    CelebrationMode.calm => 'Haptics and sparkles, no sound',
    CelebrationMode.off => 'No haptics, sound or sparkles',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(celebrationModeProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<CelebrationMode>(
              key: const Key('celebration-mode'),
              segments: [
                for (final m in CelebrationMode.values)
                  ButtonSegment(value: m, label: Text(m.label)),
              ],
              selected: {mode},
              showSelectedIcon: false,
              onSelectionChanged:
                  (s) =>
                      ref.read(celebrationModeProvider.notifier).set(s.first),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${_subtitle(mode)}. Sound follows the silent switch; '
            'Reduce Motion turns off animations.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
