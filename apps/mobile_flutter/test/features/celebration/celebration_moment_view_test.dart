import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/celebration/celebration_event.dart';
import 'package:mobile_flutter/features/celebration/celebration_moment_view.dart';
import 'package:mobile_flutter/features/celebration/celebration_queue.dart';

const _moment = CelebrationMoment(
  kind: CelebrationMomentKind.countryCount,
  number: '10',
  headline: 'COUNTRIES',
  praise: "Ten countries — you're a real traveller.",
);

Future<MomentOutcome?> _open(
  WidgetTester tester, {
  bool reduceMotion = false,
  VoidCallback? onShare,
  required Future<void> Function() interact,
}) async {
  MomentOutcome? outcome;
  await tester.pumpWidget(
    MaterialApp(
      builder:
          (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(disableAnimations: reduceMotion),
            child: child!,
          ),
      home: Builder(
        builder:
            (context) => TextButton(
              onPressed: () async {
                outcome = await showCelebrationMoment(
                  context,
                  _moment,
                  onShare: onShare,
                  playSound: false,
                );
              },
              child: const Text('open'),
            ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await interact();
  await tester.pump(const Duration(seconds: 3));
  return outcome;
}

void main() {
  testWidgets('shows the number, headline, praise and the skip hint', (
    tester,
  ) async {
    await _open(
      tester,
      onShare: () {},
      interact: () async {
        expect(find.text('10'), findsOneWidget);
        expect(find.text('COUNTRIES'), findsOneWidget);
        expect(find.textContaining('real traveller'), findsOneWidget);
        expect(find.byKey(const Key('celebration-share')), findsOneWidget);
        expect(find.text('Tap anywhere to skip'), findsOneWidget);
      },
    );
  });

  testWidgets('Continue plays the next item', (tester) async {
    final outcome = await _open(
      tester,
      interact: () async {
        await tester.tap(find.byKey(const Key('celebration-continue')));
      },
    );
    expect(outcome, MomentOutcome.next);
  });

  testWidgets('a tap before 400 ms is ignored; after it, skips all', (
    tester,
  ) async {
    final outcome = await _open(
      tester,
      interact: () async {
        // 300 ms in: ignored.
        await tester.tapAt(const Offset(20, 120));
        await tester.pump();
        expect(find.byType(CelebrationMomentView), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tapAt(const Offset(20, 120));
      },
    );
    expect(outcome, MomentOutcome.skipAll);
  });

  testWidgets('Reduce Motion shows it static (no scale-in)', (tester) async {
    await _open(
      tester,
      reduceMotion: true,
      interact: () async {
        final scale = tester.widget<ScaleTransition>(
          find.descendant(
            of: find.byType(CelebrationMomentView),
            matching: find.byType(ScaleTransition),
          ),
        );
        expect(scale.scale.value, 1.0);
      },
    );
  });
}
