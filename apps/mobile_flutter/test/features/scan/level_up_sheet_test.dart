import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mobile_flutter/features/scan/level_up_sheet.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  group('LevelUpSheet', () {
    testWidgets('displays level label in headline', (tester) async {
      await tester.pumpWidget(
        _wrap(const LevelUpSheet(levelLabel: 'Explorer')),
      );
      expect(find.text("You're now a Explorer!"), findsOneWidget);
    });

    testWidgets('displays subtext', (tester) async {
      await tester.pumpWidget(
        _wrap(const LevelUpSheet(levelLabel: 'Navigator')),
      );
      expect(find.text('The world keeps opening up.'), findsOneWidget);
    });

    testWidgets('a celebration only: Continue, no travel card', (tester) async {
      await tester.pumpWidget(
        _wrap(const LevelUpSheet(levelLabel: 'Globetrotter')),
      );
      expect(find.text('Continue'), findsOneWidget);
      expect(find.text('Create a travel card'), findsNothing);
      expect(find.text('Later'), findsNothing);
    });

    testWidgets('Continue pops the route', (tester) async {
      bool popped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) {
              return Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    await Navigator.of(ctx).push(
                      MaterialPageRoute<void>(
                        builder:
                            (_) => const LevelUpSheet(levelLabel: 'Pioneer'),
                      ),
                    );
                    popped = true;
                  },
                  child: const Text('open'),
                ),
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Continue'), findsOneWidget);

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(popped, isTrue);
    });

    for (final entry
        in const {
          'Traveller': '🌱',
          'Explorer': '🧭',
          'Navigator': '🗺️',
          'Globetrotter': '✈️',
          'Pathfinder': '🌍',
          'Voyager': '⚓',
          'Pioneer': '🔭',
          'Legend': '🏆',
        }.entries) {
      testWidgets('shows emoji ${entry.value} for ${entry.key}', (
        tester,
      ) async {
        await tester.pumpWidget(_wrap(LevelUpSheet(levelLabel: entry.key)));
        expect(find.text(entry.value), findsOneWidget);
      });
    }

    testWidgets('unknown label falls back to ✈️ emoji', (tester) async {
      await tester.pumpWidget(_wrap(const LevelUpSheet(levelLabel: 'Unknown')));
      expect(find.text('✈️'), findsOneWidget);
    });
  });
}
