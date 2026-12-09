// Tutorial overlay for World Leap: shown automatically the first time the
// lobby is opened, persisted via SharedPreferences so it never auto-shows
// again, and re-openable at any time via the "How to Play" link.
//
// The illustration's AnimationController loops continuously (it only stops
// under reduce-motion), so these tests use explicit tester.pump() calls
// instead of pumpAndSettle, which would never settle while the dialog is up.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mobile_flutter/features/world_leap/presentation/screens/world_leap_lobby_screen.dart';
import 'package:mobile_flutter/features/world_leap/presentation/widgets/world_leap_tutorial_overlay.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pumpLobby(WidgetTester tester) async {
    // setSurfaceSize only resizes the render surface, not the MediaQuery
    // reported to the widget tree — set the view's physicalSize directly so
    // the lobby actually picks Orientation.portrait.
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: WorldLeapLobbyScreen()));
    // Let the postFrameCallback's async hasSeenWorldLeapTutorial() resolve
    // and the dialog mount, without pumpAndSettle (would spin forever on the
    // looping illustration controller).
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  group('World Leap lobby — tutorial auto-show', () {
    testWidgets('shows the tutorial automatically on first visit', (
      tester,
    ) async {
      await pumpLobby(tester);

      expect(find.text('How to Play'), findsWidgets);
      expect(
        find.textContaining('Drag on the highlighted country'),
        findsOneWidget,
      );
    });

    testWidgets('does not auto-show again once already seen', (tester) async {
      SharedPreferences.setMockInitialValues({
        'world_leap_tutorial_seen': true,
      });

      await pumpLobby(tester);

      expect(
        find.textContaining('Drag on the highlighted country'),
        findsNothing,
      );
      // The on-demand link is still present.
      expect(find.text('How to Play'), findsOneWidget);
    });

    testWidgets('the "How to Play" link reopens the tutorial on demand', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        'world_leap_tutorial_seen': true,
      });

      await pumpLobby(tester);

      await tester.tap(find.text('How to Play').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Got it'), findsOneWidget);
      expect(
        find.textContaining('Hit the highlighted target country'),
        findsOneWidget,
      );

      await tester.tap(find.text('Got it'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Got it'), findsNothing);
    });

    testWidgets('step 2 copy reflects Beginner vs Classic mode', (
      tester,
    ) async {
      await pumpLobby(tester);

      // Default mode is Classic.
      expect(find.textContaining('letting go launches'), findsOneWidget);

      await tester.tap(find.text('Got it'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.text('Beginner'));
      await tester.pump();
      await tester.tap(find.text('How to Play').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.textContaining('tap FIRE when ready'), findsOneWidget);
    });
  });

  // M262: the shell keeps every tab mounted (IndexedStack) and marks the
  // visible one with TickerMode(enabled: true). The lobby is built at launch
  // and right after sign-up, so the tutorial must wait for the Play tab to
  // be opened, not pop up over the Map's "Scan now" page.
  group('M262: tutorial waits for the Play tab to be opened', () {
    Future<ValueNotifier<bool>> pumpHiddenTab(WidgetTester tester) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final selected = ValueNotifier(false);
      addTearDown(selected.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: ValueListenableBuilder<bool>(
            valueListenable: selected,
            builder:
                (_, isSelected, __) => IndexedStack(
                  index: isSelected ? 1 : 0,
                  children: [
                    TickerMode(
                      enabled: !isSelected,
                      child: const Text('Scan now'),
                    ),
                    TickerMode(
                      enabled: isSelected,
                      child: const WorldLeapLobbyScreen(),
                    ),
                  ],
                ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      return selected;
    }

    testWidgets('not shown while the Play tab is mounted but hidden', (
      tester,
    ) async {
      await pumpHiddenTab(tester);
      await tester.pump(const Duration(seconds: 1));

      expect(
        find.textContaining('Drag on the highlighted country'),
        findsNothing,
      );
      expect(await hasSeenWorldLeapTutorial(), isFalse);
    });

    testWidgets('shown the first time the Play tab is opened', (tester) async {
      final selected = await pumpHiddenTab(tester);

      selected.value = true;
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        find.textContaining('Drag on the highlighted country'),
        findsOneWidget,
      );
      expect(await hasSeenWorldLeapTutorial(), isTrue);
    });

    testWidgets('not shown again on a later visit', (tester) async {
      final selected = await pumpHiddenTab(tester);
      selected.value = true;
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      Navigator.of(
        tester.element(find.textContaining('Drag on the highlighted country')),
      ).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      selected.value = false;
      await tester.pump();
      selected.value = true;
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        find.textContaining('Drag on the highlighted country'),
        findsNothing,
      );
    });
  });

  group('hasSeenWorldLeapTutorial / showWorldLeapTutorial', () {
    testWidgets('marks the tutorial as seen once opened', (tester) async {
      SharedPreferences.setMockInitialValues({});
      expect(await hasSeenWorldLeapTutorial(), isFalse);

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder:
                (context) => ElevatedButton(
                  onPressed:
                      () => showWorldLeapTutorial(context, beginnerMode: false),
                  child: const Text('open'),
                ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(await hasSeenWorldLeapTutorial(), isTrue);

      // Dismiss so the looping controller's ticker doesn't trip the
      // pending-timer teardown check.
      await tester.tap(find.text('Got it'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    });
  });
}
