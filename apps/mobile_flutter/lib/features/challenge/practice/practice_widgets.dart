import 'package:flutter/material.dart';

// Small practice-mode pieces of the Heritage Daily game screen (M377,
// `heritage_v2`).

/// The game screen title in practice mode.
const kPracticeTitle = 'Practice';

/// The result sheet line for a practice day.
const kPracticeResultCopy =
    "Practice · stars and a stamp, your streak doesn't change";

/// Shown on the result sheet of a practice day, in place of the streak.
class PracticeResultNote extends StatelessWidget {
  const PracticeResultNote({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Container(
        key: const Key('heritage-practice-note'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: theme.colorScheme.tertiaryContainer,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.history_edu_rounded,
              size: 16,
              color: theme.colorScheme.onTertiaryContainer,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                kPracticeResultCopy,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onTertiaryContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
