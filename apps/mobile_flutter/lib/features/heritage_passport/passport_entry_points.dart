import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/heritage_flags.dart';
import 'passport_providers.dart';
import 'passport_screen.dart';
import 'passport_stamp.dart';

// Heritage Passport entry points (M375): the Play hub's Heritage card and
// the Badges screen. Both render nothing with `heritage_v2` off.

/// The passport row under the Play hub's Heritage card.
class HeritagePassportHubLink extends ConsumerWidget {
  const HeritagePassportHubLink({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(heritageV2Provider)) return const SizedBox.shrink();
    final count = ref.watch(passportCountProvider);
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
        child: ListTile(
          key: const Key('play_hub_passport'),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          leading: const Icon(Icons.approval, color: kPassportInk),
          title: const Text(
            'Heritage Passport',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            count == null || count == 0
                ? 'Every site you meet becomes a stamp'
                : sitesDiscoveredLabel(count),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => openHeritagePassport(context),
        ),
      ),
    );
  }
}

/// The passport action in the Badges screen's app bar.
class HeritagePassportBadgesAction extends ConsumerWidget {
  const HeritagePassportBadgesAction({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(heritageV2Provider)) return const SizedBox.shrink();
    return TextButton.icon(
      key: const Key('badges-passport-link'),
      onPressed: () => openHeritagePassport(context),
      icon: const Icon(Icons.approval),
      label: const Text('Passport'),
    );
  }
}
