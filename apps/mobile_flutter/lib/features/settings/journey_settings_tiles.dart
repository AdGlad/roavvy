import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../journey/quokka_guide.dart';

/// Settings → Celebrations → "Journey guide" (M337): shows or hides the
/// Quokka guide on Journey. The same choice as its long-press "Hide guide".
class QuokkaGuideSwitch extends ConsumerWidget {
  const QuokkaGuideSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
