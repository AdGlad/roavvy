// M355 B7: one level emoji table, used by both the Map levels sheet and the
// level-up sheet.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/map/xp_level_bar.dart';
import 'package:mobile_flutter/features/scan/level_up_sheet.dart';
import 'package:mobile_flutter/features/xp/xp_event.dart';

void main() {
  test('one emoji per level, aligned with the level labels', () {
    expect(kLevelEmojis, hasLength(kLevelLabels.length));
    expect(kLevelEmojis.toSet(), hasLength(kLevelEmojis.length));
    for (var i = 0; i < kLevelLabels.length; i++) {
      expect(levelEmojiForLabel(kLevelLabels[i]), kLevelEmojis[i]);
    }
  });

  testWidgets('levels sheet and level-up sheet show the same emoji', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder:
              (context) => TextButton(
                onPressed:
                    () => showXpProgressionSheet(context, xpStateFromTotal(0)),
                child: const Text('open'),
              ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    for (final emoji in kLevelEmojis) {
      expect(find.text(emoji), findsWidgets, reason: emoji);
    }

    for (var i = 0; i < kLevelLabels.length; i++) {
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(i),
          home: LevelUpSheet(levelLabel: kLevelLabels[i]),
        ),
      );
      expect(find.text(kLevelEmojis[i]), findsOneWidget);
    }
  });
}
