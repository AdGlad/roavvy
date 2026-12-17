import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../journey/quokka_guide.dart';
import '../journey/seasons_providers.dart';

/// Settings → Celebrations → "Journey guide" (M337): shows or hides the
/// Quokka guide on Journey. The same choice as its long-press "Hide guide".
class QuokkaGuideSwitch extends ConsumerWidget {
  const QuokkaGuideSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // M343: the `off` arm of exp_quokka has no guide to switch.
    if (!ref.watch(quokkaExperimentOnProvider)) return const SizedBox.shrink();
    final hidden = ref.watch(quokkaGuideHiddenProvider) ?? false;
    return SwitchListTile(
      key: const Key('settings-quokka-guide'),
      title: const Text('Journey guide'),
      subtitle: const Text('The quokka beside your next goal'),
      value: !hidden,
      onChanged: (v) => ref.read(quokkaGuideHiddenProvider.notifier).set(!v),
    );
  }
}

/// Settings → Celebrations → "Travel seasons" (M340): shows or hides the
/// season chips, the seasonal goal arc and its year-end card on Journey.
class TravelSeasonsSwitch extends ConsumerWidget {
  const TravelSeasonsSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(seasonsHiddenProvider).valueOrNull ?? false;
    return SwitchListTile(
      key: const Key('settings-travel-seasons'),
      title: const Text('Travel seasons'),
      subtitle: const Text('Years with a new place, and an optional goal'),
      value: !hidden,
      onChanged: (v) async {
        await ref.read(seasonGoalStoreProvider).setSeasonsHidden(!v);
        ref.invalidate(seasonsHiddenProvider);
      },
    );
  }
}
