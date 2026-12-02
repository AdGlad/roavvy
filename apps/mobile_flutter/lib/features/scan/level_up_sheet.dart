import 'dart:ui';

import 'package:flutter/material.dart';

import '../../core/theme/roavvy_colours.dart';

/// Emoji shown per level label on the level-up sheet.
const _kLevelEmoji = {
  'Traveller': '🌱',
  'Explorer': '🧭',
  'Navigator': '🗺️',
  'Globetrotter': '✈️',
  'Pathfinder': '🌍',
  'Voyager': '⚓',
  'Pioneer': '🔭',
  'Legend': '🏆',
};

/// Celebratory sheet shown when the user reaches a new XP level.
///
/// Shown from [ScanSummaryScreen] via [LevelUpSheet.show] when
/// `xpState.level > lastShownLevel` (ADR-094).
///
/// A celebration only: "Continue" closes it and the scan flow goes on to the
/// country celebration and the new countries' tee offer ("Wear it", M222).
/// It no longer offers a travel card.
class LevelUpSheet extends StatelessWidget {
  const LevelUpSheet({super.key, required this.levelLabel});

  final String levelLabel;

  /// Convenience method — shows this sheet via [showModalBottomSheet].
  static Future<void> show(BuildContext context, {required String levelLabel}) {
    return showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => LevelUpSheet(levelLabel: levelLabel),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final emoji = _kLevelEmoji[levelLabel] ?? '✈️';

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface.withValues(alpha: 0.90),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          ),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: RoavvyColours.roavvyGold.withValues(
                            alpha: 0.4,
                          ),
                          blurRadius: 20,
                          spreadRadius: 4,
                        ),
                      ],
                    ),
                    child: Text(emoji, style: const TextStyle(fontSize: 56)),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    "You're now a $levelLabel!",
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'The world keeps opening up.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 32),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const Key('level-up-continue'),
                      onPressed: () => Navigator.of(context).pop(),
                      style: FilledButton.styleFrom(
                        backgroundColor: RoavvyColours.roavvyCoral,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                      icon: const Icon(Icons.celebration_outlined),
                      label: const Text('Continue'),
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
